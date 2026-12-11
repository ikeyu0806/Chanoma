import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../features/ai_notes/ai_notes_controller.dart';
import '../features/editor/drafts.dart';
import '../features/editor/edit_buffer.dart';
import '../features/editor/layout.dart';
import '../features/editor/widgets/split_view.dart';
import '../features/files/new_file.dart';
import '../features/files/widgets/file_tree_view.dart';
import '../features/files/widgets/new_file_dialog.dart';
import '../features/files/widgets/quick_open_dialog.dart';
import '../features/files/workspace_controller.dart';
import '../features/files/workspace_watcher.dart';
import '../features/focus/focus_timer.dart';
import '../features/focus/widgets/rest_overlay.dart';
import '../features/review/comment_progress.dart';
import '../features/review/comment_store.dart';
import '../features/review/review_comment.dart';
import '../features/review/review_controller.dart';
import '../features/review/review_prompt.dart';
import '../features/review/review_summary.dart';
import '../features/review/widgets/changes_list_view.dart';
import '../features/review/widgets/review_summary_dialog.dart';
import '../features/review/widgets/template_editor_dialog.dart';
import '../features/stats/widgets/stats_dialog.dart';
import '../features/test_runner/test_command.dart';
import '../features/test_runner/test_runner.dart';
import '../features/test_runner/widgets/test_command_dialog.dart';
import '../features/test_runner/widgets/test_panel.dart';
import '../shared/git/review_range.dart';
import '../shared/theme/ma_colors.dart';
import '../shared/theme/ma_theme_scope.dart';
import 'app_services.dart';
import 'commands/command_palette.dart';
import 'commands/commands.dart';
import 'commands/focus_utils.dart';
import 'editors/editor_group_view.dart';
import 'editors/editor_views.dart';
import 'platform/new_window.dart';
import 'state/app_state_store.dart';
import 'state/repo_session.dart';
import 'widgets/focus_status_bar.dart';
import 'widgets/window_header.dart';

const Duration _chordTimeout = Duration(milliseconds: 1500);
const Duration _zenEscWindow = Duration(milliseconds: 800);

/// The window, VS Code style: one folder, one sidebar (changes / files), an
/// editor area of groups with tabs, one status bar and every shortcut.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialFolder, this.stateStore});

  /// A folder passed on launch.
  final String? initialFolder;

  /// Where settings are saved; tests pass one under a temp folder.
  final AppStateStore? stateStore;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> implements CommandHost {
  late final AppServices _services = AppServices(stateStore: widget.stateStore);
  final EditorLayout _layout = EditorLayout();
  final WorkspaceController _workspace = WorkspaceController();
  final ReviewController _review = ReviewController();
  final AiNotesController _aiNotes = AiNotesController();
  final TestRunner _tests = TestRunner();
  final CommentStore _noComments = CommentStore();
  final ValueNotifier<int> _diskTick = ValueNotifier(0);
  late final Drafts _drafts = Drafts(_services.stateStore.draftsDir);
  late final EditBuffers _buffers = EditBuffers(isDraft: _drafts.isDraft);
  Set<String> _openDrafts = {};
  final ValueNotifier<String?> _hint = ValueNotifier(null);
  final FocusNode _rootFocus = FocusNode(debugLabel: 'window');
  final Map<String, GlobalKey<EditorGroupViewState>> _groupKeys = {};
  final List<AppCommand> _commands = buildCommands();
  late final Map<ShortcutActivator, VoidCallback> _bindings = commandBindings(
    _commands,
    this,
  );

  RepoSession? _session;
  String? _folder;
  bool _loading = false;
  int _loadToken = 0;
  SidebarMode _mode = SidebarMode.files;
  bool _showSidebar = true;
  bool _zen = false;
  int _zenEpoch = 0;
  DateTime _zenEscAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _testPanelOpen = false;
  String? _testCommandOverride;
  String? _detectedTestCommand;
  ReviewRange _lastRange = const ReviewRange.uncommitted();
  bool _restOverlayDismissed = false;
  FocusPhase _lastPhase = FocusPhase.focus;

  bool _editorsReady = false;
  bool _restoring = false;
  Timer? _saveTimer;

  bool _chordPending = false;
  Timer? _chordTimer;

  CommentStore get _comments => _session?.comments ?? _noComments;

  @override
  AppServices get services => _services;

  EditorGroupViewState? get _activeGroupView =>
      _groupKeys[_layout.activeGroupId]?.currentState;

  @override
  void initState() {
    super.initState();
    _review.onReviewed = _services.stats.recordReviewed;
    _review.addListener(_onReviewChange);
    _layout.addListener(_onLayoutChange);
    _services.timer.addListener(_onTimerChange);
    final initial = widget.initialFolder;
    if (initial != null) {
      unawaited(_loadFolder(initial));
    } else {
      unawaited(_restoreLastFolder());
    }
  }

  @override
  void dispose() {
    _loadToken++;
    _services.timer.removeListener(_onTimerChange);
    _layout.removeListener(_onLayoutChange);
    _review.removeListener(_onReviewChange);
    if (_saveTimer?.isActive ?? false) _saveEditors();
    _saveTimer?.cancel();
    _chordTimer?.cancel();
    _watcher.stop();
    _tests.dispose();
    _review.dispose();
    _aiNotes.dispose();
    _workspace.dispose();
    _noComments.dispose();
    _diskTick.dispose();
    _buffers.dispose();
    _hint.dispose();
    _rootFocus.dispose();
    _layout.dispose();
    final session = _session;
    if (session != null) _services.sessions.release(session);
    _services.dispose();
    super.dispose();
  }

  // ---- Folder ----

  Future<void> _restoreLastFolder() async {
    final last = await _services.stateStore.loadLastFolder();
    if (last == null || !mounted || _folder != null) return;
    if (await Directory(last).exists() && mounted && _folder == null) {
      await _loadFolder(last);
    }
  }

  @override
  Future<void> openFolder() async {
    final path = await getDirectoryPath(confirmButtonText: 'Open');
    if (path != null) await _loadFolder(path);
  }

  Future<void> _loadFolder(String path) async {
    if (_saveTimer?.isActive ?? false) _saveEditors();
    final token = ++_loadToken;
    _editorsReady = false;
    _tests.stop();
    _testCommandOverride = null;
    _detectedTestCommand = null;
    _restoring = true;
    _layout.reset();
    _restoring = false;
    setState(() {
      _folder = path;
      _loading = true;
    });
    await _workspace.openFolder(path);
    final session = await _services.sessions.acquire(path);
    if (!mounted || token != _loadToken) {
      _services.sessions.release(session);
      return;
    }
    final previous = _session;
    _session = session;
    _testCommandOverride = session.testCommand;
    _lastRange = session.range;
    await _review.open(path, marks: session.marks, range: session.range);
    if (previous != null) _services.sessions.release(previous);
    if (!mounted || token != _loadToken) return;
    unawaited(
      detectTestCommand(path).then((c) {
        if (mounted && _folder == path) {
          setState(() => _detectedTestCommand = c);
        }
      }),
    );
    unawaited(_services.stateStore.saveLastFolder(path));
    _watcher.start(path, _onDiskChange);
    unawaited(
      _aiNotes.load((_review.isRepo ? _review.repoRoot : null) ?? path),
    );
    setState(() {
      _mode = _review.isRepo ? SidebarMode.changes : SidebarMode.files;
      _loading = false;
    });
    await _restoreEditors(path, token);
  }

  Future<void> _restoreEditors(String folder, int token) async {
    final saved = await _services.stateStore.loadEditors(folder);
    if (!mounted || token != _loadToken) return;
    final restored = EditorLayout.fromJson(saved);
    if (restored != null) {
      final changed = {for (final c in _review.changes) c.path};
      restored.prune(
        (t) => t.kind == EditorKind.diff
            ? changed.contains(t.path)
            : File(t.path).existsSync(),
      );
      _restoring = true;
      _layout.replaceWith(restored);
      _restoring = false;
      _editorsReady = true;
    } else {
      _editorsReady = true;
      final first = _review.selectedPath;
      if (_review.isRepo && first != null) {
        _layout.open(EditorKind.diff, first, preview: true);
      }
    }
  }

  void _onDiskChange() {
    unawaited(_review.refresh());
    _aiNotes.scheduleReload();
    unawaited(_workspace.refreshTree());
    _diskTick.value++;
  }

  late final WorkspaceWatcher _watcher = WorkspaceWatcher();

  void _onReviewChange() {
    final session = _session;
    if (session != null && _review.range != _lastRange) {
      _lastRange = _review.range;
      session.setRange(_review.range);
    }
  }

  // ---- Layout persistence and sync ----

  void _onLayoutChange() {
    _tidyDrafts();
    if (_editorsReady && !_restoring && _folder != null) {
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 500), _saveEditors);
    }
    final a = _layout.activeEditor;
    if (a != null &&
        a.kind == EditorKind.diff &&
        _review.selectedPath != a.path &&
        _review.changes.any((c) => c.path == a.path)) {
      _review.select(a.path);
    }
  }

  /// Closing a memo with nothing in it throws it away.
  void _tidyDrafts() {
    final open = {
      for (final g in _layout.groups)
        for (final e in g.editors)
          if (e.kind == EditorKind.file && _drafts.isDraft(e.path)) e.path,
    };
    if (!_restoring) {
      for (final path in _openDrafts.difference(open)) {
        if (!_drafts.isBlank(path)) continue;
        _drafts.delete(path);
        _layout.forgetClosed(path);
      }
    }
    _openDrafts = open;
  }

  void _saveEditors() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final folder = _folder;
    if (folder == null || !_editorsReady) return;
    unawaited(_services.stateStore.saveEditors(folder, _layout.toJson()));
  }

  void _onTimerChange() {
    final t = _services.timer;
    if (t.phase != _lastPhase) {
      _lastPhase = t.phase;
      if (_restOverlayDismissed) setState(() => _restOverlayDismissed = false);
    }
  }

  // ---- Opening editors ----

  void _openDiff(String path, {bool preview = true}) {
    _layout.open(EditorKind.diff, path, preview: preview);
  }

  void _openFile(String absolutePath, {bool preview = true}) {
    _layout.open(EditorKind.file, absolutePath, preview: preview);
  }

  // ---- CommandHost: editors and groups ----

  @override
  void closeEditor() => _layout.closeActive();

  @override
  void closeGroupEditors() => _layout.closeGroupEditors(_layout.activeGroupId);

  @override
  void closeAllEditors() => _layout.closeAll();

  @override
  void reopenEditor() => _layout.reopenClosed();

  @override
  void nextEditor() => _layout.stepEditor(1);

  @override
  void previousEditor() => _layout.stepEditor(-1);

  @override
  void openEditorAt(int index) => _layout.activateAt(index);

  @override
  void splitEditor(SplitAxis axis) => _layout.split(axis);

  @override
  void focusGroupAt(int index) => _layout.focusGroupAt(index);

  @override
  void focusGroupInDirection(GroupDirection dir) {
    final rects = <String, Rect>{};
    for (final g in _layout.groups) {
      final box = _groupKeys[g.id]?.currentContext?.findRenderObject();
      if (box is RenderBox && box.hasSize && box.attached) {
        rects[g.id] = box.localToGlobal(Offset.zero) & box.size;
      }
    }
    _layout.focusDirection(dir, rects);
  }

  @override
  void keepEditor() => _layout.keepActive();

  // ---- CommandHost: views ----

  @override
  void toggleSidebar() => setState(() => _showSidebar = !_showSidebar);

  @override
  void showExplorer() => setState(() {
    _mode = SidebarMode.files;
    _showSidebar = true;
  });

  @override
  void showChanges() => setState(() {
    _mode = SidebarMode.changes;
    _showSidebar = true;
  });

  @override
  void toggleZen() => setState(() {
    _zen = !_zen;
    _zenEpoch++;
  });

  @override
  void newWindow() => unawaited(openNewWindow(_folder));

  @override
  void closeWindow() => unawaited(_services.menuBar.closeWindow());

  @override
  void openPalette() {
    unawaited(
      showCommandPalette(context, _commands).then((command) {
        if (command != null && mounted) command.run(this);
      }),
    );
  }

  @override
  void cycleTheme() => MaThemeScope.of(context).cycleMode();

  @override
  void showStats() => showStatsDialog(context, _services.stats);

  @override
  Future<void> quickOpen() async {
    final root = _workspace.rootPath;
    if (root == null) return;
    final repoRoot = _review.isRepo ? _review.repoRoot : null;
    final changed = <String, String>{}; // workspace-relative -> repo-relative
    if (repoRoot != null) {
      for (final c in _review.changes) {
        final rel = p.posix.joinAll(
          p.split(p.relative(p.join(repoRoot, c.path), from: root)),
        );
        if (!rel.startsWith('..')) changed[rel] = c.path;
      }
    }
    final chosen = await showQuickOpenDialog(
      context,
      loadFiles: _workspace.allFiles,
      changedPaths: changed.keys.toSet(),
    );
    if (chosen == null || !mounted) return;
    final repoPath = changed[chosen];
    if (repoPath != null) {
      setState(() => _mode = SidebarMode.changes);
      _openDiff(repoPath);
    } else {
      setState(() => _mode = SidebarMode.files);
      final abs = p.join(root, chosen);
      _openFile(abs);
      unawaited(_workspace.expandTo(abs));
    }
  }

  // ---- CommandHost: the active editor ----

  @override
  void openFind() => _activeGroupView?.openFind();

  @override
  bool findNext() => _activeGroupView?.findNext() ?? false;

  @override
  bool findPrevious() => _activeGroupView?.findPrevious() ?? false;

  @override
  bool scrollToTop() => _activeGroupView?.scrollToTop() ?? false;

  @override
  bool scrollToBottom() => _activeGroupView?.scrollToBottom() ?? false;

  @override
  void goToLine() {
    final view = _activeGroupView;
    if (view == null) return;
    if (!view.canGoToLine) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(_snackBar('Go to line works in file editors'));
      return;
    }
    unawaited(
      _askLine().then((line) {
        if (line != null && mounted) view.goToLine(line);
      }),
    );
  }

  Future<int?> _askLine() {
    final controller = TextEditingController();
    return showDialog<int>(
      context: context,
      barrierColor: Colors.black26,
      builder: (context) => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 80),
          child: Material(
            color: MaColors.surface,
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 320,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: TextField(
                  key: const Key('go-to-line-field'),
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  style: TextStyle(fontSize: 14, color: MaColors.text),
                  decoration: InputDecoration(
                    hintText: 'go to line',
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: MaColors.textMuted,
                    ),
                    border: InputBorder.none,
                  ),
                  onSubmitted: (v) =>
                      Navigator.of(context).pop(int.tryParse(v.trim())),
                ),
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(controller.dispose);
  }

  // ---- CommandHost: editing files ----

  @override
  bool startInsert(String key) => _activeGroupView?.startInsert(key) ?? false;

  @override
  bool openExCommand() => _activeGroupView?.openCommandLine() ?? false;

  @override
  bool saveFile() => _activeGroupView?.save() ?? false;

  /// Opens a memo, ready to type in.
  @override
  void newMemo() {
    final String path;
    try {
      path = _drafts.create();
    } on FileSystemException catch (e) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          _snackBar('Couldn\'t create: ${e.osError?.message ?? e.message}'),
        );
      return;
    }
    _buffers.open(path, '').enterInsert();
    _openFile(path, preview: false);
  }

  Future<void> _saveDraft(String path, {bool close = false}) async {
    final root = _workspace.rootPath;
    if (root == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(_snackBar('Open a folder to save this in'));
      return;
    }
    final draft = _buffers.of(path);
    if (draft == null) return;
    final entry = await showNewFileDialog(
      context,
      root: root,
      content: draft.text,
    );
    if (entry == null || !mounted) return;
    if (!close && draft.mode == EditMode.insert) {
      // Keep typing where the caret was.
      final saved = _buffers.open(entry.path, draft.text);
      saved.controller.selection = draft.controller.selection;
      saved.enterInsert();
    }
    _layout.replaceFile(path, entry.path);
    _drafts.delete(path);
    if (close) _layout.closeActive();
    await _workspace.refreshTree();
    await _workspace.expandTo(entry.path);
  }

  @override
  Future<void> openDraft() async {
    final name = await showQuickOpenDialog(
      context,
      loadFiles: () async => _drafts.names(),
      changedPaths: const {},
    );
    if (name == null || !mounted) return;
    _openFile(p.join(_drafts.dir.path, name), preview: false);
  }

  @override
  Future<void> newFile() async {
    final root = _workspace.rootPath;
    if (root == null) return;
    final active = _layout.activeEditor;
    final start = newFileStartFolder(
      root,
      active?.kind == EditorKind.file ? active!.path : null,
    );
    final entry = await showNewFileDialog(context, root: root, start: start);
    if (entry == null || !mounted) return;
    setState(() {
      _mode = SidebarMode.files;
      _showSidebar = true;
    });
    await _workspace.refreshTree();
    await _workspace.expandTo(
      entry.isDirectory ? p.join(entry.path, '_') : entry.path,
    );
    if (entry.isDirectory || !mounted) return;
    _openFile(entry.path, preview: false);
    // Start typing in the new file once its editor has loaded it.
    for (var i = 0; i < 20 && mounted; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (_layout.activeEditor?.path != entry.path) return;
      if (startInsert('i')) return;
    }
  }

  // ---- CommandHost: review ----

  @override
  bool markReviewedAndNext() {
    final active = _layout.activeEditor;
    if (!_review.isRepo || active == null || active.kind != EditorKind.diff) {
      return false;
    }
    if (textFieldFocused()) return false;
    if (_review.selectedPath != active.path) _review.select(active.path);
    _review.markReviewedAndNext();
    final next = _review.selectedPath;
    if (next != null && next != active.path) _openDiff(next);
    return true;
  }

  @override
  bool nextFile() => _stepFile(1);

  @override
  bool previousFile() => _stepFile(-1);

  bool _stepFile(int delta) {
    if (!_review.isRepo || _review.changes.isEmpty) return false;
    final active = _layout.activeEditor;
    final onDiff = active?.kind == EditorKind.diff;
    if (_mode != SidebarMode.changes && !onDiff) return false;
    if (onDiff && _review.selectedPath != active!.path) {
      _review.select(active.path);
    }
    if (_review.selectedPath == null) {
      _review.select(_review.changes.first.path);
    } else if (onDiff || _layout.editorCount > 0) {
      delta > 0 ? _review.selectNext() : _review.selectPrevious();
    }
    final path = _review.selectedPath;
    if (path != null) _openDiff(path);
    return true;
  }

  @override
  Future<void> copyNotes() async {
    if (!_review.isRepo) return;
    final messenger = ScaffoldMessenger.of(context);
    final unsent = _comments.unsent;
    if (unsent.isEmpty) {
      messenger.showSnackBar(_snackBar('No unsent notes'));
      return;
    }
    final n = unsent.length;
    await Clipboard.setData(ClipboardData(text: buildReviewPrompt(unsent)));
    _comments.markSent([for (final c in unsent) c.id], _review.diffHashOf);
    _services.stats.recordCommentsSent(n);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        _snackBar(
          'Copied $n ${n == 1 ? 'note' : 'notes'}. Paste ${n == 1 ? 'it' : 'them'} into Claude Code.',
        ),
      );
  }

  @override
  void showSummary() {
    final root = _review.repoRoot;
    if (root == null) return;
    showReviewSummaryDialog(
      context,
      buildReviewSummary(
        repoName: p.basename(root),
        rangeLabel: _review.range.label,
        changes: _review.changes,
        isReviewed: _review.isReviewed,
        additionsOf: _review.additionsOf,
        deletionsOf: _review.deletionsOf,
        risksOf: _review.risksOf,
        comments: _comments.all,
        stateOf: _commentState,
        focusSessions: _services.stats.today.focusSessions,
      ),
    );
  }

  CommentState _commentState(ReviewComment c) =>
      commentStateOf(c, _review.diffHashOf(c.path));

  @override
  Future<void> runTests() async {
    final root = _workspace.rootPath;
    if (root == null) return;
    setState(() => _testPanelOpen = true);
    final command = _testCommandOverride ?? await detectTestCommand(root);
    if (!mounted || _workspace.rootPath != root) return;
    setState(() => _detectedTestCommand = command);
    if (command != null) await _tests.run(root, command);
  }

  Future<void> _editTestCommand() async {
    final result = await showTestCommandDialog(
      context,
      _testCommandOverride ?? _detectedTestCommand,
    );
    if (result == null || !mounted) return;
    setState(() => _testCommandOverride = result.isEmpty ? null : result);
    _session?.setTestCommand(_testCommandOverride);
  }

  Future<void> _editTemplates() async {
    final result = await showTemplateEditorDialog(
      context,
      _services.templates.items,
    );
    if (result == null) return;
    _services.templates.replace(result);
    unawaited(_services.stateStore.saveCommentTemplates(result));
  }

  SnackBar _snackBar(String text) {
    return SnackBar(
      content: Text(
        text,
        style: TextStyle(fontSize: 13, color: MaColors.surface),
      ),
      behavior: SnackBarBehavior.floating,
      backgroundColor: MaColors.text,
      width: 460,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      duration: const Duration(seconds: 4),
    );
  }

  // ---- Keys ----

  static bool _isModifier(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.metaLeft ||
      k == LogicalKeyboardKey.metaRight ||
      k == LogicalKeyboardKey.shiftLeft ||
      k == LogicalKeyboardKey.shiftRight ||
      k == LogicalKeyboardKey.controlLeft ||
      k == LogicalKeyboardKey.controlRight ||
      k == LogicalKeyboardKey.altLeft ||
      k == LogicalKeyboardKey.altRight ||
      k == LogicalKeyboardKey.capsLock;

  void _startChord() {
    _chordPending = true;
    _hint.value = '⌘K …';
    _chordTimer?.cancel();
    _chordTimer = Timer(_chordTimeout, _endChord);
  }

  void _endChord() {
    _chordTimer?.cancel();
    _chordTimer = null;
    _chordPending = false;
    _hint.value = null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (_chordPending) {
      if (_isModifier(key)) return KeyEventResult.ignored;
      _endChord();
      if (key == LogicalKeyboardKey.escape) return KeyEventResult.handled;
      for (final c in _commands) {
        for (final a in c.chords) {
          if (a.accepts(event, keyboard)) {
            c.run(this);
            return KeyEventResult.handled;
          }
        }
      }
      return KeyEventResult.handled;
    }
    if (chordPrefix.accepts(event, keyboard)) {
      _startChord();
      return KeyEventResult.handled;
    }
    if (textFieldFocused()) return KeyEventResult.ignored;
    if (_zen && key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      final now = DateTime.now();
      if (now.difference(_zenEscAt) < _zenEscWindow) {
        _zenEscAt = DateTime.fromMillisecondsSinceEpoch(0);
        toggleZen();
      } else {
        _zenEscAt = now;
      }
      return KeyEventResult.handled;
    }
    for (final c in _commands) {
      for (final a in c.keyActivators) {
        if (a.accepts(event, keyboard)) {
          return c.run(this) ? KeyEventResult.handled : KeyEventResult.ignored;
        }
      }
    }
    final char = event.character;
    if (char != null &&
        event is KeyDownEvent &&
        !keyboard.isMetaPressed &&
        !keyboard.isControlPressed &&
        !keyboard.isAltPressed) {
      for (final c in _commands) {
        if (c.characters.contains(char)) {
          return c.run(this) ? KeyEventResult.handled : KeyEventResult.ignored;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  // ---- Build ----

  GlobalKey<EditorGroupViewState> _keyFor(String id) =>
      _groupKeys.putIfAbsent(id, () => GlobalKey<EditorGroupViewState>());

  EditorEnv _env() => EditorEnv(
    services: _services,
    workspace: _workspace,
    review: _review,
    comments: _comments,
    aiNotes: _aiNotes,
    buffers: _buffers,
    diskTick: _diskTick,
    loading: _loading,
    editTemplates: _editTemplates,
    openFolder: openFolder,
    focusWindow: _rootFocus.requestFocus,
    saveDraft: _saveDraft,
    deleteDraft: _drafts.delete,
  );

  Widget _buildNode(GroupNode node, EditorEnv env, int groupCount) {
    if (node is EditorGroup) {
      return EditorGroupView(
        key: _keyFor(node.id),
        group: node,
        layout: _layout,
        env: env,
        focused: node.id == _layout.activeGroupId,
        showTabBar: !_zen,
        showFocus: groupCount > 1,
        onActivated: () => _layout.focusGroup(node.id),
        padding: _zen
            ? const EdgeInsets.symmetric(horizontal: 56)
            : EdgeInsets.zero,
      );
    }
    final split = node as GroupSplit;
    return SplitView(
      axis: split.axis,
      ratio: split.ratio,
      first: _buildNode(split.first, env, groupCount),
      second: _buildNode(split.second, env, groupCount),
      onRatioChanged: (r) => _layout.setRatio(split, r),
    );
  }

  String? _activeFilePath() {
    final a = _layout.activeEditor;
    if (a == null) return null;
    if (a.kind == EditorKind.file) return a.path;
    final root = _review.repoRoot;
    return root == null ? null : p.join(root, a.path);
  }

  String? _activeDiffPath() {
    final a = _layout.activeEditor;
    return a != null && a.kind == EditorKind.diff ? a.path : null;
  }

  Widget _buildSidebar() {
    if (_workspace.rootPath == null) return const SizedBox();
    return _mode == SidebarMode.changes
        ? ChangesListView(
            _review,
            _comments,
            activePath: _activeDiffPath(),
            onOpen: (path, {bool pin = false}) =>
                _openDiff(path, preview: !pin),
          )
        : FileTreeView(
            _workspace,
            activePath: _activeFilePath(),
            onNewFile: newFile,
            onOpen: (path, {bool pin = false}) =>
                _openFile(path, preview: !pin),
          );
  }

  Widget _buildEditorArea() {
    final env = _env();
    final live = {for (final g in _layout.groups) g.id};
    _groupKeys.removeWhere((id, _) => !live.contains(id));
    return Container(
      decoration: BoxDecoration(
        color: MaColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(child: _buildNode(_layout.root, env, live.length)),
          if (_testPanelOpen && !_zen)
            TestPanel(
              runner: _tests,
              command: _testCommandOverride ?? _detectedTestCommand,
              onRun: runTests,
              onEditCommand: _editTestCommand,
              onClose: () => setState(() => _testPanelOpen = false),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppServicesScope(
      services: _services,
      child: CallbackShortcuts(
        bindings: _bindings,
        child: Focus(
          focusNode: _rootFocus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) {
              if (!_rootFocus.hasFocus) _rootFocus.requestFocus();
            },
            child: Scaffold(
              backgroundColor: MaColors.background,
              body: ListenableBuilder(
                listenable: Listenable.merge([
                  _layout,
                  _review,
                  _comments,
                  _workspace,
                ]),
                builder: (context, _) => _buildBody(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    final root = _workspace.rootPath;
    return Column(
      children: [
        if (!_zen) ...[
          WindowHeader(
            root: root,
            branch: _review.isRepo ? _review.branch : null,
            mode: _mode,
            unsentNotes: _comments.unsent.length,
            tests: _tests,
            onToggleTestPanel: () =>
                setState(() => _testPanelOpen = !_testPanelOpen),
            onSummary: showSummary,
            onCopyNotes: copyNotes,
            onMode: (m) => setState(() {
              _mode = m;
              _showSidebar = true;
            }),
            onMemo: newMemo,
            onOpenFolder: openFolder,
          ),
          Container(
            height: 3,
            color: MaColors.track,
            child: Align(
              alignment: Alignment.centerLeft,
              child: AnimatedFractionallySizedBox(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                widthFactor: _mode == SidebarMode.changes
                    ? _review.progress
                    : 0,
                child: Container(color: MaColors.accent),
              ),
            ),
          ),
        ],
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: _zen
                    ? const EdgeInsets.fromLTRB(0, 28, 0, 28)
                    : const EdgeInsets.all(10),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final sidebarWidth = (box.maxWidth * 0.3).clamp(
                      140.0,
                      240.0,
                    );
                    return Row(
                      children: [
                        if (_showSidebar && !_zen) ...[
                          SizedBox(width: sidebarWidth, child: _buildSidebar()),
                          const SizedBox(width: 10),
                        ],
                        Expanded(child: _buildEditorArea()),
                      ],
                    );
                  },
                ),
              ),
              if (_zen) _ZenHint(key: ValueKey(_zenEpoch)),
              ListenableBuilder(
                listenable: _services.timer,
                builder: (context, _) {
                  final t = _services.timer;
                  final show =
                      t.isRunning &&
                      t.phase != FocusPhase.focus &&
                      !_restOverlayDismissed;
                  if (!show) return const SizedBox.shrink();
                  return RestOverlay(
                    timer: t,
                    onDismiss: () =>
                        setState(() => _restOverlayDismissed = true),
                  );
                },
              ),
            ],
          ),
        ),
        if (!_zen)
          FocusStatusBar(
            timer: _services.timer,
            stats: _services.stats,
            textScale: _services.textScale,
            hint: _hint,
          ),
      ],
    );
  }
}

/// A faint line shown when zen mode starts; it fades away on its own.
class _ZenHint extends StatelessWidget {
  const _ZenHint({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 6,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: 0),
          duration: const Duration(milliseconds: 3200),
          curve: const Interval(0.55, 1, curve: Curves.easeOut),
          builder: (context, v, _) => Opacity(
            opacity: v,
            child: Center(
              child: Text(
                'zen  ·  ⌘K Z or esc esc to leave',
                style: TextStyle(fontSize: 11, color: MaColors.textMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
