import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../ai/ai_notes_controller.dart';
import '../ai/claude_log_reader.dart';
import '../git/diff_parser.dart';
import '../highlight/language_detector.dart';
import '../review/comment_progress.dart';
import '../review/comment_store.dart';
import '../review/generated_files.dart';
import '../review/review_comment.dart';
import '../review/review_controller.dart';
import '../review/risk_detector.dart';
import '../search/find_controller.dart';
import '../theme/ma_colors.dart';
import '../widgets/ai_notes_panel.dart';
import '../widgets/code_view.dart';
import '../widgets/diff_view.dart';
import '../widgets/empty_state.dart';
import '../widgets/markdown_diff_view.dart';
import '../widgets/markdown_view.dart';
import '../widgets/risk_chips.dart';
import 'app_services.dart';
import 'layout.dart';
import 'workspace_controller.dart';

/// Everything an editor needs from the window.
class EditorEnv {
  const EditorEnv({
    required this.services,
    required this.workspace,
    required this.review,
    required this.comments,
    required this.aiNotes,
    required this.diskTick,
    required this.loading,
    required this.editTemplates,
    required this.openFolder,
  });

  final AppServices services;
  final WorkspaceController workspace;
  final ReviewController review;
  final CommentStore comments;
  final AiNotesController aiNotes;

  /// Bumped when files changed on disk (file editors reload).
  final ValueListenable<int> diskTick;

  /// The folder is still being opened.
  final bool loading;
  final VoidCallback editTemplates;
  final VoidCallback openFolder;

  CommentState commentState(ReviewComment c) =>
      commentStateOf(c, review.diffHashOf(c.path));
}

bool _isMarkdown(String path) => isMarkdownPath(path);

/// The content of one editor: a diff or a plain file.
class EditorContent extends StatefulWidget {
  const EditorContent({
    super.key,
    required this.env,
    required this.tab,
    required this.find,
    required this.jumpToLine,
    required this.onAct,
  });

  final EditorEnv env;
  final EditorTab tab;
  final FindController find;
  final ValueListenable<int?> jumpToLine;

  /// The user acted on this editor (e.g. started a note): keep it open.
  final VoidCallback onAct;

  @override
  State<EditorContent> createState() => _EditorContentState();
}

class _EditorContentState extends State<EditorContent> {
  bool _showMarkdownSource = false;
  bool _mdDiffRendered = true;
  int _fileCommentRequest = 0;
  String? _content;
  String? _error;
  bool _loadingFile = false;
  int _loadId = 0;
  int _commentBaseline = -1;

  EditorEnv get env => widget.env;
  EditorTab get tab => widget.tab;

  @override
  void initState() {
    super.initState();
    if (tab.kind == EditorKind.file) {
      env.diskTick.addListener(_reload);
      _load(initial: true);
    } else {
      env.comments.addListener(_onComments);
      _commentBaseline = env.comments.forPath(tab.path).length;
    }
  }

  @override
  void dispose() {
    env.diskTick.removeListener(_reload);
    env.comments.removeListener(_onComments);
    super.dispose();
  }

  void _onComments() {
    if (env.comments.forPath(tab.path).length > _commentBaseline) {
      widget.onAct();
    }
    _commentBaseline = env.comments.forPath(tab.path).length;
  }

  void _reload() => _load(initial: false);

  Future<void> _load({required bool initial}) async {
    final id = ++_loadId;
    if (initial) setState(() => _loadingFile = true);
    var (content, error) = await readTextFile(tab.path);
    if (!File(tab.path).existsSync()) {
      content = null;
      error = 'File was deleted';
    }
    if (!mounted || id != _loadId) return;
    if (!initial && content == _content && error == _error) return;
    setState(() {
      _content = content;
      _error = error;
      _loadingFile = false;
    });
  }

  @override
  Widget build(BuildContext context) =>
      tab.kind == EditorKind.file ? _buildFile() : _buildDiff();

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

  // ---- File ----

  Widget _buildFile() {
    final path = tab.path;
    if (_loadingFile) {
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
    final root = env.workspace.rootPath;
    final shown = root != null && p.isWithin(root, path)
        ? p.relative(path, from: root)
        : path;
    final error = _error;
    if (error != null) return EmptyState(title: error, message: shown);
    final content = _content ?? '';
    final isMd = _isMarkdown(path);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  shown,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: MaColors.textSecondary),
                ),
              ),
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
              ? MarkdownView(data: content, filePath: path)
              : CodeView(
                  code: content,
                  path: path,
                  find: widget.find,
                  jumpToLine: widget.jumpToLine,
                ),
        ),
      ],
    );
  }

  // ---- Diff ----

  Future<List<String>?> _loadNewFileLines(String path) async {
    final root = env.review.repoRoot;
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

  Widget _buildDiff() {
    final r = env.review;
    final path = tab.path;
    return ListenableBuilder(
      listenable: Listenable.merge([
        r,
        env.comments,
        env.aiNotes,
        env.services.templates,
        env.services.sideBySide,
        env.services.showAiNotes,
      ]),
      builder: (context, _) {
        if (env.loading) return const SizedBox.shrink();
        if (!r.isRepo) {
          return const EmptyState(
            title: 'not a git repository',
            message: '⌘⇧E switches to the files view.',
          );
        }
        final diff = r.diffOf(path);
        if (diff == null) {
          if (r.isRefreshing) return const SizedBox.shrink();
          return EmptyState(title: 'no changes in this file', message: path);
        }
        return _diffBody(r, path, diff);
      },
    );
  }

  Widget _diffBody(ReviewController r, String path, ParsedDiff diff) {
    final reviewed = r.isReviewed(path);
    final isMd = _isMarkdown(path);
    final renderedMd = isMd && _mdDiffRendered;
    final services = env.services;
    final flags = r.risksOf(path);
    final flaggedLines = <int>{
      for (final f in flags)
        if (f.newLine != null && riskSeverity(f.kind) != RiskSeverity.low)
          f.newLine!,
    };
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 640;
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  Flexible(
                    flex: 2,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            path,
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
                          '+${r.additionsOf(path)}',
                          style: TextStyle(fontSize: 12, color: MaColors.added),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '−${r.deletionsOf(path)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: MaColors.removed,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    flex: 3,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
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
                              tooltip: services.sideBySide.value
                                  ? 'Unified (⌘⇧D)'
                                  : 'Side by side (⌘⇧D)',
                              icon: Icon(
                                services.sideBySide.value
                                    ? Icons.view_agenda_outlined
                                    : Icons.vertical_split_outlined,
                              ),
                              onPressed: services.toggleSideBySide,
                            ),
                            if (env.aiNotes.hasAnyNotes)
                              IconButton(
                                iconSize: 16,
                                visualDensity: VisualDensity.compact,
                                color: services.showAiNotes.value
                                    ? MaColors.accentText
                                    : MaColors.textSecondary,
                                tooltip: services.showAiNotes.value
                                    ? 'Hide Claude\'s notes'
                                    : 'Show Claude\'s notes',
                                icon: const Icon(Icons.smart_toy_outlined),
                                onPressed: services.toggleAiNotes,
                              ),
                            if (!renderedMd && narrow)
                              IconButton(
                                iconSize: 16,
                                visualDensity: VisualDensity.compact,
                                color: MaColors.textSecondary,
                                tooltip: 'Note on file',
                                icon: const Icon(Icons.add_comment_outlined),
                                onPressed: _noteOnFile,
                              ),
                            if (!renderedMd && !narrow) ...[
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
                                  Icons.add_comment_outlined,
                                  size: 14,
                                ),
                                label: const Text('note on file'),
                                onPressed: _noteOnFile,
                              ),
                              const SizedBox(width: 6),
                            ],
                            TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: reviewed
                                    ? MaColors.accentSoft
                                    : null,
                                foregroundColor: reviewed
                                    ? MaColors.accentText
                                    : MaColors.textSecondary,
                                textStyle: const TextStyle(fontSize: 12),
                                minimumSize: const Size(0, 28),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () => r.toggleReviewed(path),
                              child: reviewed
                                  ? const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.check, size: 14),
                                        SizedBox(width: 4),
                                        Text('reviewed'),
                                      ],
                                    )
                                  : Text(
                                      narrow ? 'review' : 'mark reviewed  ⌘⏎',
                                    ),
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
        ),
        if (flags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: RiskChips(flags),
            ),
          ),
        Builder(
          builder: (context) {
            final notes = services.showAiNotes.value
                ? env.aiNotes.notesFor(path)
                : const <AiEditNote>[];
            return notes.isEmpty
                ? const SizedBox.shrink()
                : AiNotesPanel(notes: notes);
          },
        ),
        Expanded(
          child: renderedMd
              ? MarkdownDiffView(
                  loadOld: () => r.oldContentOf(path),
                  loadNew: () => r.newContentOf(path),
                  path: path,
                  revision: identityHashCode(diff),
                )
              : DiffView(
                  diff: diff,
                  path: path,
                  comments: env.comments,
                  fileCommentRequest: _fileCommentRequest,
                  sideBySide: services.sideBySide.value,
                  loadNewFileLines: () => _loadNewFileLines(path),
                  collapsedByDefault: isGeneratedPath(path),
                  flaggedNewLines: flaggedLines,
                  stateOf: env.commentState,
                  onResolved: (id, v) => env.comments.setResolved(id, v),
                  templates: services.templates.items,
                  onEditTemplates: env.editTemplates,
                  find: widget.find,
                ),
        ),
      ],
    );
  }

  void _noteOnFile() {
    widget.onAct();
    setState(() => _fileCommentRequest++);
  }
}
