import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/ma_colors.dart';
import '../../theme/ma_theme_scope.dart';

const Color kEmberColor = Color(0xFFD0643A);

/// A stick of incense, ~110x22. [remaining] (0..1) is the unburned part; the
/// ember glows at the burning end and smoke drifts above it while [running].
class IncenseStick extends StatefulWidget {
  const IncenseStick({
    super.key,
    required this.remaining,
    required this.running,
    this.width = 110,
    this.height = 22,
  });

  final double remaining;
  final bool running;
  final double width;
  final double height;

  @override
  State<IncenseStick> createState() => _IncenseStickState();
}

class _IncenseStickState extends State<IncenseStick>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  void _sync() {
    final animate =
        widget.running &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animate) {
      if (!_c.isAnimating) _c.repeat();
    } else if (_c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(IncenseStick old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild on day/night switches: colors come from MaColors getters.
    MaThemeScope.paletteOf(context);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          size: Size(widget.width, widget.height),
          painter: IncensePainter(
            remaining: widget.remaining.clamp(0.0, 1.0),
            running: widget.running,
            t: _c.value,
            ink: MaColors.text,
            ash: MaColors.border,
          ),
        ),
      ),
    );
  }
}

class IncensePainter extends CustomPainter {
  IncensePainter({
    required this.remaining,
    required this.running,
    required this.t,
    required this.ink,
    required this.ash,
  });

  final double remaining;
  final bool running;
  final double t;
  final Color ink;
  final Color ash;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 4.0;
    final y = size.height - 4;
    final left = pad;
    final right = size.width - pad;
    final burnX = left + (right - left) * remaining;

    // Ash remainder (burned part).
    if (burnX < right) {
      canvas.drawLine(
        Offset(burnX, y),
        Offset(right, y),
        Paint()
          ..color = ash
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
    }
    // Unburned stick.
    if (burnX > left) {
      canvas.drawLine(
        Offset(left, y),
        Offset(burnX, y),
        Paint()
          ..color = ink.withValues(alpha: 0.6)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
    if (remaining <= 0) return;

    final pulse = running ? 0.5 + 0.5 * math.sin(t * 2 * math.pi * 8) : 0.0;
    final emberAlpha = running ? 0.75 + 0.25 * pulse : 0.55;
    final glowR = running ? 4.0 + 1.5 * pulse : 3.0;
    final ember = Offset(burnX, y);
    canvas.drawCircle(
      ember,
      glowR,
      Paint()
        ..color = kEmberColor.withValues(alpha: emberAlpha * 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(
      ember,
      1.7,
      Paint()..color = kEmberColor.withValues(alpha: emberAlpha),
    );

    // Smoke curl.
    final height = y - 2;
    const segments = 22;
    final phase = t * 2 * math.pi * 2;
    Offset prev = ember.translate(0, -2);
    for (var i = 1; i <= segments; i++) {
      final f = i / segments;
      final amp = 1 + 5 * f;
      final x = burnX + amp * math.sin(f * 7 - phase + (running ? 0 : 0.6));
      final p = Offset(x, y - 2 - height * f);
      final alpha = (running ? 0.34 : 0.14) * (1 - f);
      canvas.drawLine(
        prev,
        p,
        Paint()
          ..color = ink.withValues(alpha: alpha)
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round,
      );
      prev = p;
    }
  }

  @override
  bool shouldRepaint(IncensePainter old) =>
      old.remaining != remaining ||
      old.running != running ||
      old.t != t ||
      old.ink != ink ||
      old.ash != ash;
}
