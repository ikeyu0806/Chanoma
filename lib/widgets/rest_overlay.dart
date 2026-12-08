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
              Icon(Icons.spa_outlined, size: 28, color: MaColors.accent),
              const SizedBox(height: 12),
              Text(
                'Time for a ${focusPhaseLabel(timer.phase)}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: MaColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Look away from the screen and breathe.',
                style: TextStyle(fontSize: 13, color: MaColors.textSecondary),
              ),
              const SizedBox(height: 18),
              Text(
                timer.remainingLabel,
                style: TextStyle(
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
                    child: const Text('close'),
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
                    child: const Text('skip to focus'),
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
