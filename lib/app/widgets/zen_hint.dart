import 'package:material_ui/material_ui.dart';

import '../../shared/theme/ma_colors.dart';

/// A faint line shown when zen mode starts; it fades away on its own.
class ZenHint extends StatelessWidget {
  const ZenHint({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 6,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: 0),
          duration: const Duration(milliseconds: 3200),
          curve: const Interval(0.55, 1, curve: Curves.easeOut),
          builder: (context, v, _) => Opacity(
            opacity: v,
            child: Center(
              child: Text(
                'zen  ·  ⌘K Z or esc esc to leave',
                style: TextStyle(fontSize: 11, color: MaColors.textMuted),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
