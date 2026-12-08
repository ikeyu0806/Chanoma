import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../review/stable_hash.dart';
import '../../theme/ma_colors.dart';
import '../../theme/ma_theme_scope.dart';

/// Faint ink stain: 2-3 organic blobs and a few droplets, shaped
/// deterministically from [seed].
class InkWashPainter extends CustomPainter {
  InkWashPainter({required this.seed, required this.color});

  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    // One translucent layer: overlapping blobs stay one even, faint wash
    // instead of darkening where they meet.
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = color.withValues(alpha: 0.055),
    );
    final ink = Paint()
      ..isAntiAlias = true
      ..color = color;
    final blobCount = 2 + rnd.nextInt(2);
    for (var b = 0; b < blobCount; b++) {
      final center = Offset(
        size.width * (0.55 + 0.4 * rnd.nextDouble()),
        size.height * (0.5 + 0.45 * rnd.nextDouble()),
      );
      final radius = size.shortestSide * (0.16 + 0.18 * rnd.nextDouble());
      canvas.drawPath(_blob(rnd, center, radius), ink);
    }
    final drops = 3 + rnd.nextInt(3);
    for (var i = 0; i < drops; i++) {
      final c = Offset(
        size.width * (0.15 + 0.7 * rnd.nextDouble()),
        size.height * (0.1 + 0.6 * rnd.nextDouble()),
      );
      canvas.drawCircle(c, 1.5 + 4 * rnd.nextDouble(), ink);
    }
    canvas.restore();
  }

  Path _blob(math.Random rnd, Offset c, double r) {
    const n = 10;
    final phase = rnd.nextDouble() * math.pi * 2;
    final pts = <Offset>[
      for (var i = 0; i < n; i++)
        c +
            Offset(
                  math.cos(2 * math.pi * i / n + phase),
                  math.sin(2 * math.pi * i / n + phase),
                ) *
                (r * (0.6 + 0.4 * rnd.nextDouble())),
    ];
    final path = Path();
    final start = Offset.lerp(pts[n - 1], pts[0], 0.5)!;
    path.moveTo(start.dx, start.dy);
    for (var i = 0; i < n; i++) {
      final mid = Offset.lerp(pts[i], pts[(i + 1) % n], 0.5)!;
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(InkWashPainter old) =>
      old.seed != seed || old.color != color;
}

/// Ink stain in the bottom-right corner of its parent Stack, where a diff
/// usually leaves empty paper. Ignores pointer
/// events and does not affect layout. Fades and scales in whenever
/// [seedKey] changes.
class InkWash extends StatefulWidget {
  const InkWash({super.key, required this.seedKey, this.size = 240});

  final String seedKey;
  final double size;

  @override
  State<InkWash> createState() => _InkWashState();
}

class _InkWashState extends State<InkWash> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
  );
  bool _started = false;

  static int _seedOf(String key) =>
      int.parse(stableHash(key).substring(0, 8), radix: 16);

  void _play() {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _play();
    }
  }

  @override
  void didUpdateWidget(InkWash old) {
    super.didUpdateWidget(old);
    if (old.seedKey != widget.seedKey) _play();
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
    return Positioned(
      bottom: 0,
      right: 0,
      width: widget.size,
      height: widget.size,
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _t,
          child: ScaleTransition(
            alignment: Alignment.bottomRight,
            scale: Tween<double>(begin: 0.94, end: 1).animate(_t),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: InkWashPainter(
                  seed: _seedOf(widget.seedKey),
                  color: MaColors.text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
