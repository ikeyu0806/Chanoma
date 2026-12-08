import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/ma_theme_scope.dart';
import 'enso.dart';

/// Layered soft ink-wash mountains with a faint ensō moon. Static.
class InkMountains extends StatelessWidget {
  const InkMountains({super.key, required this.ink});

  final Color ink;

  @override
  Widget build(BuildContext context) {
    // Rebuild on day/night switches: colors come from MaColors getters.
    MaThemeScope.paletteOf(context);
    return RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _MountainsPainter(ink)),
    );
  }
}

class _MountainsPainter extends CustomPainter {
  _MountainsPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // Moon / ensō.
    final moon = math.min(w, h) * 0.22;
    canvas.save();
    canvas.translate(w * 0.72, h * 0.14);
    EnsoPainter(
      color: ink.withValues(alpha: 0.10),
      strokeFactor: 0.05,
    ).paint(canvas, Size.square(moon));
    canvas.restore();

    void layer(double base, double amp, double alpha, double phase) {
      final path = Path()..moveTo(0, h);
      const steps = 48;
      for (var i = 0; i <= steps; i++) {
        final x = w * i / steps;
        final u = i / steps;
        final y =
            h * base -
            h *
                amp *
                (0.55 * math.sin(u * 5.2 + phase).abs() +
                    0.3 * math.sin(u * 11 + phase * 2).abs() * 0.5 +
                    0.15 * math.sin(u * 2.1 + phase));
        if (i == 0) {
          path.lineTo(x, y);
        } else {
          final px = w * (i - 0.5) / steps;
          path.quadraticBezierTo(px, y, x, y);
        }
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..isAntiAlias = true
          ..color = ink.withValues(alpha: alpha),
      );
    }

    layer(0.78, 0.22, 0.045, 0.4);
    layer(0.86, 0.16, 0.06, 1.7);
    layer(0.95, 0.10, 0.08, 3.1);
  }

  @override
  bool shouldRepaint(_MountainsPainter old) => old.ink != ink;
}
