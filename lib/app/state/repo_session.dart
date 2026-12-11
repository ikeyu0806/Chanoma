import 'dart:async';

import '../../features/review/comment_store.dart';
import '../../features/review/review_controller.dart';
import '../../shared/git/git_service.dart';
import '../../shared/git/review_range.dart';
import 'app_state_store.dart';

/// Everything about one repository that panes must agree on: the notes, the
/// reviewed marks, and the saved range / test command. It is also the only
/// writer of `repos/<hash>.json`, so panes on the same repo cannot clobber
/// each other's saves.
class RepoSession {
  RepoSession._(this.key, this.root, this._store);

  /// Repo root when the folder is inside a git repository, else the folder.
  final String key;

  /// Repo root, or null outside a repository (nothing is persisted then).
  final String? root;
  final AppStateStore _store;

  final CommentStore comments = CommentStore();
  final ReviewedMarks marks = ReviewedMarks();

  ReviewRange _range = const ReviewRange.uncommitted();
  String? _testCommand;
  int _refs = 0;
  Timer? _timer;
  Future<void>? _loaded;

  /// The range last chosen in any pane.
  ReviewRange get range => _range;

  /// User override of the test command, shared by panes on this repo.
  String? get testCommand => _testCommand;

  /// Number of panes currently using this session.
  int get refs => _refs;

  void setRange(ReviewRange range) {
    if (range == _range) return;
    _range = range;
    _schedule();
  }

  void setTestCommand(String? command) {
    if (command == _testCommand) return;
    _testCommand = command;
    _schedule();
  }

  Future<void> _load() async {
    final r = root;
    if (r != null) {
      final state = await _store.loadRepoState(r);
      marks.replace(state.reviewed);
      comments.replaceAll(state.comments);
      _range = state.range;
      _testCommand = state.testCommand;
    }
    marks.addListener(_schedule);
    comments.addListener(_schedule);
  }

  void _schedule() {
    if (root == null) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), flush);
  }

  /// Writes the repo state now.
  void flush() {
    _timer?.cancel();
    _timer = null;
    final r = root;
    if (r == null) return;
    unawaited(
      _store.saveRepoState(
        r,
        RepoState(
          reviewed: marks.hashes,
          comments: comments.all,
          range: _range,
          testCommand: _testCommand,
        ),
      ),
    );
  }
}

/// Ref-counted registry of [RepoSession]s: opening the same repository in
/// several panes yields the same session.
class RepoSessions {
  RepoSessions(this._store, {GitService? git}) : _git = git ?? GitService();

  final AppStateStore _store;
  final GitService _git;
  final Map<String, RepoSession> _open = {};

  int get openCount => _open.length;

  /// Session for the repository containing [folder] (or the folder itself
  /// when it is not in a repository). Call [release] when done.
  Future<RepoSession> acquire(String folder) async {
    final root = await _git.repoRoot(folder);
    final key = root ?? folder;
    var session = _open[key];
    if (session == null) {
      session = RepoSession._(key, root, _store);
      _open[key] = session;
      session._loaded = session._load();
    }
    session._refs++;
    await session._loaded;
    return session;
  }

  void release(RepoSession session) {
    session._refs--;
    if (session._refs > 0) return;
    if (session._timer?.isActive ?? false) session.flush();
    session.marks.removeListener(session._schedule);
    session.comments.removeListener(session._schedule);
    if (identical(_open[session.key], session)) _open.remove(session.key);
  }
}
