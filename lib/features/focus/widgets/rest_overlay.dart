import 'package:material_ui/material_ui.dart';

import '../../../shared/theme/ma_colors.dart';
import '../../../shared/theme/ma_theme.dart';
import '../../../shared/widgets/zen/ink_mountains.dart';
import '../focus_timer.dart';

class RestOverlay extends StatelessWidget {
  const RestOverlay({super.key, required this.timer, required this.onDismiss});

  final FocusTimer timer;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            Container(color: MaColors.background.withValues(alpha: 0.93)),
            Positioned.fill(child: InkMountains(ink: MaColors.text)),
            Center(child: _content()),
          ],
        );
      },
    );
  }

  Widget _content() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Time for a ${focusPhaseLabel(timer.phase)}',
          style: TextStyle(fontSize: 12, color: MaColors.textMuted),
        ),
        const SizedBox(height: 10),
        Text(
          'Step away. Breathe.',
          style: accentTextStyle(
            fontSize: 38,
            italic: true,
            color: MaColors.accentText,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          timer.remainingLabel,
          style: TextStyle(
            fontSize: 24,
            color: MaColors.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()],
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
    );
  }
}
