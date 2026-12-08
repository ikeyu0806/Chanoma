import 'dart:convert';
import 'dart:io';

import '../review/review_comment.dart';
import '../review/stable_hash.dart';

class RepoState {
  const RepoState({required this.reviewed, required this.comments});

  /// path -> stableHash of the reviewed diff.
  final Map<String, String> reviewed;
  final List<ReviewComment> comments;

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

  File get _settingsFile => File('${_baseDir.path}/settings.json');

  File _repoFile(String repoRoot) =>
      File('${_baseDir.path}/repos/${stableHash(repoRoot)}.json');

  Future<String?> loadLastFolder() async {
    try {
      final file = _settingsFile;
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is Map && json['lastFolder'] is String) {
        return json['lastFolder'] as String;
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveLastFolder(String path) async {
    await _writeAtomic(_settingsFile, jsonEncode({'lastFolder': path}));
  }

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
      return RepoState(reviewed: reviewed, comments: comments);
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
