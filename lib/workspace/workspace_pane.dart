import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../ai/ai_notes_controller.dart';
import '../ai/claude_log_reader.dart';
import '../git/diff_parser.dart';
import '../highlight/language_detector.dart';
import '../git/review_range.dart';
import '../review/comment_progress.dart';
import '../review/comment_store.dart';
import '../review/generated_files.dart';
import '../review/review_comment.dart';
import '../review/review_controller.dart';
import '../review/review_prompt.dart';
import '../review/review_summary.dart';
import '../review/risk_detector.dart';
import '../review/workspace_watcher.dart';
import '../search/find_controller.dart';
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
import '../widgets/markdown_diff_view.dart';
import '../widgets/markdown_view.dart';
import '../widgets/quick_open_dialog.dart';
import '../widgets/review_summary_dialog.dart';
import '../widgets/risk_chips.dart';
import '../widgets/template_editor_dialog.dart';
import '../widgets/test_command_dialog.dart';
import '../widgets/test_panel.dart';
import '../widgets/zen/brush_marks.dart';
import '../widgets/zen/enso.dart';
import '../widgets/zen/ink_wash.dart';
import 'app_services.dart';
import 'focus_utils.dart';
import 'repo_session.dart';
import 'workspace_controller.dart';

enum _Mode { changes, files }

/// One folder view: header, sidebar and content. The window can hold many
/// of them (see [AppShell]); each keeps only view state, while notes and
/// reviewed marks live in the shared [RepoSession].
class WorkspacePane extends StatefulWidget {
  const WorkspacePane({
    super.key,
    required this.leafId,
    this.initialFolder,
    this.focused = true,
    this.showFocus = false,
    this.onActivated,
    this.onFolderChanged,
  });

  final String leafId;
  final String? initialFolder;

  /// Whether this is the focused pane of the window.
  final bool focused;

  /// Whether to mark the focused pane (only useful with several panes).
  final bool showFocus;

  /// The user clicked into this pane.
  final VoidCallback? onActivated;

  /// A different folder was opened in this pane.
  final ValueChanged<String>? onFolderChanged;

  @override
  State<WorkspacePane> createState() => WorkspacePaneState();
}

class WorkspacePaneState extends State<WorkspacePane> {
  late final AppServices _services = AppServicesScope.read(context);
  final WorkspaceController _workspace = WorkspaceController();
  final ReviewController _review = ReviewController();
  final WorkspaceWatcher _watcher = WorkspaceWatcher();
  final CommentStore _noComments = CommentStore();
  RepoSession? _session;
  final AiNotesController _aiNotes = AiNotesController();
  final FindController _find = FindController();
  final TestRunner _tests = TestRunner();
  final FocusNode _paneFocus = FocusNode(debugLabel: 'pane');
  final GlobalKey _contentKey = GlobalKey();
  int _fileCommentRequest = 0;
  _Mode _mode = _Mode.files;
  bool _showSidebar = true;
  bool _showMarkdownSource = false;
  bool _mdDiffRendered = true;
  String? _lastSelectedPath;
  String? _lastReviewPath;
  bool _testPanelOpen = false;
  String? _testCommandOverride;
  String? _detectedTestCommand;
  (_Mode, String?)? _findContext;
  ReviewRange _lastRange = const ReviewRange.uncommitted();

  CommentStore get _comments => _session?.comments ?? _noComments;

  /// The folder shown, or null when empty.
  String? get folder => _workspace.rootPath;

  /// Whether this pane currently has keyboard focus inside it.
  FocusNode get paneFocusNode => _paneFocus;

  @override
  void initState() {
    super.initState();
    _review.onReviewed = _services.stats.recordReviewed;
    _review.addListener(_onReviewChange);
    final initial = widget.initialFolder;
    if (initial != null) {
      Directory(initial).exists().then((ok) {
        if (ok && mounted) unawaited(_loadFolder(initial));
      });
    }
  }

  void _onReviewChange() {
    // Remember the range the user picks in this pane, so it is saved with
    // the repo. Only react to this pane's own changes, never to another
    // pane's.
    final session = _session;
    if (session != null && _review.range != _lastRange) {
      _lastRange = _review.range;
      session.setRange(_review.range);
    }
  }

  @override
  void dispose() {
    _review.removeListener(_onReviewChange);
    _find.dispose();
    _tests.dispose();
    _watcher.stop();
    _review.dispose();
    _aiNotes.dispose();
    _workspace.dispose();
    _paneFocus.dispose();
    _noComments.dispose();
    final session = _session;
    if (session != null) _services.sessions.release(session);
    super.dispose();
  }

  /// Gives this pane keyboard focus (unless something inside has it).
  void focusPane() {
    if (!_paneFocus.hasFocus) _paneFocus.requestFocus();
  }

  void _activate() {
    widget.onActivated?.call();
    focusPane();
  }

  Future<void> openFolder() async {
    final path = await getDirectoryPath(confirmButtonText: 'Open');
    if (path != null) await _loadFolder(path);
  }

  Future<void> _loadFolder(String path) async {
    _tests.stop();
    _find.close();
    _testCommandOverride = null;
    _detectedTestCommand = null;
    await _workspace.openFolder(path);
    final session = await _services.sessions.acquire(path);
    if (!mounted) {
      _services.sessions.release(session);
      return;
    }
    final previous = _session;
    _session = session;
    _testCommandOverride = session.testCommand;
    _lastRange = session.range;
    await _review.open(path, marks: session.marks, range: session.range);
    if (previous != null) _services.sessions.release(previous);
    if (!mounted) return;
    unawaited(
      detectTestCommand(path).then((c) {
        if (mounted && _workspace.rootPath == path) {
          setState(() => _detectedTestCommand = c);
        }
      }),
    );
    unawaited(_services.stateStore.saveLastFolder(path));
    widget.onFolderChanged?.call(path);
    setState(() => _mode = _review.isRepo ? _Mode.changes : _Mode.files);
    _watcher.start(path, _onDiskChange);
    unawaited(
      _aiNotes.load((_review.isRepo ? _review.repoRoot : null) ?? path),
    );
  }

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
      setState(() => _mode = _Mode.changes);
      _review.select(repoPath);
    } else {
      setState(() => _mode = _Mode.files);
      await _workspace.revealFile(p.join(root, chosen));
    }
  }

  void openFind() {
    if (_workspace.rootPath == null) return;
    _find.open();
  }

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

  void _toggleAiNotes() => _services.toggleAiNotes();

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

  Future<void> copyPrompt() async {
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
    _services.stats.recordCommentsSent(n);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        _snackBar(
          'Copied $n ${n == 1 ? 'note' : 'notes'}. Paste ${n == 1 ? 'it' : 'them'} into Claude Code.',
        ),
      );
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

  void showSummary() {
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
        focusSessions: _services.stats.today.focusSessions,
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

  // ---- Commands the shell runs on the focused pane ----

  bool get _hasFolder => _workspace.rootPath != null;

  void showChanges() => setState(() => _mode = _Mode.changes);

  void showFiles() => setState(() => _mode = _Mode.files);

  void toggleMode() => setState(
    () => _mode = _mode == _Mode.changes ? _Mode.files : _Mode.changes,
  );

  void toggleSidebar() => setState(() => _showSidebar = !_showSidebar);

  void toggleSideBySide() => _services.toggleSideBySide();

  bool markReviewedAndNext() {
    if (_mode != _Mode.changes || textFieldFocused()) return false;
    _review.markReviewedAndNext();
    return true;
  }

  bool nextFile() {
    if (_mode != _Mode.changes || _review.changes.isEmpty) return false;
    _review.selectNext();
    return true;
  }

  bool previousFile() {
    if (_mode != _Mode.changes || _review.changes.isEmpty) return false;
    _review.selectPrevious();
    return true;
  }

  bool findNext() {
    if (!_hasFolder) return false;
    if (!_find.visible && _find.query.isEmpty) {
      _find.open();
    } else {
      _find.next();
    }
    return true;
  }

  bool findPrevious() {
    if (!_hasFolder) return false;
    if (!_find.visible && _find.query.isEmpty) {
      _find.open();
    } else {
      _find.previous();
    }
    return true;
  }

  // ---- Scrolling the content ----

  /// The tallest vertical scrollable inside the content card (the diff, file
  /// or rendered markdown), not the small ones such as the test output.
  ScrollPosition? _contentScroll() {
    final root = _contentKey.currentContext;
    if (root == null) return null;
    ScrollPosition? best;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        final pos = s.position;
        if (s.position.axis == Axis.vertical &&
            pos.hasViewportDimension &&
            (best == null || pos.viewportDimension > best!.viewportDimension)) {
          best = pos;
        }
      }
      e.visitChildren(visit);
    }

    (root as Element).visitChildren(visit);
    return best;
  }

  bool scrollToTop() {
    final pos = _contentScroll();
    if (pos == null) return false;
    pos.jumpTo(pos.minScrollExtent);
    return true;
  }

  bool scrollToBottom() {
    final pos = _contentScroll();
    if (pos == null) return false;
    pos.jumpTo(pos.maxScrollExtent);
    // Lazily built lists learn their real length while scrolling; go again.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final again = _contentScroll();
      if (again != null && again.pixels < again.maxScrollExtent) {
        again.jumpTo(again.maxScrollExtent);
      }
    });
    return true;
  }

  bool scrollHalfPage({required bool down}) {
    final pos = _contentScroll();
    if (pos == null) return false;
    final delta = pos.viewportDimension / 2 * (down ? 1 : -1);
    pos.animateTo(
      (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
    );
    return true;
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
    final focusedLook = widget.showFocus && widget.focused;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _activate(),
      child: Focus(
        focusNode: _paneFocus,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: MaColors.background,
            border: Border.all(
              color: focusedLook
                  ? MaColors.accent.withValues(alpha: 0.6)
                  : Colors.transparent,
            ),
          ),
          child: ListenableBuilder(
            listenable: Listenable.merge([
              _workspace,
              _review,
              _comments,
              _services.templates,
              _services.sideBySide,
              _services.showAiNotes,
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
              return Column(
                children: [
                  _buildHeader(themeController, root),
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
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final sidebarWidth = (box.maxWidth * 0.3).clamp(
                            140.0,
                            240.0,
                          );
                          return Row(
                            children: [
                              if (_showSidebar) ...[
                                SizedBox(
                                  width: sidebarWidth,
                                  child: root == null
                                      ? const SizedBox()
                                      : _mode == _Mode.changes
                                      ? ChangesListView(_review, _comments)
                                      : FileTreeView(_workspace),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(child: _buildContentCard()),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildContentCard() {
    return Container(
      decoration: BoxDecoration(
        color: MaColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          InkWash(
            seedKey:
                (_mode == _Mode.changes
                    ? _review.selectedPath
                    : _workspace.selectedPath) ??
                '',
          ),
          ListenableBuilder(
            listenable: _services.textScale,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(_services.textScale.scale),
              ),
              child: child!,
            ),
            child: Column(
              key: _contentKey,
              children: [
                ListenableBuilder(
                  listenable: _find,
                  builder: (context, _) =>
                      _find.visible ? FindBar(_find) : const SizedBox.shrink(),
                ),
                Expanded(
                  child: _mode == _Mode.changes
                      ? _buildChangesContent()
                      : _buildFileContent(),
                ),
                if (_testPanelOpen)
                  TestPanel(
                    runner: _tests,
                    command: _testCommandOverride ?? _detectedTestCommand,
                    onRun: runTests,
                    onEditCommand: _editTestCommand,
                    onClose: () => setState(() => _testPanelOpen = false),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(ThemeController themeController, String? root) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final labels = w >= 980;
        final showBranch = w >= 560;
        final showActions = w >= 640;
        final showTheme = w >= 440;
        return Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              const EnsoMark(20),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Text(
                  root == null ? 'chanoma' : _shortPath(root),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: root == null
                      ? TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 13 * 0.3,
                          color: MaColors.text,
                        )
                      : TextStyle(fontSize: 12, color: MaColors.textMuted),
                ),
              ),
              if (showBranch &&
                  root != null &&
                  _review.isRepo &&
                  _review.branch != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    '⎇ ${_review.branch}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: MaColors.accent),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Flexible(
                flex: 5,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (root != null) ...[
                          _testPill(),
                          if (_mode == _Mode.changes && showActions) ...[
                            _headerButton(
                              icon: Icons.summarize_outlined,
                              label: 'summary',
                              showLabel: labels,
                              tooltip: 'Review summary (⌘⇧S)',
                              onPressed: showSummary,
                            ),
                            const SizedBox(width: 6),
                            _headerButton(
                              icon: Icons.content_copy,
                              label: 'copy notes (${_comments.unsent.length})',
                              showLabel: labels,
                              tooltip:
                                  'Copy ${_comments.unsent.length} notes (⌘⇧C)',
                              highlight: _comments.unsent.isNotEmpty,
                              onPressed: copyPrompt,
                            ),
                            const SizedBox(width: 12),
                          ],
                          _modeTab(
                            'changes',
                            _mode == _Mode.changes,
                            showChanges,
                          ),
                          const SizedBox(width: 4),
                          _modeTab('files', _mode == _Mode.files, showFiles),
                          const SizedBox(width: 12),
                        ],
                        if (showTheme)
                          IconButton(
                            iconSize: 18,
                            icon: Icon(switch (themeController.mode) {
                              MaThemeMode.auto =>
                                Icons.brightness_auto_outlined,
                              MaThemeMode.day => Icons.light_mode_outlined,
                              MaThemeMode.night => Icons.dark_mode_outlined,
                            }),
                            tooltip:
                                'Theme: ${themeModeLabel(themeController.mode)} (⌘⇧L)',
                            onPressed: themeController.cycleMode,
                          ),
                        const SizedBox(width: 4),
                        _headerButton(
                          icon: Icons.folder_open_outlined,
                          label: 'open folder',
                          showLabel: labels,
                          tooltip: 'Open folder (⌘O)',
                          onPressed: openFolder,
                          plain: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _headerButton({
    required IconData icon,
    required String label,
    required bool showLabel,
    required String tooltip,
    required VoidCallback onPressed,
    bool highlight = false,
    bool plain = false,
  }) {
    if (!showLabel) {
      return IconButton(
        iconSize: 16,
        tooltip: tooltip,
        color: highlight ? MaColors.accentText : MaColors.textSecondary,
        icon: Icon(icon),
        onPressed: onPressed,
      );
    }
    return TextButton.icon(
      style: plain
          ? null
          : TextButton.styleFrom(
              backgroundColor: highlight ? MaColors.accentSoft : null,
              foregroundColor: highlight
                  ? MaColors.accentText
                  : (label.startsWith('copy')
                        ? MaColors.textMuted
                        : MaColors.textSecondary),
              textStyle: const TextStyle(fontSize: 12),
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: const StadiumBorder(),
            ),
      icon: Icon(icon, size: plain ? 16 : 14),
      label: Text(label),
      onPressed: onPressed,
    );
  }

  Widget _buildFileContent() {
    final c = _workspace;
    final selected = c.selectedPath;
    if (c.rootPath == null) {
      return EmptyState(
        title: 'open a folder to begin',
        message: '⌘O also opens a folder.',
        actionLabel: 'open folder',
        onAction: openFolder,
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
        onAction: openFolder,
      );
    }
    if (!r.isRepo) {
      return const EmptyState(
        title: 'not a git repository',
        message: '⌘⇧2 switches to the file view.',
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
        LayoutBuilder(
          builder: (context, constraints) {
            // Split panes can be narrow: drop labels before the row overflows.
            final narrow = constraints.maxWidth < 640;
            return Padding(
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
                          style: TextStyle(
                            fontSize: 12,
                            color: MaColors.removed,
                          ),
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
                    tooltip: _services.sideBySide.value
                        ? 'Unified (⌘⌥S)'
                        : 'Side by side (⌘⌥S)',
                    icon: Icon(
                      _services.sideBySide.value
                          ? Icons.view_agenda_outlined
                          : Icons.vertical_split_outlined,
                    ),
                    onPressed: toggleSideBySide,
                  ),
                  ListenableBuilder(
                    listenable: _aiNotes,
                    builder: (context, _) => _aiNotes.hasAnyNotes
                        ? IconButton(
                            iconSize: 16,
                            visualDensity: VisualDensity.compact,
                            color: _services.showAiNotes.value
                                ? MaColors.accentText
                                : MaColors.textSecondary,
                            tooltip: _services.showAiNotes.value
                                ? 'Hide Claude\'s notes'
                                : 'Show Claude\'s notes',
                            icon: const Icon(Icons.smart_toy_outlined),
                            onPressed: _toggleAiNotes,
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (!renderedMd && narrow)
                    IconButton(
                      iconSize: 16,
                      visualDensity: VisualDensity.compact,
                      color: MaColors.textSecondary,
                      tooltip: 'Note on file',
                      icon: const Icon(Icons.add_comment_outlined),
                      onPressed: () => setState(() => _fileCommentRequest++),
                    ),
                  if (!renderedMd && !narrow) ...[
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
                        : Text(narrow ? 'review' : 'mark reviewed  ⌘⏎'),
                  ),
                ],
              ),
            );
          },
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
            final notes = _services.showAiNotes.value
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
                  sideBySide: _services.sideBySide.value,
                  loadNewFileLines: () => _loadNewFileLines(selected),
                  collapsedByDefault: isGeneratedPath(selected),
                  flaggedNewLines: flaggedLines,
                  stateOf: _commentState,
                  onResolved: (id, v) => _comments.setResolved(id, v),
                  templates: _services.templates.items,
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
        foregroundColor: selected ? MaColors.text : MaColors.textSecondary,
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
