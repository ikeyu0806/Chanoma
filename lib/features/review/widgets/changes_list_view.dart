import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../shared/git/changed_file.dart';
import '../../../shared/theme/ma_colors.dart';
import '../../../shared/widgets/double_tap.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/zen/brush_marks.dart';
import '../../../shared/widgets/zen/enso.dart';
import '../comment_progress.dart';
import '../comment_store.dart';
import '../generated_files.dart';
import '../review_comment.dart';
import '../review_controller.dart';
import '../risk_detector.dart';
import 'range_selector.dart';

class ChangesListView extends StatefulWidget {
  const ChangesListView(
    this.controller,
    this.comments, {
    super.key,
    this.activePath,
    this.onOpen,
  });

  final ReviewController controller;
  final CommentStore comments;

  /// Repo-relative path of the active diff editor (highlighted).
  final String? activePath;

  /// A file was clicked; [pin] is true on a double click.
  final void Function(String path, {bool pin})? onOpen;

  @override
  State<ChangesListView> createState() => _ChangesListViewState();
}

class _ChangesListViewState extends State<ChangesListView> {
  final DoubleTapTracker _taps = DoubleTapTracker();
  ReviewController get controller => widget.controller;
  CommentStore get comments => widget.comments;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, comments]),
      builder: (context, _) {
        if (!controller.isRepo) {
          return const EmptyState(
            title: 'not a git repository',
            message: 'Changes need a folder managed by git.',
          );
        }
        final changes = controller.changes;
        if (changes.isEmpty && !controller.isRefreshing) {
          return Column(
            children: [
              RangeSelector(controller),
              const Expanded(
                child: EmptyState(
                  title: 'nothing changed',
                  message: 'Changes made by AI will show up here.',
                ),
              ),
            ],
          );
        }
        final normal = [
          for (final c in changes)
            if (!isGeneratedPath(c.path)) c,
        ];
        final generated = [
          for (final c in changes)
            if (isGeneratedPath(c.path)) c,
        ];
        final itemCount =
            normal.length + (generated.isEmpty ? 0 : generated.length + 1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RangeSelector(controller),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EnsoProgress(
                    reviewed: controller.reviewedCount,
                    total: controller.totalCount,
                  ),
                  const SizedBox(height: 4),
                  if (comments.count > 0) _progressLine(),
                  if (controller.riskFileCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 12,
                            color: MaColors.warning,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${controller.riskFileCount} to check',
                            style: TextStyle(
                              fontSize: 11,
                              color: MaColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '// ${controller.range.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: MaColors.textMuted),
                    ),
                  ),
                  Text(
                    'j/k',
                    style: TextStyle(fontSize: 11, color: MaColors.textMuted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 6),
                itemCount: itemCount,
                itemBuilder: (context, i) {
                  if (i < normal.length) return _row(normal[i]);
                  if (i == normal.length) {
                    return _generatedHeader(generated.length);
                  }
                  return _row(generated[i - normal.length - 1], muted: true);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  CommentState _stateOf(ReviewComment c) =>
      commentStateOf(c, controller.diffHashOf(c.path));

  Widget _progressLine() {
    final line = commentCountsLine(comments.all.map(_stateOf));
    if (line.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        line,
        style: TextStyle(fontSize: 11, color: MaColors.textMuted),
      ),
    );
  }

  Widget _generatedHeader(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 2),
      child: Row(
        children: [
          Text(
            'generated ($count)',
            style: TextStyle(fontSize: 11, color: MaColors.textMuted),
          ),
          const Spacer(),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: MaColors.accentText,
              textStyle: const TextStyle(fontSize: 11),
              minimumSize: const Size(0, 22),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: controller.markAllGeneratedReviewed,
            child: const Text('mark all reviewed'),
          ),
        ],
      ),
    );
  }

  Widget _row(ChangedFile file, {bool muted = false}) {
    final selected = file.path == widget.activePath;
    final reviewed = controller.isReviewed(file.path);
    final radius = BorderRadius.circular(14);
    final dir = p.posix.dirname(file.path);
    final adds = controller.additionsOf(file.path);
    final dels = controller.deletionsOf(file.path);
    final risks = controller.risksOf(file.path);
    final severity = maxSeverity(risks);
    final riskLabels = {for (final f in risks) riskLabel(f.kind)}.join(' · ');
    final fileComments = [
      for (final c in comments.forPath(file.path))
        if (_stateOf(c) != CommentState.resolved) c,
    ];
    final hasAddressed = fileComments.any(
      (c) => _stateOf(c) == CommentState.addressed,
    );
    final commentColor = hasAddressed
        ? MaColors.accentText
        : MaColors.selectionText;
    final nameColor = reviewed || muted
        ? MaColors.textMuted
        : (selected ? MaColors.selectionText : MaColors.text);
    return SizedBox(
      height: 30,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          hoverColor: MaColors.selection.withValues(alpha: 0.6),
          onTap: () =>
              widget.onOpen?.call(file.path, pin: _taps.tap(file.path)),
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? MaColors.selection : null,
              borderRadius: radius,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => controller.toggleReviewed(file.path),
                  child: SizedBox(
                    width: 22,
                    child: Center(
                      child: ReviewMark(reviewed: reviewed, selected: selected),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: p.posix.basename(file.path),
                          style: TextStyle(fontSize: 13, color: nameColor),
                        ),
                        if (dir != '.' && dir.isNotEmpty)
                          TextSpan(
                            text: '  $dir',
                            style: TextStyle(
                              fontSize: 11,
                              color: MaColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (severity == RiskSeverity.high ||
                    severity == RiskSeverity.medium) ...[
                  Tooltip(
                    message: riskLabels,
                    child: Icon(
                      severity == RiskSeverity.high
                          ? Icons.warning_amber_rounded
                          : Icons.info_outline,
                      size: 13,
                      color: severity == RiskSeverity.high
                          ? MaColors.warning
                          : MaColors.warning.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                if (fileComments.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chat_bubble_outline,
                    size: 12,
                    color: commentColor,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    '${fileComments.length}',
                    style: TextStyle(fontSize: 11, color: commentColor),
                  ),
                  const SizedBox(width: 6),
                ],
                if (file.kind != ChangeKind.modified) ...[
                  const SizedBox(width: 4),
                  Text(
                    changeKindLabel(file.kind),
                    style: TextStyle(fontSize: 11, color: MaColors.textMuted),
                  ),
                ],
                if (adds > 0) ...[
                  const SizedBox(width: 4),
                  Text(
                    '+$adds',
                    style: TextStyle(fontSize: 11, color: MaColors.added),
                  ),
                ],
                if (dels > 0) ...[
                  const SizedBox(width: 4),
                  Text(
                    '−$dels',
                    style: TextStyle(fontSize: 11, color: MaColors.removed),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
