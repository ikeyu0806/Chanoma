import 'package:material_ui/material_ui.dart';

import '../../../shared/git/review_range.dart';
import '../../../shared/theme/ma_colors.dart';
import '../../../shared/theme/ma_theme.dart';
import '../review_controller.dart';

class RangeSelector extends StatefulWidget {
  const RangeSelector(this.controller, {super.key});

  final ReviewController controller;

  @override
  State<RangeSelector> createState() => _RangeSelectorState();
}

class _RangeSelectorState extends State<RangeSelector> {
  bool _showCommits = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final range = c.range;
        final active = range.kind != ReviewRangeKind.uncommitted;
        final commits = c.commits;
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PopupMenuButton<ReviewRange>(
                tooltip: 'Range to review',
                initialValue: range,
                onSelected: c.setRange,
                itemBuilder: (_) => [
                  for (final r in [
                    const ReviewRange.uncommitted(),
                    const ReviewRange.lastCommits(1),
                    const ReviewRange.lastCommits(3),
                    const ReviewRange.lastCommits(5),
                    const ReviewRange.lastCommits(10),
                    for (final b in c.branchCandidates)
                      ReviewRange.sinceBranch(b),
                  ])
                    PopupMenuItem<ReviewRange>(
                      value: r,
                      height: 34,
                      child: Text(r.label, style: const TextStyle(fontSize: 12)),
                    ),
                ],
                child: Container(
                  height: 26,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: active ? MaColors.selection : null,
                    borderRadius: BorderRadius.circular(13),
                    border: active ? null : Border.all(color: MaColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.history,
                        size: 14,
                        color: MaColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          range.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: MaColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.expand_more,
                        size: 14,
                        color: MaColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              if (c.rangeError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    c.rangeError!,
                    style:
                        TextStyle(fontSize: 11, color: MaColors.removed),
                  ),
                ),
              if (commits.isNotEmpty) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => setState(() => _showCommits = !_showCommits),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${commits.length} ${commits.length == 1 ? 'commit' : 'commits'}',
                          style: TextStyle(
                            fontSize: 11,
                            color: MaColors.textMuted,
                          ),
                        ),
                        Icon(
                          _showCommits ? Icons.expand_less : Icons.expand_more,
                          size: 14,
                          color: MaColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showCommits)
                  for (final commit in commits.take(10))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Row(
                        children: [
                          Text(
                            commit.shortHash,
                            style: codeTextStyle(fontSize: 11)
                                .copyWith(color: MaColors.textMuted),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              commit.subject,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: MaColors.text,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            commit.relativeDate,
                            style: TextStyle(
                              fontSize: 11,
                              color: MaColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }
}
