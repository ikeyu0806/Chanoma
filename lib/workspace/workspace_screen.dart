import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../ai/ai_notes_controller.dart';
import '../ai/claude_log_reader.dart';
import '../focus/focus_timer.dart';
import '../focus/phase_notifier.dart';
import '../git/diff_parser.dart';
import '../highlight/language_detector.dart';
import '../git/git_service.dart';
import '../persistence/app_state_store.dart';
import '../platform/menu_bar.dart';
import '../review/comment_progress.dart';
import '../review/comment_store.dart';
import '../review/comment_templates.dart';
import '../review/generated_files.dart';
import '../review/review_comment.dart';
import '../review/review_controller.dart';
import '../review/review_prompt.dart';
import '../review/review_summary.dart';
import '../review/risk_detector.dart';
import '../review/workspace_watcher.dart';
import '../search/find_controller.dart';
import '../settings/text_scale_controller.dart';
import '../stats/daily_stats.dart';
import '../theme/ma_theme_scope.dart';
import '../theme/theme_controller.dart';
import '../tests/test_command.dart';
import '../tests/test_runner.dart';
import '../theme/ma_colors.dart';
import '../widgets/ai_notes_panel.dart';
import '../widgets/changes_list_view.dart';
import '../widgets/code_view.dart';
import '../widgets/diff_view.dart';
import '../widgets/empty_state.dart';
import '../widgets/file_tree_view.dart';
import '../widgets/find_bar.dart';
import '../widgets/focus_status_bar.dart';
import '../widgets/markdown_diff_view.dart';
import '../widgets/markdown_view.dart';
import '../widgets/quick_open_dialog.dart';
import '../widgets/review_summary_dialog.dart';
import '../widgets/risk_chips.dart';
import '../widgets/stats_dialog.dart';
import '../widgets/template_editor_dialog.dart';
import '../widgets/rest_overlay.dart';
import '../widgets/test_command_dialog.dart';
import '../widgets/test_panel.dart';
import '../widgets/zen/brush_marks.dart';
import '../widgets/zen/enso.dart';
import '../widgets/zen/ink_wash.dart';
import 'workspace_controller.dart';

enum _Mode { changes, files }

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, this.initialFolder, this.stateStore});

  final String? initialFolder;

  /// Where settings are saved; tests pass one under a temp folder.
  final AppStateStore? stateStore;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  late final WorkspaceController _workspace;
  late final ReviewController _review;
  late final WorkspaceWatcher _watcher;
  final CommentStore _comments = CommentStore();
  final CommentTemplates _templates = CommentTemplates();
  late final AppStateStore _stateStore = widget.stateStore ?? AppStateStore();
  Timer? _saveTimer;
  String? _repoRootForState;
  bool _restoring = false;
  int _fileCommentRequest = 0;
  _Mode _mode = _Mode.files;
  bool _showMarkdownSource = false;
  bool _sideBySide = false;
  final AiNotesController _aiNotes = AiNotesController();
  bool _showAiNotes = true;
  bool _mdDiffRendered = true;
  String? _lastSelectedPath;
  String? _lastReviewPath;
  final StatsController _stats = StatsController();
  final MenuBarBridge _menuBar = MenuBarBridge();
  late final FocusTimer _timer = FocusTimer(
    onPhaseEnd: (f, n) => unawaited(notifyPhaseEnd(f, n)),
    onPhaseComplete: (f, d) {
      if (f == FocusPhase.focus) _stats.recordFocus(d);
    },
  );
  final TextScaleController _textScale = TextScaleController();
  final FindController _find = FindController();
  final TestRunner _tests = TestRunner();
  bool _testPanelOpen = false;
  String? _testCommandOverride;
  String? _detectedTestCommand;
  (_Mode, String?)? _findContext;
  bool _restOverlayDismissed = false;
  FocusPhase _lastPhase = FocusPhase.focus;

  @override
  void initState() {
    super.initState();
    _workspace = WorkspaceController();
    _review = ReviewController()..onReviewed = _stats.recordReviewed;
    _watcher = WorkspaceWatcher();
    _review.addListener(_scheduleSave);
    _comments.addListener(_scheduleSave);
    _timer.addListener(_onTimerChange);
    unawaited(_stats.load());
    _menuBar.setToggleHandler(_timer.toggle);
    _updateMenuBar();
    unawaited(
      _stateStore.loadSideBySide().then((v) {
        if (mounted && v != _sideBySide) setState(() => _sideBySide = v);
      }),
    );
    unawaited(
      _stateStore.loadTextScale().then((v) {
        if (mounted) _textScale.setScale(v);
      }),
    );
    _textScale.addListener(_onTextScaleChange);
    unawaited(
      _stateStore.loadShowAiNotes().then((v) {
        if (mounted && v != _showAiNotes) setState(() => _showAiNotes = v);
      }),
    );
    unawaited(
      _stateStore.loadCommentTemplates().then((v) {
        if (mounted) _templates.replace(v);
      }),
    );
    final initial = widget.initialFolder;
    if (initial != null) {
      unawaited(_loadFolder(initial));
    } else {
      unawaited(_restoreLastFolder());
    }
  }

  Future<void> _restoreLastFolder() async {
    final last = await _stateStore.loadLastFolder();
    if (last == null || !mounted) return;
    if (await Directory(last).exists() && mounted) await _loadFolder(last);
  }

  void _updateMenuBar() {
    unawaited(
      _menuBar.setTitle(
        menuBarTitle(
          _timer.phase,
          _timer.isRunning,
          _timer.remaining,
          _timer.currentPhaseDuration,
        ),
      ),
    );
  }

  void _onTimerChange() {
    _updateMenuBar();
    if (_timer.phase != _lastPhase) {
      _lastPhase = _timer.phase;
      if (_restOverlayDismissed) setState(() => _restOverlayDismissed = false);
    }
  }

  void _scheduleSave() {
    if (_restoring || _repoRootForState == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), _saveNow);
  }

  void _saveNow() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final root = _repoRootForState;
    if (root == null) return;
    unawaited(
      _stateStore.saveRepoState(
        root,
        RepoState(
          reviewed: _review.reviewedHashes,
          comments: _comments.all,
          range: _review.range,
          testCommand: _testCommandOverride,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _review.removeListener(_scheduleSave);
    _comments.removeListener(_scheduleSave);
    _timer.removeListener(_onTimerChange);
    _timer.dispose();
    _stats.dispose();
    _textScale.dispose();
    _find.dispose();
    _tests.dispose();
    if (_saveTimer?.isActive ?? false) _saveNow();
    _watcher.stop();
    _review.dispose();
    _comments.dispose();
    _templates.dispose();
    _aiNotes.dispose();
    _workspace.dispose();
    super.dispose();
  }

  Future<void> _openFolder() async {
    final path = await getDirectoryPath(confirmButtonText: 'Open');
    if (path != null) await _loadFolder(path);
  }

  Future<void> _loadFolder(String path) async {
    if (_saveTimer?.isActive ?? false) _saveNow();
    _restoring = true;
    _repoRootForState = null;
    _comments.clear();
    _tests.stop();
    _find.close();
    _testCommandOverride = null;
    _detectedTestCommand = null;
    await _workspace.openFolder(path);
    final root = await GitService().repoRoot(path);
    if (root != null) {
      final state = await _stateStore.loadRepoState(root);
      await _review.open(path, reviewed: state.reviewed, range: state.range);
      _comments.replaceAll(state.comments);
      _testCommandOverride = state.testCommand;
    } else {
      await _review.open(path);
    }
    _repoRootForState = root;
    _restoring = false;
    unawaited(
      detectTestCommand(path).then((c) {
        if (mounted && _workspace.rootPath == path) {
          setState(() => _detectedTestCommand = c);
        }
      }),
    );
    unawaited(_stateStore.saveLastFolder(path));
    if (!mounted) return;
    setState(() => _mode = _review.isRepo ? _Mode.changes : _Mode.files);
    _watcher.start(path, _onDiskChange);
    unawaited(
      _aiNotes.load((_review.isRepo ? _review.repoRoot : null) ?? path),
    );
  }

  Future<void> _quickOpen() async {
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
      setState(() => _mode = _Mode.changes);
      _review.select(repoPath);
    } else {
      setState(() => _mode = _Mode.files);
      await _workspace.revealFile(p.join(root, chosen));
    }
  }

  void _openFind() {
    if (_workspace.rootPath == null) return;
    _find.open();
  }

  Future<void> _runTests() async {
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
    _scheduleSave();
  }

  Widget _testPill() {
    return ListenableBuilder(
      listenable: _tests,
      builder: (context, _) {
        final String label;
        final Color bg;
        final Color fg;
        switch (_tests.status) {
          case TestRunStatus.passed:
            label = 'tests ✓';
            bg = MaColors.accentSoft;
            fg = MaColors.accentText;
          case TestRunStatus.failed:
            label = 'tests ✗';
            bg = MaColors.removedBg;
            fg = MaColors.removed;
          case TestRunStatus.running:
            label = 'running tests…';
            bg = MaColors.selection;
            fg = MaColors.selectionText;
          case TestRunStatus.idle:
          case TestRunStatus.stopped:
            return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: TextButton(
            style: TextButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              textStyle: const TextStyle(fontSize: 12),
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
            onPressed: () => setState(() => _testPanelOpen = !_testPanelOpen),
            child: Text(label),
          ),
        );
      },
    );
  }

  void _toggleSideBySide() {
    setState(() => _sideBySide = !_sideBySide);
    unawaited(_stateStore.saveSideBySide(_sideBySide));
  }

  void _toggleAiNotes() {
    setState(() => _showAiNotes = !_showAiNotes);
    unawaited(_stateStore.saveShowAiNotes(_showAiNotes));
  }

  Future<List<String>?> _loadNewFileLines(String path) async {
    final root = _review.repoRoot;
    if (root == null) return null;
    try {
      final file = File(p.join(root, path));
      if (!await file.exists() || await file.length() > 2 * 1024 * 1024) {
        return null;
      }
      final bytes = await file.readAsBytes();
      if (bytes.contains(0)) return null;
      return const LineSplitter().convert(utf8.decode(bytes));
    } catch (_) {
      return null;
    }
  }

  Future<void> _copyPrompt() async {
    if (_mode != _Mode.changes) return;
    final messenger = ScaffoldMessenger.of(context);
    final unsent = _comments.unsent;
    if (unsent.isEmpty) {
      messenger.showSnackBar(_snackBar('No unsent notes'));
      return;
    }
    final n = unsent.length;
    await Clipboard.setData(ClipboardData(text: buildReviewPrompt(unsent)));
    _comments.markSent([for (final c in unsent) c.id], _review.diffHashOf);
    _stats.recordCommentsSent(n);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(_snackBar('Copied $n ${n == 1 ? 'note' : 'notes'}. Paste ${n == 1 ? 'it' : 'them'} into Claude Code.'));
  }

  Future<void> _editTemplates() async {
    final result = await showTemplateEditorDialog(context, _templates.items);
    if (result == null) return;
    _templates.replace(result);
    unawaited(_stateStore.saveCommentTemplates(result));
  }

  void _showSummary() {
    final root = _review.repoRoot;
    if (_mode != _Mode.changes || root == null) return;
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
        focusSessions: _stats.today.focusSessions,
      ),
    );
  }

  CommentState _commentState(ReviewComment c) =>
      commentStateOf(c, _review.diffHashOf(c.path));

  SnackBar _snackBar(String text, {SnackBarAction? action}) {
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
      action: action,
    );
  }

  double _savedTextScale = 1.0;

  void _onTextScaleChange() {
    if (_textScale.scale == _savedTextScale) return;
    _savedTextScale = _textScale.scale;
    unawaited(_stateStore.saveTextScale(_savedTextScale));
  }

  void _onDiskChange() {
    unawaited(_review.refresh());
    _aiNotes.scheduleReload();
    unawaited(_workspace.refreshTree());
    if (_mode == _Mode.files) unawaited(_workspace.reloadSelectedFile());
  }

  @override
  Widget build(BuildContext context) {
    final themeController = MaThemeScope.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyL, meta: true, shift: true):
            themeController.cycleMode,
        const SingleActivator(LogicalKeyboardKey.keyO, meta: true): _openFolder,
        const SingleActivator(LogicalKeyboardKey.keyT, meta: true):
            _timer.toggle,
        const SingleActivator(LogicalKeyboardKey.keyP, meta: true): _quickOpen,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openFind,
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true): _runTests,
        const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () =>
            setState(() => _mode = _Mode.changes),
        const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () =>
            setState(() => _mode = _Mode.files),
        const SingleActivator(LogicalKeyboardKey.keyC, meta: true, shift: true):
            _copyPrompt,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true, shift: true):
            _showSummary,
        const SingleActivator(LogicalKeyboardKey.keyD, meta: true, shift: true):
            _toggleSideBySide,
        const SingleActivator(
          LogicalKeyboardKey.keyY,
          meta: true,
          shift: true,
        ): () =>
            showStatsDialog(context, _stats),
        for (final key in [
          LogicalKeyboardKey.equal,
          LogicalKeyboardKey.add,
          LogicalKeyboardKey.numpadAdd,
          LogicalKeyboardKey.semicolon,
        ]) ...{
          SingleActivator(key, meta: true): _textScale.increase,
          SingleActivator(key, meta: true, shift: true): _textScale.increase,
        },
        for (final key in [
          LogicalKeyboardKey.minus,
          LogicalKeyboardKey.numpadSubtract,
        ])
          SingleActivator(key, meta: true): _textScale.decrease,
        for (final key in [
          LogicalKeyboardKey.digit0,
          LogicalKeyboardKey.numpad0,
        ])
          SingleActivator(key, meta: true): _textScale.reset,
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): () {
          if (_mode == _Mode.changes && !_textFieldFocused()) {
            _review.markReviewedAndNext();
          }
        },
      },
      child: Focus(
        onKeyEvent: _onNavKey,
        child: Focus(
          autofocus: true,
          child: ListenableBuilder(
            listenable: Listenable.merge([
              _workspace,
              _review,
              _comments,
              _templates,
            ]),
            builder: (context, _) {
              if (_workspace.selectedPath != _lastSelectedPath) {
                _lastSelectedPath = _workspace.selectedPath;
                _showMarkdownSource = false;
              }
              if (_review.selectedPath != _lastReviewPath) {
                _lastReviewPath = _review.selectedPath;
                _mdDiffRendered = true;
              }
              final findContext = (
                _mode,
                _mode == _Mode.changes
                    ? _review.selectedPath
                    : _workspace.selectedPath,
              );
              if (findContext != _findContext) {
                _findContext = findContext;
                if (_find.visible || _find.query.isNotEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => _find.close(),
                  );
                }
              }
              final root = _workspace.rootPath;
              return Scaffold(
                backgroundColor: MaColors.background,
                body: Column(
                  children: [
                    Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const EnsoMark(22),
                          const SizedBox(width: 10),
                          Text(
                            'chanoma',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 13 * 0.3,
                              color: MaColors.text,
                            ),
                          ),
                          const SizedBox(width: 14),
                          if (root != null)
                            Flexible(
                              child: Text(
                                _shortPath(root),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: MaColors.textMuted,
                                ),
                              ),
                            ),
                          if (root != null &&
                              _review.isRepo &&
                              _review.branch != null) ...[
                            const SizedBox(width: 12),
                            Text(
                              '⎇ ${_review.branch}',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 12,
                                color: MaColors.accent,
                              ),
                            ),
                          ],
                          const Spacer(),
                          if (root != null) ...[
                            _testPill(),
                            if (_mode == _Mode.changes) ...[
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: MaColors.textSecondary,
                                  textStyle: const TextStyle(fontSize: 12),
                                  minimumSize: const Size(0, 28),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(
                                  Icons.summarize_outlined,
                                  size: 14,
                                ),
                                label: const Text('summary'),
                                onPressed: _showSummary,
                              ),
                              const SizedBox(width: 6),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  backgroundColor: _comments.unsent.isNotEmpty
                                      ? MaColors.accentSoft
                                      : null,
                                  foregroundColor: _comments.unsent.isNotEmpty
                                      ? MaColors.accentText
                                      : MaColors.textMuted,
                                  textStyle: const TextStyle(fontSize: 12),
                                  minimumSize: const Size(0, 28),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(Icons.content_copy, size: 14),
                                label: Text(
                                  'copy notes (${_comments.unsent.length})',
                                ),
                                onPressed: _copyPrompt,
                              ),
                              const SizedBox(width: 12),
                            ],
                            _modeTab(
                              'changes',
                              _mode == _Mode.changes,
                              () => setState(() => _mode = _Mode.changes),
                            ),
                            const SizedBox(width: 4),
                            _modeTab(
                              'files',
                              _mode == _Mode.files,
                              () => setState(() => _mode = _Mode.files),
                            ),
                            const SizedBox(width: 12),
                          ],
                          IconButton(
                            iconSize: 18,
                            icon: Icon(switch (themeController.mode) {
                              MaThemeMode.auto =>
                                Icons.brightness_auto_outlined,
                              MaThemeMode.day => Icons.light_mode_outlined,
                              MaThemeMode.night => Icons.dark_mode_outlined,
                            }),
                            tooltip:
                                'Theme: ${themeModeLabel(themeController.mode)} (click to switch)',
                            onPressed: themeController.cycleMode,
                          ),
                          const SizedBox(width: 4),
                          TextButton.icon(
                            icon: const Icon(
                              Icons.folder_open_outlined,
                              size: 16,
                            ),
                            label: const Text('open folder'),
                            onPressed: _openFolder,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: 3,
                      color: MaColors.track,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AnimatedFractionallySizedBox(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                          widthFactor: _mode == _Mode.changes
                              ? _review.progress
                              : 0,
                          child: Container(color: MaColors.accent),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 240,
                              child: root == null
                                  ? const SizedBox()
                                  : _mode == _Mode.changes
                                  ? ChangesListView(_review, _comments)
                                  : FileTreeView(_workspace),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: MaColors.surface,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    InkWash(
                                      seedKey: (_mode == _Mode.changes
                                              ? _review.selectedPath
                                              : _workspace.selectedPath) ??
                                          '',
                                    ),
                                    ListenableBuilder(
                                      listenable: _textScale,
                                      builder: (context, child) => MediaQuery(
                                        data: MediaQuery.of(context).copyWith(
                                          textScaler: TextScaler.linear(
                                            _textScale.scale,
                                          ),
                                        ),
                                        child: child!,
                                      ),
                                      child: Column(
                                        children: [
                                          ListenableBuilder(
                                            listenable: _find,
                                            builder: (context, _) =>
                                                _find.visible
                                                ? FindBar(_find)
                                                : const SizedBox.shrink(),
                                          ),
                                          Expanded(
                                            child: _mode == _Mode.changes
                                                ? _buildChangesContent()
                                                : _buildFileContent(),
                                          ),
                                          if (_testPanelOpen)
                                            TestPanel(
                                              runner: _tests,
                                              command:
                                                  _testCommandOverride ??
                                                  _detectedTestCommand,
                                              onRun: _runTests,
                                              onEditCommand: _editTestCommand,
                                              onClose: () => setState(
                                                () => _testPanelOpen = false,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    ListenableBuilder(
                                      listenable: _timer,
                                      builder: (context, _) {
                                        final show =
                                            _timer.isRunning &&
                                            _timer.phase != FocusPhase.focus &&
                                            !_restOverlayDismissed;
                                        if (!show) {
                                          return const SizedBox.shrink();
                                        }
                                        return RestOverlay(
                                          timer: _timer,
                                          onDismiss: () => setState(
                                            () => _restOverlayDismissed = true,
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    FocusStatusBar(
                      timer: _timer,
                      stats: _stats,
                      textScale: _textScale,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  bool _textFieldFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _onNavKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_mode != _Mode.changes || _textFieldFocused()) {
      return KeyEventResult.ignored;
    }
    final kb = HardwareKeyboard.instance;
    if (kb.isMetaPressed ||
        kb.isControlPressed ||
        kb.isAltPressed ||
        kb.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.keyJ || key == LogicalKeyboardKey.arrowDown) {
      _review.selectNext();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyK || key == LogicalKeyboardKey.arrowUp) {
      _review.selectPrevious();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildFileContent() {
    final c = _workspace;
    final selected = c.selectedPath;
    if (c.rootPath == null) {
      return EmptyState(
        title: 'open a folder to begin',
        message: '⌘O also opens a folder.',
        actionLabel: 'open folder',
        onAction: _openFolder,
      );
    }
    if (selected == null) {
      return const EmptyState(
        title: 'no file selected',
        message: 'Pick a file from the tree on the left.',
      );
    }
    if (c.isLoadingFile) {
      return Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: MaColors.accent,
          ),
        ),
      );
    }
    final error = c.fileError;
    if (error != null) {
      return EmptyState(title: error, message: c.relativePath(selected));
    }
    final content = c.fileContent ?? '';
    final isMd = isMarkdownPath(selected);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            children: [
              Text(
                c.relativePath(selected) ?? selected,
                style: TextStyle(fontSize: 12, color: MaColors.textSecondary),
              ),
              const Spacer(),
              if (isMd) ...[
                _pill(
                  'preview',
                  !_showMarkdownSource,
                  () => setState(() => _showMarkdownSource = false),
                ),
                const SizedBox(width: 4),
                _pill(
                  'source',
                  _showMarkdownSource,
                  () => setState(() => _showMarkdownSource = true),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: isMd && !_showMarkdownSource
              ? MarkdownView(data: content, filePath: selected)
              : CodeView(code: content, path: selected, find: _find),
        ),
      ],
    );
  }

  Widget _buildChangesContent() {
    final r = _review;
    if (_workspace.rootPath == null) {
      return EmptyState(
        title: 'open a folder to begin',
        message: '⌘O also opens a folder.',
        actionLabel: 'open folder',
        onAction: _openFolder,
      );
    }
    if (!r.isRepo) {
      return const EmptyState(
        title: 'not a git repository',
        message: '⌘2 switches to the file view.',
      );
    }
    final selected = r.selectedPath;
    if (selected == null) {
      return const EmptyState(title: 'nothing to review');
    }
    final reviewed = r.isReviewed(selected);
    final isMd = isMarkdownPath(selected);
    final renderedMd = isMd && _mdDiffRendered;
    final flags = r.risksOf(selected);
    final flaggedLines = <int>{
      for (final f in flags)
        if (f.newLine != null && riskSeverity(f.kind) != RiskSeverity.low)
          f.newLine!,
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        selected,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: MaColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '+${r.additionsOf(selected)}',
                      style: TextStyle(fontSize: 12, color: MaColors.added),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '\u2212${r.deletionsOf(selected)}',
                      style: TextStyle(fontSize: 12, color: MaColors.removed),
                    ),
                  ],
                ),
              ),
              if (isMd) ...[
                _pill(
                  'rendered',
                  _mdDiffRendered,
                  () => setState(() => _mdDiffRendered = true),
                ),
                const SizedBox(width: 4),
                _pill(
                  'diff',
                  !_mdDiffRendered,
                  () => setState(() => _mdDiffRendered = false),
                ),
                const SizedBox(width: 6),
              ],
              IconButton(
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                color: MaColors.textSecondary,
                tooltip: _sideBySide ? 'Unified' : 'Side by side',
                icon: Icon(
                  _sideBySide
                      ? Icons.view_agenda_outlined
                      : Icons.vertical_split_outlined,
                ),
                onPressed: _toggleSideBySide,
              ),
              ListenableBuilder(
                listenable: _aiNotes,
                builder: (context, _) => _aiNotes.hasAnyNotes
                    ? IconButton(
                        iconSize: 16,
                        visualDensity: VisualDensity.compact,
                        color: _showAiNotes
                            ? MaColors.accentText
                            : MaColors.textSecondary,
                        tooltip: _showAiNotes ? 'Hide Claude\'s notes' : 'Show Claude\'s notes',
                        icon: const Icon(Icons.smart_toy_outlined),
                        onPressed: _toggleAiNotes,
                      )
                    : const SizedBox.shrink(),
              ),
              if (!renderedMd) ...[
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: MaColors.textSecondary,
                    textStyle: const TextStyle(fontSize: 12),
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: const StadiumBorder(),
                  ),
                  icon: const Icon(Icons.add_comment_outlined, size: 14),
                  label: const Text('note on file'),
                  onPressed: () => setState(() => _fileCommentRequest++),
                ),
                const SizedBox(width: 6),
              ],
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: reviewed ? MaColors.accentSoft : null,
                  foregroundColor: reviewed
                      ? MaColors.accentText
                      : MaColors.textSecondary,
                  textStyle: const TextStyle(fontSize: 12),
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                ),
                onPressed: () => r.toggleReviewed(selected),
                child: reviewed
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check, size: 14),
                          SizedBox(width: 4),
                          Text('reviewed'),
                        ],
                      )
                    : const Text('mark reviewed  ⌘⏎'),
              ),
            ],
          ),
        ),
        if (flags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: RiskChips(flags),
            ),
          ),
        ListenableBuilder(
          listenable: _aiNotes,
          builder: (context, _) {
            final notes = _showAiNotes
                ? _aiNotes.notesFor(selected)
                : const <AiEditNote>[];
            return notes.isEmpty
                ? const SizedBox.shrink()
                : AiNotesPanel(notes: notes);
          },
        ),
        Expanded(
          child: renderedMd
              ? MarkdownDiffView(
                  loadOld: () => r.oldContentOf(selected),
                  loadNew: () => r.newContentOf(selected),
                  path: selected,
                  revision: identityHashCode(r.selectedDiff),
                )
              : DiffView(
                  diff: r.selectedDiff ?? ParsedDiff.empty,
                  path: selected,
                  comments: _comments,
                  fileCommentRequest: _fileCommentRequest,
                  sideBySide: _sideBySide,
                  loadNewFileLines: () => _loadNewFileLines(selected),
                  collapsedByDefault: isGeneratedPath(selected),
                  flaggedNewLines: flaggedLines,
                  stateOf: _commentState,
                  onResolved: (id, v) => _comments.setResolved(id, v),
                  templates: _templates.items,
                  onEditTemplates: _editTemplates,
                  find: _find,
                ),
        ),
      ],
    );
  }

  static String _shortPath(String path) {
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      if (path == home) return '~';
      if (path.startsWith('$home/')) return '~${path.substring(home.length)}';
    }
    return path;
  }

  Widget _modeTab(String label, bool selected, VoidCallback onTap) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor:
            selected ? MaColors.text : MaColors.textSecondary,
        textStyle: const TextStyle(fontSize: 12),
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: const RoundedRectangleBorder(),
      ),
      onPressed: onTap,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(label),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: -6,
            height: 6,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: selected ? 1.0 : 0.0),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => CustomPaint(
                painter: BrushUnderlinePainter(
                  color: MaColors.accent,
                  progress: v,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, bool selected, VoidCallback onTap) {
    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: selected ? MaColors.selection : null,
        foregroundColor: selected
            ? MaColors.selectionText
            : MaColors.textSecondary,
        textStyle: const TextStyle(fontSize: 12),
        minimumSize: const Size(0, 28),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      onPressed: onTap,
      child: Text(label),
    );
  }
}
