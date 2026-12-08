import 'package:material_ui/material_ui.dart';

import '../focus/focus_timer.dart';
import '../theme/ma_colors.dart';

class RestOverlay extends StatelessWidget {
  const RestOverlay({
    super.key,
    required this.timer,
    required this.onDismiss,
  });

  final FocusTimer timer;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        return Container(
          color: MaColors.background.withValues(alpha: 0.88),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.spa_outlined, size: 28, color: MaColors.accent),
              const SizedBox(height: 12),
              Text(
                '${focusPhaseLabel(timer.phase)}の時間です',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: MaColors.text,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '画面から目を離して、深呼吸しましょう',
                style: TextStyle(fontSize: 13, color: MaColors.textSecondary),
              ),
              const SizedBox(height: 18),
              Text(
                timer.remainingLabel,
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w500,
                  color: MaColors.accentText,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: MaColors.textSecondary,
                    ),
                    onPressed: onDismiss,
                    child: const Text('閉じる'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: MaColors.accentSoft,
                      foregroundColor: MaColors.accentText,
                      shape: const StadiumBorder(),
                      elevation: 0,
                    ),
                    onPressed: timer.skip,
                    child: const Text('スキップして集中へ'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
