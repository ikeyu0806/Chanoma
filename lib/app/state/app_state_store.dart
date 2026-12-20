import 'dart:convert';
import 'dart:io';

import '../../features/review/review_comment.dart';
import '../../shared/git/review_range.dart';
import '../../shared/theme/theme_controller.dart';
import '../../shared/utils/stable_hash.dart';

class RepoState {
  const RepoState({
    required this.reviewed,
    required this.comments,
    this.range = const ReviewRange.uncommitted(),
    this.testCommand,
  });

  /// path -> stableHash of the reviewed diff.
  final Map<String, String> reviewed;
  final List<ReviewComment> comments;
  final ReviewRange range;

  /// User override of the auto-detected test command.
  final String? testCommand;

  static const empty = RepoState(reviewed: {}, comments: []);
}

class AppStateStore {
  AppStateStore({Directory? baseDir})
    : _baseDir =
          baseDir ??
          Directory(
            '${Platform.environment['HOME']}/Library/Application Support/dev.ikeyu.ma',
          );

  final Directory _baseDir;

  /// Where memos are kept.
  Directory get draftsDir => Directory('${_baseDir.path}/drafts');

  File get _settingsFile => File('${_baseDir.path}/settings.json');

  File _repoFile(String repoRoot) =>
      File('${_baseDir.path}/repos/${stableHash(repoRoot)}.json');

  Future<Map<String, dynamic>> _readSettings() async {
    try {
      final file = _settingsFile;
      if (!await file.exists()) return {};
      final json = jsonDecode(await file.readAsString());
      if (json is Map<String, dynamic>) return json;
    } catch (_) {}
    return {};
  }

  Future<void> _settingsQueue = Future.value();

  /// Changes the settings one change at a time, so that two changes made
  /// together don't undo each other.
  Future<void> _changeSettings(void Function(Map<String, dynamic>) change) {
    final next = _settingsQueue.then((_) async {
      final settings = await _readSettings();
      change(settings);
      await _writeAtomic(_settingsFile, jsonEncode(settings));
    });
    _settingsQueue = next.catchError((_) {});
    return next;
  }

  Future<void> _updateSettings(String key, Object value) =>
      _changeSettings((settings) => settings[key] = value);

  Future<String?> loadLastFolder() async {
    final json = await _readSettings();
    final v = json['lastFolder'];
    return v is String ? v : null;
  }

  Future<void> saveLastFolder(String path) =>
      _updateSettings('lastFolder', path);

  /// Starts the next launch with no folder.
  Future<void> clearLastFolder() =>
      _changeSettings((settings) => settings.remove('lastFolder'));

  /// The open editors and groups saved for [folder], or null.
  Future<Map<String, dynamic>?> loadEditors(String folder) async {
    final json = await _readSettings();
    final v = json['editors:${stableHash(folder)}'];
    return v is Map<String, dynamic> ? v : null;
  }

  Future<void> saveEditors(String folder, Map<String, Object?> editors) =>
      _updateSettings('editors:${stableHash(folder)}', editors);

  Future<bool> loadSideBySide() async {
    final json = await _readSettings();
    return json['sideBySide'] == true;
  }

  Future<void> saveSideBySide(bool value) =>
      _updateSettings('sideBySide', value);

  Future<bool> loadShowAiNotes() async {
    final json = await _readSettings();
    return json['showAiNotes'] != false;
  }

  Future<void> saveShowAiNotes(bool value) =>
      _updateSettings('showAiNotes', value);

  Future<MaThemeMode> loadThemeMode() async {
    final json = await _readSettings();
    final v = json['themeMode'];
    for (final m in MaThemeMode.values) {
      if (m.name == v) return m;
    }
    return MaThemeMode.auto;
  }

  Future<void> saveThemeMode(MaThemeMode mode) =>
      _updateSettings('themeMode', mode.name);

  Future<double> loadTextScale() async {
    final json = await _readSettings();
    final v = json['textScale'];
    if (v is num) return (v.toDouble().clamp(0.8, 1.6) * 10).round() / 10;
    return 1.0;
  }

  Future<void> saveTextScale(double scale) =>
      _updateSettings('textScale', scale);

  static const defaultCommentTemplates = [
    'Add a test for this',
    'Check edge cases (empty, null, boundaries)',
    'Could this be simpler?',
    'Handle the error here',
    'Use a clearer name',
    'Explain the intent of this change',
  ];

  Future<List<String>> loadCommentTemplates() async {
    final json = await _readSettings();
    final v = json['commentTemplates'];
    if (v is List) {
      return [
        for (final e in v)
          if (e is String) e,
      ];
    }
    return defaultCommentTemplates;
  }

  Future<void> saveCommentTemplates(List<String> templates) =>
      _updateSettings('commentTemplates', templates);

  Future<RepoState> loadRepoState(String repoRoot) async {
    try {
      final file = _repoFile(repoRoot);
      if (!await file.exists()) return RepoState.empty;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return RepoState.empty;
      final reviewed = <String, String>{};
      final rawReviewed = json['reviewed'];
      if (rawReviewed is Map) {
        rawReviewed.forEach((k, v) {
          if (k is String && v is String) reviewed[k] = v;
        });
      }
      final comments = <ReviewComment>[];
      final rawComments = json['comments'];
      if (rawComments is List) {
        for (final c in rawComments) {
          if (c is Map<String, dynamic>) {
            comments.add(ReviewComment.fromJson(c));
          }
        }
      }
      final rawRange = json['range'];
      final range = rawRange is Map<String, dynamic>
          ? ReviewRange.fromJson(rawRange)
          : const ReviewRange.uncommitted();
      final rawCommand = json['testCommand'];
      return RepoState(
        reviewed: reviewed,
        comments: comments,
        range: range,
        testCommand: rawCommand is String && rawCommand.isNotEmpty
            ? rawCommand
            : null,
      );
    } catch (_) {
      return RepoState.empty;
    }
  }

  Future<void> saveRepoState(String repoRoot, RepoState state) async {
    await _writeAtomic(
      _repoFile(repoRoot),
      jsonEncode({
        'version': 1,
        'repoRoot': repoRoot,
        'reviewed': state.reviewed,
        'comments': [for (final c in state.comments) c.toJson()],
        'range': state.range.toJson(),
        if (state.testCommand != null) 'testCommand': state.testCommand,
      }),
    );
  }

  Future<void> _writeAtomic(File file, String content) async {
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(content, flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }
}
