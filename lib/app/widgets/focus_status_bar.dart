import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/focus/focus_timer.dart';
import '../../features/stats/daily_stats.dart';
import '../../features/stats/widgets/stats_dialog.dart';
import '../../shared/theme/ma_colors.dart';
import '../../shared/theme/ma_theme.dart';
import '../../shared/widgets/zen/incense_stick.dart';
import '../state/text_scale_controller.dart';

class FocusStatusBar extends StatelessWidget {
  const FocusStatusBar({
    super.key,
    required this.timer,
    required this.stats,
    required this.textScale,
    this.hint,
  });

  final FocusTimer timer;
  final StatsController stats;
  final TextScaleController textScale;

  /// Transient text such as the pending key chord ("⌘K …").
  final ValueListenable<String?>? hint;

  double _remainingFraction() {
    final total = timer.currentPhaseDuration.inMilliseconds;
    if (total <= 0) return 0;
    return (timer.remaining.inMilliseconds / total).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([timer, stats, textScale]),
      builder: (context, _) {
        final running = timer.isRunning;
        final isFocus = timer.phase == FocusPhase.focus;
        final Color bg;
        final Color fg;
        if (!running) {
          bg = Colors.transparent;
          fg = MaColors.textSecondary;
        } else if (isFocus) {
          bg = MaColors.accentSoft;
          fg = MaColors.accentText;
        } else {
          bg = MaColors.selection;
          fg = MaColors.selectionText;
        }
        final count = stats.today.focusSessions;
        final every = timer.longRestEvery;
        final filled = (count > 0 && count % every == 0)
            ? every
            : count % every;
        return Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Tooltip(
                message: '⌘T start / pause',
                child: Material(
                  color: bg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: running
                        ? BorderSide.none
                        : BorderSide(color: MaColors.border, width: 0.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: timer.toggle,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isFocus
                                ? Icons.local_fire_department_outlined
                                : Icons.spa_outlined,
                            size: 14,
                            color: fg,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${focusPhaseLabel(timer.phase)} ${timer.remainingLabel}',
                            style: TextStyle(
                              fontSize: 12,
                              color: fg,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            running ? Icons.pause : Icons.play_arrow,
                            size: 14,
                            color: fg,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IncenseStick(remaining: _remainingFraction(), running: running),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.skip_next_outlined, size: 15),
                tooltip: 'Skip',
                color: MaColors.textMuted,
                visualDensity: VisualDensity.compact,
                onPressed: timer.skip,
              ),
              IconButton(
                icon: const Icon(Icons.restart_alt, size: 15),
                tooltip: 'Reset',
                color: MaColors.textMuted,
                visualDensity: VisualDensity.compact,
                onPressed: timer.reset,
              ),
              const SizedBox(width: 10),
              Tooltip(
                message: 'Today',
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => showStatsDialog(context, stats),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < every; i++)
                          Container(
                            width: 6,
                            height: 6,
                            margin: EdgeInsets.only(left: i == 0 ? 0 : 4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i < filled
                                  ? MaColors.accent
                                  : MaColors.track,
                            ),
                          ),
                        if (count > 0) ...[
                          const SizedBox(width: 8),
                          Text(
                            'today $count',
                            style: TextStyle(
                              fontSize: 11,
                              color: MaColors.textMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.text_decrease, size: 15),
                tooltip: 'Smaller text (⌘−)',
                color: MaColors.textMuted,
                visualDensity: VisualDensity.compact,
                onPressed: textScale.canDecrease ? textScale.decrease : null,
              ),
              Tooltip(
                message: 'Reset text size (⌘0)',
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: textScale.reset,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Text(
                      textScale.label,
                      style: TextStyle(
                        fontSize: 11,
                        color: MaColors.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.text_increase, size: 15),
                tooltip: 'Larger text (⌘+)',
                color: MaColors.textMuted,
                visualDensity: VisualDensity.compact,
                onPressed: textScale.canIncrease ? textScale.increase : null,
              ),
              const SizedBox(width: 10),
              if (hint != null)
                ValueListenableBuilder<String?>(
                  valueListenable: hint!,
                  builder: (context, text, _) => text == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Text(
                            text,
                            key: const Key('chord-hint'),
                            style: TextStyle(
                              fontSize: 12,
                              color: MaColors.accentText,
                            ),
                          ),
                        ),
                ),
              Flexible(
                child: Text(
                  'read → note → settle',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: accentTextStyle(
                    fontSize: 14,
                    italic: true,
                    color: MaColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
