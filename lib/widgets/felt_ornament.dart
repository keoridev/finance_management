import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../l10n/tr.dart';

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

/// What the band is made of.
enum FeltPattern {
  /// «Кочкор мүйүз», the ram's horns of the shyrdak.
  horns('Рога'),
  waves('Волны'),
  peaks('Горы'),
  yurts('Юрты'),
  tulips('Тюльпаны'),
  diamonds('Ромбы');

  final String _title;
  String get title => tr(_title);
  const FeltPattern(this._title);

  /// Horns may hang, a yurt or a flower may not.
  bool get isUpright => this == yurts || this == tulips;

  /// Set by AppearanceSettings.
  static FeltPattern current = horns;
}

/// A band of ornament, the curl cut into Kyrgyz shyrdak felt rugs. With
/// [progress] below 1 it is partly drawn: it grows from the middle outwards.
class FeltOrnament extends StatelessWidget {
  final Color color;
  final double height;
  final double progress;

  /// Null: the one the person has chosen.
  final FeltPattern? pattern;

  const FeltOrnament({
    super.key,
    required this.color,
    this.height = 30,
    this.progress = 1,
    this.pattern,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(double.infinity, height),
        painter: _BandPainter(color, progress, pattern ?? FeltPattern.current),
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  final Color color;
  final double progress;
  final FeltPattern pattern;

  const _BandPainter(this.color, this.progress, this.pattern);

  /// The part of the time one motif takes; the rest is the delay to the edge.
  static const double _motifShare = 0.55;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || size.isEmpty) return;
    final h = size.height;
    final width = switch (pattern) {
      FeltPattern.horns || FeltPattern.peaks => 1.7,
      FeltPattern.waves => 1.25,
      FeltPattern.yurts => 1.75,
      FeltPattern.tulips => 1.45,
      FeltPattern.diamonds => 1.3,
    };
    final count = math.max(1, (size.width / (h * width)).round());
    final step = size.width / count;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // One half for the patterns that are the same on both sides.
    final (lines, isMirrored) = switch (pattern) {
      FeltPattern.horns => ([_horn(h, step / 2)], true),
      FeltPattern.waves => ([_wave(h, step)], false),
      FeltPattern.peaks => (_peak(h, step / 2), true),
      FeltPattern.yurts => (_yurt(h, step / 2), true),
      FeltPattern.tulips => (_tulip(h, step / 2), true),
      FeltPattern.diamonds => (_diamond(h, step / 2), true),
    };
    final middle = (count - 1) / 2;
    for (var i = 0; i < count; i++) {
      final distance = middle == 0 ? 0.0 : (i - middle).abs() / middle;
      final drawn = ((progress - distance * (1 - _motifShare)) / _motifShare)
          .clamp(0.0, 1.0);
      if (drawn == 0) continue;
      for (final line in lines) {
        final path = drawn == 1 ? line : _part(line, drawn);
        for (final side in isMirrored ? const [-1.0, 1.0] : const [1.0]) {
          canvas.save();
          canvas.translate(step * (i + 0.5), 0);
          canvas.scale(side, 1);
          canvas.drawPath(path, paint);
          canvas.restore();
        }
      }
    }

    final half = size.width / 2 * progress;
    canvas.drawLine(
      Offset(size.width / 2 - half, h * 0.94),
      Offset(size.width / 2 + half, h * 0.94),
      paint..strokeWidth = h * 0.09,
    );
  }

  static Path _part(Path line, double drawn) {
    final metric = line.computeMetrics().first;
    return metric.extractPath(0, metric.length * drawn);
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

  /// Runs to the right, and its crest curls over.
  Path _wave(double h, double width) {
    final center = Offset(width * 0.1, h * 0.42);
    final radius = math.min(width * 0.34, h * 0.32);
    return spiralPath(
      center: center,
      radius: radius,
      from: Path()
        ..moveTo(-width / 2, h * 0.90)
        ..quadraticBezierTo(center.dx - radius, h * 0.86, center.dx - radius, center.dy),
    );
  }

  /// The right slope of a peak with a smaller one in it.
  List<Path> _peak(double h, double halfWidth) => [
    Path()
      ..moveTo(0, h * 0.12)
      ..lineTo(halfWidth, h * 0.90),
    Path()
      ..moveTo(0, h * 0.50)
      ..lineTo(halfWidth * 0.5, h * 0.90),
  ];

  /// The right half of the roof with the wall, the band under the roof.
  List<Path> _yurt(double h, double halfWidth) => [
    Path()
      ..moveTo(0, h * 0.10)
      ..lineTo(halfWidth * 0.18, h * 0.10)
      ..quadraticBezierTo(halfWidth * 0.56, h * 0.18, halfWidth * 0.74, h * 0.48)
      ..lineTo(halfWidth * 0.74, h * 0.90),
    Path()
      ..moveTo(0, h * 0.48)
      ..lineTo(halfWidth * 0.74, h * 0.48),
  ];

  /// The right half of the cup with its middle petal, the stem and a leaf.
  List<Path> _tulip(double h, double halfWidth) => [
    Path()
      ..moveTo(0, h * 0.56)
      ..cubicTo(halfWidth * 0.62, h * 0.56, halfWidth * 0.62, h * 0.28, halfWidth * 0.48, h * 0.08)
      ..lineTo(0, h * 0.32),
    Path()
      ..moveTo(0, h * 0.56)
      ..lineTo(0, h * 0.90),
    Path()
      ..moveTo(0, h * 0.88)
      ..quadraticBezierTo(halfWidth * 0.60, h * 0.86, halfWidth * 0.80, h * 0.58),
  ];

  /// The right half of a rhombus with a smaller one in it.
  List<Path> _diamond(double h, double halfWidth) => [
    Path()
      ..moveTo(0, h * 0.08)
      ..lineTo(halfWidth * 0.92, h * 0.47)
      ..lineTo(0, h * 0.86),
    Path()
      ..moveTo(0, h * 0.34)
      ..lineTo(halfWidth * 0.32, h * 0.47)
      ..lineTo(0, h * 0.60),
  ];

  @override
  bool shouldRepaint(_BandPainter old) =>
      old.color != color || old.progress != progress || old.pattern != pattern;
}
