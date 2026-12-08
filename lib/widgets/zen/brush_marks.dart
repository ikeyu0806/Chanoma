import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme/ma_colors.dart';
import '../../theme/ma_theme_scope.dart';

/// Draws [points] (a polyline) as a brush stroke that tapers from
/// [startWidth] to [endWidth].
void _taperedStroke(
  Canvas canvas,
  List<Offset> points,
  double startWidth,
  double endWidth,
  Paint paint,
) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += (points[i] - points[i - 1]).distance;
  }
  if (total == 0) return;
  var walked = 0.0;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    final len = (b - a).distance;
    final n = math.max(1, (len / 0.6).ceil());
    for (var k = 0; k < n; k++) {
      final t = (walked + len * k / n) / total;
      final w = ui.lerpDouble(startWidth, endWidth, t)!;
      canvas.drawCircle(Offset.lerp(a, b, k / n)!, w / 2, paint);
    }
    walked += len;
  }
}

/// A hand-drawn check stroke: short down-stroke, long tapering up-stroke.
class BrushCheckPainter extends CustomPainter {
  BrushCheckPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    Offset pt(double x, double y) => Offset(x * s, y * s);
    final down = [pt(0.14, 0.54), pt(0.26, 0.66), pt(0.38, 0.82)];
    final up = [pt(0.38, 0.82), pt(0.52, 0.56), pt(0.70, 0.32), pt(0.90, 0.14)];
    _taperedStroke(canvas, down, s * 0.11, s * 0.17, paint);
    _taperedStroke(canvas, up, s * 0.17, s * 0.04, paint);
  }

  @override
  bool shouldRepaint(BrushCheckPainter old) => old.color != color;
}

class BrushCheck extends StatelessWidget {
  const BrushCheck({super.key, this.size = 16, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: BrushCheckPainter(color: color ?? MaColors.accent),
  );
}

/// Review state marker for a file row: brush check when reviewed, filled ink
/// dot when selected, small hollow dot otherwise.
class ReviewMark extends StatelessWidget {
  const ReviewMark({
    super.key,
    required this.reviewed,
    required this.selected,
    this.size = 16,
  });

  final bool reviewed;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Rebuild on day/night switches: colors come from MaColors getters.
    MaThemeScope.paletteOf(context);
    if (reviewed) return BrushCheck(size: size);
    final color = selected ? MaColors.text : MaColors.textMuted;
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? color : null,
            border: selected ? null : Border.all(color: color, width: 1),
          ),
        ),
      ),
    );
  }
}

/// A slightly irregular filled ink blot, used as the note marker.
class InkDotPainter extends CustomPainter {
  InkDotPainter({required this.color, this.seed = 7});

  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    const n = 9;
    final pts = <Offset>[
      for (var i = 0; i < n; i++)
        c +
            Offset(
                  math.cos(2 * math.pi * i / n),
                  math.sin(2 * math.pi * i / n),
                ) *
                (r * (0.72 + 0.28 * rnd.nextDouble())),
    ];
    final path = Path();
    final start = Offset.lerp(pts[n - 1], pts[0], 0.5)!;
    path.moveTo(start.dx, start.dy);
    for (var i = 0; i < n; i++) {
      final next = pts[(i + 1) % n];
      final mid = Offset.lerp(pts[i], next, 0.5)!;
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(InkDotPainter old) =>
      old.color != color || old.seed != seed;
}

class InkDot extends StatelessWidget {
  const InkDot({super.key, this.size = 8, this.seed = 7, this.color});

  final double size;
  final int seed;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: InkDotPainter(
      color: color ?? MaColors.text.withValues(alpha: 0.85),
      seed: seed,
    ),
  );
}

/// A short hand-drawn underline: slightly wavy quadratic path, drawn in
/// from the left as [progress] goes 0 -> 1.
class BrushUnderlinePainter extends CustomPainter {
  BrushUnderlinePainter({required this.color, this.progress = 1});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final y = size.height / 2;
    final w = size.width;
    final path = Path()
      ..moveTo(0, y + 0.6)
      ..quadraticBezierTo(w * 0.25, y - 1.6, w * 0.5, y + 0.2)
      ..quadraticBezierTo(w * 0.75, y + 1.8, w, y - 0.6);
    final metric = path.computeMetrics().first;
    final drawn = metric.extractPath(0, metric.length * progress.clamp(0, 1));
    canvas.drawPath(
      drawn,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2
        ..isAntiAlias = true
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(BrushUnderlinePainter old) =>
      old.color != color || old.progress != progress;
}
