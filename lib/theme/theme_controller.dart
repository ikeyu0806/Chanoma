import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ma_colors.dart';
import 'ma_palette.dart';

enum MaThemeMode { auto, day, night }

String themeModeLabel(MaThemeMode m) => switch (m) {
      MaThemeMode.auto => 'auto',
      MaThemeMode.day => 'day',
      MaThemeMode.night => 'night',
    };

class ThemeController extends ChangeNotifier {
  ThemeController({
    DateTime Function()? now,
    MaThemeMode mode = MaThemeMode.auto,
    bool autoTick = true,
  })  : _now = now ?? DateTime.now,
        // ignore: prefer_initializing_formals
        _mode = mode {
    _resolved = _resolve();
    if (autoTick) {
      _timer = Timer.periodic(const Duration(minutes: 1), (_) => reevaluate());
    }
  }

  final DateTime Function() _now;
  MaThemeMode _mode;
  late MaPalette _resolved;
  Timer? _timer;

  MaThemeMode get mode => _mode;
  MaPalette get palette => _resolved;

  MaPalette _resolve() {
    switch (_mode) {
      case MaThemeMode.day:
        return MaPalette.day;
      case MaThemeMode.night:
        return MaPalette.night;
      case MaThemeMode.auto:
        final h = _now().hour;
        return (h >= 18 || h < 6) ? MaPalette.night : MaPalette.day;
    }
  }

  void setMode(MaThemeMode m) {
    if (m == _mode) return;
    _mode = m;
    _resolved = _resolve();
    MaColors.activate(_resolved);
    notifyListeners();
  }

  void cycleMode() => setMode(
        MaThemeMode.values[(_mode.index + 1) % MaThemeMode.values.length],
      );

  void reevaluate() {
    if (_mode != MaThemeMode.auto) return;
    final next = _resolve();
    if (identical(next, _resolved)) return;
    _resolved = next;
    MaColors.activate(_resolved);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
