import 'package:material_ui/material_ui.dart';

import '../stats/daily_stats.dart';
import '../theme/ma_colors.dart';

Future<void> showStatsDialog(BuildContext context, StatsController stats) {
  return showDialog<void>(
    context: context,
    builder: (_) => _StatsDialog(stats: stats),
  );
}

class _StatsDialog extends StatelessWidget {
  const _StatsDialog({required this.stats});

  final StatsController stats;

  static const _weekdays = '日月火水木金土';

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: MaColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SizedBox(
          width: 520,
          child: ListenableBuilder(
            listenable: stats,
            builder: (context, _) {
              final today = stats.today;
              final days = stats.lastDays(7);
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.spa_outlined,
                          size: 18,
                          color: MaColors.accent,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '今日の整い',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: MaColors.text,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          tooltip: '閉じる',
                          color: MaColors.textMuted,
                          visualDensity: VisualDensity.compact,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _tile(
                          '集中',
                          '${today.focusSessions}回',
                          sub: '${today.focusMinutes}分',
                        ),
                        const SizedBox(width: 10),
                        _tile('確認したファイル', '${today.filesReviewed}'),
                        const SizedBox(width: 10),
                        _tile('送ったコメント', '${today.commentsSent}'),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      '直近7日の集中',
                      style: TextStyle(
                        fontSize: 12,
                        color: MaColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _chart(days),
                    const SizedBox(height: 18),
                    Text(
                      _closing(today.focusSessions),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: MaColors.textSecondary,
                      ),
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

  String _closing(int sessions) {
    if (sessions >= 4) return 'よく整いました。今日はこのくらいで。';
    if (sessions >= 1) return 'いいリズムです。休憩も忘れずに。';
    return 'ひと呼吸おいてから始めましょう。';
  }

  Widget _tile(String label, String value, {String? sub}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: MaColors.background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 11, color: MaColors.textMuted),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: MaColors.text,
              ),
            ),
            if (sub != null)
              Text(
                sub,
                style: TextStyle(fontSize: 11, color: MaColors.textSecondary),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chart(List<(DateTime, DayStats)> days) {
    var maxMinutes = 1;
    for (final d in days) {
      if (d.$2.focusMinutes > maxMinutes) maxMinutes = d.$2.focusMinutes;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        for (var i = 0; i < days.length; i++)
          _bar(
            days[i].$1,
            days[i].$2.focusMinutes,
            maxMinutes,
            isToday: i == days.length - 1,
          ),
      ],
    );
  }

  Widget _bar(
    DateTime day,
    int minutes,
    int maxMinutes, {
    required bool isToday,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (minutes > 0)
          Text(
            '$minutes',
            style: TextStyle(fontSize: 10, color: MaColors.textMuted),
          ),
        const SizedBox(height: 2),
        Container(
          width: 22,
          height: 8 + 92 * minutes / maxMinutes,
          decoration: BoxDecoration(
            color: isToday ? MaColors.accentText : MaColors.accent,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _weekdays[day.weekday % 7],
          style: TextStyle(
            fontSize: 11,
            fontWeight: isToday ? FontWeight.w500 : FontWeight.w400,
            color: isToday ? MaColors.text : MaColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
