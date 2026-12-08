import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/ma_colors.dart';
import '../../theme/ma_theme_scope.dart';
import '../../theme/ma_theme.dart';

/// Default size of the opening in the ring, as a fraction of the circle.
const double kEnsoGap = 0.07;

/// A brush-drawn ensō: an open circle whose stroke starts thick and tapers
/// to a thin tail. [progress] (0..1) draws only that part of the full
/// stroke; [gap] is the opening between tail and start (0 closes the ring).
class EnsoPainter extends CustomPainter {
  EnsoPainter({
    required this.color,
    this.progress = 1,
    this.gap = kEnsoGap,
    this.trackColor,
    this.strokeFactor = 0.15,
  });

  final Color color;
  final double progress;
  final double gap;
  final Color? trackColor;

  /// Maximum brush width as a fraction of the diameter.
  final double strokeFactor;

  @override
  void paint(Canvas canvas, Size size) {
    final d = math.min(size.width, size.height);
    final maxW = d * strokeFactor;
    final r = d / 2 - maxW / 2 - 0.5;
    if (r <= 0) return;
    final center = size.center(Offset.zero);

    if (trackColor != null) {
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, d * 0.03)
          ..isAntiAlias = true
          ..color = trackColor!,
      );
    }
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0) return;

    // Start at the upper left and travel clockwise.
    const startAngle = -math.pi * 0.78;
    final fullSweep = 2 * math.pi * (1 - gap.clamp(0.0, 0.5));
    final sweep = fullSweep * p;
    final steps = math.max(8, (sweep / (2 * math.pi) * 120).ceil());

    double widthAt(double s) => maxW * (1 - 0.84 * math.pow(s, 1.15)) + 0.4;
    Offset pointAt(double angle) {
      final wobble = 1 + 0.018 * math.sin(angle * 3 + 1.3);
      return center + Offset(math.cos(angle), math.sin(angle)) * (r * wobble);
    }

    final outer = <Offset>[];
    final inner = <Offset>[];
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final angle = startAngle + sweep * t;
      // Taper by absolute position along the full stroke, so a partial ring
      // keeps the thick start.
      final w = widthAt(fullSweep == 0 ? 0 : sweep * t / fullSweep);
      final c = pointAt(angle);
      final n = Offset(math.cos(angle), math.sin(angle));
      outer.add(c + n * (w / 2));
      inner.add(c - n * (w / 2));
    }
    final path = Path()..moveTo(outer.first.dx, outer.first.dy);
    for (final o in outer.skip(1)) {
      path.lineTo(o.dx, o.dy);
    }
    for (final i in inner.reversed) {
      path.lineTo(i.dx, i.dy);
    }
    path.close();
    final paint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true
      ..color = color;
    canvas.drawPath(path, paint);
    // Round caps.
    canvas.drawCircle(pointAt(startAngle), widthAt(0) / 2, paint);
    final endW = widthAt(fullSweep == 0 ? 0 : sweep / fullSweep);
    canvas.drawCircle(pointAt(startAngle + sweep), endW / 2, paint);
  }

  @override
  bool shouldRepaint(EnsoPainter old) =>
      old.color != color ||
      old.progress != progress ||
      old.gap != gap ||
      old.trackColor != trackColor ||
      old.strokeFactor != strokeFactor;
}

/// The static ensō logo.
class EnsoMark extends StatelessWidget {
  const EnsoMark(this.size, {super.key, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    // Rebuild on day/night switches: colors come from MaColors getters.
    MaThemeScope.paletteOf(context);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: EnsoPainter(color: color ?? MaColors.text),
      ),
    );
  }
}

/// Ring that draws the ensō up to `reviewed / total`, with a number and a
/// small label beside it. The opening closes when everything is reviewed.
class EnsoProgress extends StatelessWidget {
  const EnsoProgress({
    super.key,
    required this.reviewed,
    required this.total,
    this.size = 36,
  });

  final int reviewed;
  final int total;
  final double size;

  bool get _complete => total > 0 && reviewed >= total;

  @override
  Widget build(BuildContext context) {
    // Rebuild on day/night switches: colors come from MaColors getters.
    MaThemeScope.paletteOf(context);
    final fraction = total <= 0 ? 0.0 : (reviewed / total).clamp(0.0, 1.0);
    final duration = MediaQuery.maybeDisableAnimationsOf(context) ?? false
        ? Duration.zero
        : const Duration(milliseconds: 600);
    final ink = MaColors.text;
    final muted = MaColors.textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: fraction),
            duration: duration,
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => TweenAnimationBuilder<double>(
              tween: Tween(end: _complete ? 0.0 : kEnsoGap),
              duration: duration,
              curve: Curves.easeOutCubic,
              builder: (context, gap, _) => CustomPaint(
                size: Size.square(size),
                painter: EnsoPainter(
                  color: ink,
                  progress: value,
                  gap: gap,
                  trackColor: ink.withValues(alpha: 0.10),
                  strokeFactor: 0.13,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$reviewed',
                    style: accentTextStyle(fontSize: 24, color: ink),
                  ),
                  TextSpan(
                    text: ' / $total',
                    style: accentTextStyle(fontSize: 17, color: muted),
                  ),
                ],
              ),
            ),
            if (_complete)
              Text(
                'all clear',
                style: accentTextStyle(
                  fontSize: 14,
                  italic: true,
                  color: MaColors.accentText,
                ),
              )
            else
              Text(
                'reviewed',
                style: TextStyle(fontSize: 10, color: muted, height: 1.2),
              ),
          ],
        ),
      ],
    );
  }
}
