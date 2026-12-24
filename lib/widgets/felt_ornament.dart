import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A row of «кочкор мүйүз» (ram's horns), the curl cut into Kyrgyz shyrdak
/// felt rugs. Adjacent motifs interlock the way the felt pieces do.
class FeltOrnament extends StatelessWidget {
  final Color color;
  final double height;

  const FeltOrnament({super.key, required this.color, this.height = 30});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(double.infinity, height),
        painter: _HornsPainter(color),
      ),
    );
  }
}

class _HornsPainter extends CustomPainter {
  final Color color;

  const _HornsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final count = math.max(1, (size.width / (h * 1.7)).round());
    final step = size.width / count;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (var i = 0; i < count; i++) {
      canvas.save();
      canvas.translate(step * (i + 0.5), 0);
      for (final side in const [-1.0, 1.0]) {
        canvas.save();
        canvas.scale(side, 1);
        canvas.drawPath(_horn(h, step / 2), paint);
        canvas.restore();
      }
      canvas.restore();
    }

    canvas.drawLine(
      Offset(0, h * 0.94),
      Offset(size.width, h * 0.94),
      paint..strokeWidth = h * 0.09,
    );
  }

  /// The right horn: a stem from the base that rises and curls outwards.
  Path _horn(double h, double halfWidth) {
    final center = Offset(halfWidth * 0.52, h * 0.38);
    final radius = math.min(halfWidth * 0.40, h * 0.30);
    final path = Path()..moveTo(0, h * 0.90);

    final start = center + Offset(-radius, 0);
    path.quadraticBezierTo(0, h * 0.62, start.dx, start.dy);
    const turns = 1.35;
    const segments = 40;
    for (var i = 1; i <= segments; i++) {
      final t = i / segments;
      final angle = math.pi + t * turns * 2 * math.pi;
      final r = radius * (1 - 0.80 * t);
      path.lineTo(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
    }
    return path;
  }

  @override
  bool shouldRepaint(_HornsPainter oldDelegate) => oldDelegate.color != color;
}
