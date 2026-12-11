import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

class DayStats {
  const DayStats({
    this.focusSessions = 0,
    this.focusMinutes = 0,
    this.filesReviewed = 0,
    this.commentsSent = 0,
  });

  final int focusSessions;
  final int focusMinutes;
  final int filesReviewed;
  final int commentsSent;

  DayStats copyWith({
    int? focusSessions,
    int? focusMinutes,
    int? filesReviewed,
    int? commentsSent,
  }) => DayStats(
    focusSessions: focusSessions ?? this.focusSessions,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    filesReviewed: filesReviewed ?? this.filesReviewed,
    commentsSent: commentsSent ?? this.commentsSent,
  );

  Map<String, dynamic> toJson() => {
    'focusSessions': focusSessions,
    'focusMinutes': focusMinutes,
    'filesReviewed': filesReviewed,
    'commentsSent': commentsSent,
  };

  factory DayStats.fromJson(Map<String, dynamic> json) {
    int n(String k) {
      final v = json[k];
      return v is int ? v : 0;
    }

    return DayStats(
      focusSessions: n('focusSessions'),
      focusMinutes: n('focusMinutes'),
      filesReviewed: n('filesReviewed'),
      commentsSent: n('commentsSent'),
    );
  }
}

/// 'yyyy-MM-dd' in local time.
String dayKey(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

class StatsStore {
  StatsStore({Directory? baseDir})
    : _baseDir =
          baseDir ??
          Directory(
            '${Platform.environment['HOME']}/Library/Application Support/dev.ikeyu.ma',
          );

  static const maxDays = 120;

  final Directory _baseDir;

  File get _file => File('${_baseDir.path}/stats.json');

  Future<Map<String, DayStats>> load() async {
    try {
      final file = _file;
      if (!await file.exists()) return {};
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return {};
      final days = json['days'];
      if (days is! Map) return {};
      final result = <String, DayStats>{};
      days.forEach((k, v) {
        if (k is String && v is Map<String, dynamic>) {
          result[k] = DayStats.fromJson(v);
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> save(Map<String, DayStats> stats) async {
    try {
      final keys = stats.keys.toList()..sort();
      final keep = keys.length > maxDays
          ? keys.sublist(keys.length - maxDays)
          : keys;
      final file = _file;
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'version': 1,
          'days': {for (final k in keep) k: stats[k]!.toJson()},
        }),
        flush: true,
      );
      await tmp.rename(file.path);
    } catch (_) {}
  }
}

class StatsController extends ChangeNotifier {
  StatsController({StatsStore? store, DateTime Function()? now})
    : _store = store ?? StatsStore(),
      _now = now ?? DateTime.now;

  final StatsStore _store;
  final DateTime Function() _now;
  final Map<String, DayStats> _days = {};
  Timer? _saveTimer;
  bool _dirty = false;

  bool _disposed = false;

  Future<void> load() async {
    final loaded = await _store.load();
    if (_disposed) return;
    // Keep anything recorded while loading.
    loaded.forEach((k, v) {
      final cur = _days[k];
      _days[k] = cur == null
          ? v
          : DayStats(
              focusSessions: v.focusSessions + cur.focusSessions,
              focusMinutes: v.focusMinutes + cur.focusMinutes,
              filesReviewed: v.filesReviewed + cur.filesReviewed,
              commentsSent: v.commentsSent + cur.commentsSent,
            );
    });
    notifyListeners();
  }

  DayStats get today => _days[dayKey(_now())] ?? const DayStats();

  List<(DateTime day, DayStats stats)> lastDays(int n) {
    final now = _now();
    final base = DateTime(now.year, now.month, now.day);
    return [
      for (var i = n - 1; i >= 0; i--)
        (
          DateTime(base.year, base.month, base.day - i),
          _days[dayKey(DateTime(base.year, base.month, base.day - i))] ??
              const DayStats(),
        ),
    ];
  }

  void recordFocus(Duration focused) => _update(
    (s) => s.copyWith(
      focusSessions: s.focusSessions + 1,
      focusMinutes: s.focusMinutes + (focused.inSeconds / 60).round(),
    ),
  );

  void recordReviewed(int count) {
    if (count <= 0) return;
    _update((s) => s.copyWith(filesReviewed: s.filesReviewed + count));
  }

  void recordCommentsSent(int count) {
    if (count <= 0) return;
    _update((s) => s.copyWith(commentsSent: s.commentsSent + count));
  }

  void _update(DayStats Function(DayStats) f) {
    final key = dayKey(_now());
    _days[key] = f(_days[key] ?? const DayStats());
    _dirty = true;
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 1), () => unawaited(flush()));
  }

  /// Writes pending changes immediately.
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!_dirty) return;
    _dirty = false;
    await _store.save(Map.of(_days));
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(flush());
    super.dispose();
  }
}
