import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A spiral that winds inwards from [startAngle], the base of every curl here.
Path spiralPath({
  required Offset center,
  required double radius,
  double turns = 1.35,
  double startAngle = math.pi,
  Path? from,
}) {
  const segments = 40;
  final path = from ?? Path();
  for (var i = 0; i <= segments; i++) {
    final t = i / segments;
    final angle = startAngle + t * turns * 2 * math.pi;
    final r = radius * (1 - 0.80 * t);
    final x = center.dx + r * math.cos(angle);
    final y = center.dy + r * math.sin(angle);
    if (i == 0 && from == null) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  return path;
}

/// A row of «кочкор мүйүз» (ram's horns), the curl cut into Kyrgyz shyrdak
/// felt rugs. With [progress] below 1 the horns are partly drawn: they grow
/// from the middle of the row outwards.
class FeltOrnament extends StatelessWidget {
  final Color color;
  final double height;
  final double progress;

  const FeltOrnament({
    super.key,
    required this.color,
    this.height = 30,
    this.progress = 1,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(double.infinity, height),
        painter: _HornsPainter(color, progress),
      ),
    );
  }
}

class _HornsPainter extends CustomPainter {
  final Color color;
  final double progress;

  const _HornsPainter(this.color, this.progress);

  /// The part of the time one motif takes; the rest is the delay to the edge.
  static const double _motifShare = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final h = size.height;
    final count = math.max(1, (size.width / (h * 1.7)).round());
    final step = size.width / count;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final horn = _horn(h, step / 2);
    final metric = horn.computeMetrics().first;
    final middle = (count - 1) / 2;
    for (var i = 0; i < count; i++) {
      final distance = middle == 0 ? 0.0 : (i - middle).abs() / middle;
      final drawn = ((progress - distance * (1 - _motifShare)) / _motifShare)
          .clamp(0.0, 1.0);
      if (drawn == 0) continue;
      final path = drawn == 1
          ? horn
          : metric.extractPath(0, metric.length * drawn);
      for (final side in const [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(step * (i + 0.5), 0);
        canvas.scale(side, 1);
        canvas.drawPath(path, paint);
        canvas.restore();
      }
    }

    final half = size.width / 2 * progress;
    canvas.drawLine(
      Offset(size.width / 2 - half, h * 0.94),
      Offset(size.width / 2 + half, h * 0.94),
      paint..strokeWidth = h * 0.09,
    );
  }

  /// The right horn: a stem from the base that rises and curls outwards.
  Path _horn(double h, double halfWidth) {
    final center = Offset(halfWidth * 0.52, h * 0.38);
    final radius = math.min(halfWidth * 0.40, h * 0.30);
    return spiralPath(
      center: center,
      radius: radius,
      from: Path()
        ..moveTo(0, h * 0.90)
        ..quadraticBezierTo(0, h * 0.62, center.dx - radius, center.dy),
    );
  }

  @override
  bool shouldRepaint(_HornsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
}
