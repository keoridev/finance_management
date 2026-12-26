import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/holiday.dart';
import '../theme/app_colors.dart';

/// Decorates the edge it stands at: felt toys on a cord hang from the top for
/// New Year, tulips grow from the bottom for Nooruz.
class HolidayGarland extends StatelessWidget {
  final Holiday holiday;
  final double height;

  const HolidayGarland({super.key, required this.holiday, this.height = 46});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(double.infinity, height),
        painter: switch (holiday) {
          Holiday.newYear => _ToysPainter(AppColors.textSecondary),
          Holiday.nooruz => const _TulipsPainter(),
        },
      ),
    ),
  );
}

Paint _line(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _ToysPainter extends CustomPainter {
  final Color cord;

  const _ToysPainter(this.cord);

  @override
  void paint(Canvas canvas, Size size) {
    // Two or more arcs, a toy at each quarter of an arc
    final arcs = math.max(2, (size.width / 180).round());
    final width = size.width / arcs;
    final sag = size.height * 0.30;
    var toy = 0;
    for (var i = 0; i < arcs; i++) {
      final left = i * width;
      canvas.drawPath(
        Path()
          ..moveTo(left, 1)
          ..quadraticBezierTo(left + width / 2, sag * 2, left + width, 1),
        _line(cord.withValues(alpha: 0.7), 1.6),
      );
      for (final t in const [0.17, 0.39, 0.61, 0.83]) {
        final at = Offset(left + width * t, 1 + 4 * t * (1 - t) * (sag - 0.5));
        _toy(canvas, at, size.height * 0.27, toy++);
      }
    }
  }

  void _toy(Canvas canvas, Offset at, double r, int index) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(index.isEven ? 0.07 : -0.09)
      ..drawLine(Offset.zero, Offset(0, r * 0.55), _line(cord.withValues(alpha: 0.7), 1.2))
      ..translate(0, r * 1.35);
    switch (index % 4) {
      case 0:
        // A mandarin
        canvas
          ..drawCircle(Offset.zero, r * 0.92, Paint()..color = const Color(0xFFF47A2A))
          ..drawPath(
            Path()
              ..moveTo(0, -r * 0.8)
              ..cubicTo(r * 0.3, -r * 1.5, r * 1.1, -r * 1.4, r * 1.2, -r * 1.1)
              ..cubicTo(r * 0.9, -r * 0.6, r * 0.3, -r * 0.5, 0, -r * 0.8)
              ..close(),
            Paint()..color = const Color(0xFF64B37C),
          );
      case 1:
        // A fir
        final green = Paint()..color = const Color(0xFF3F8A5B);
        for (final (y, w) in const [(-1.0, 0.62), (-0.45, 0.86), (0.1, 1.08)]) {
          canvas.drawPath(
            Path()
              ..moveTo(0, r * y)
              ..lineTo(r * w, r * (y + 0.85))
              ..lineTo(-r * w, r * (y + 0.85))
              ..close(),
            green,
          );
        }
      case 2:
        // A snowflake
        final ice = _line(const Color(0xFF6C97D4), r * 0.20);
        for (var i = 0; i < 6; i++) {
          canvas
            ..save()
            ..rotate(i * math.pi / 3)
            ..drawLine(Offset.zero, Offset(0, -r), ice)
            ..drawLine(Offset(0, -r * 0.58), Offset(r * 0.28, -r * 0.88), ice)
            ..drawLine(Offset(0, -r * 0.58), Offset(-r * 0.28, -r * 0.88), ice)
            ..restore();
        }
      case _:
        // A felt ball with a stitch
        canvas
          ..drawCircle(Offset.zero, r * 0.92, Paint()..color = const Color(0xFFC65F57))
          ..drawPath(
            Path()
              ..moveTo(-r * 0.62, -r * 0.1)
              ..quadraticBezierTo(0, r * 0.4, r * 0.62, -r * 0.1),
            _line(const Color(0xFFFFF6E6), r * 0.16),
          );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ToysPainter old) => old.cord != cord;
}

/// One tulip, [h] tall, growing from [root].
void paintTulip(Canvas canvas, Offset root, double h, Color color, {double lean = 0}) {
  final head = root + Offset(h * lean, -h * 0.72);
  final stem = _line(const Color(0xFF4C9A63), h * 0.075);
  canvas
    ..drawPath(
      Path()
        ..moveTo(root.dx, root.dy)
        ..quadraticBezierTo(root.dx, root.dy - h * 0.4, head.dx, head.dy),
      stem,
    )
    ..drawPath(
      Path()
        ..moveTo(root.dx, root.dy)
        ..cubicTo(root.dx + h * 0.06, root.dy - h * 0.3, root.dx + h * 0.22, root.dy - h * 0.42, root.dx + h * 0.30, root.dy - h * 0.52)
        ..cubicTo(root.dx + h * 0.32, root.dy - h * 0.28, root.dx + h * 0.2, root.dy - h * 0.06, root.dx, root.dy)
        ..close(),
      Paint()..color = const Color(0xFF64B37C),
    );
  final r = h * 0.17;
  final dark = HSLColor.fromColor(color);
  canvas
    ..drawPath(
      Path()
        ..moveTo(head.dx, head.dy + r * 0.7)
        ..cubicTo(head.dx - r * 1.5, head.dy + r * 0.5, head.dx - r * 1.1, head.dy - r * 1.1, head.dx - r * 0.9, head.dy - r * 1.5)
        ..lineTo(head.dx - r * 0.35, head.dy - r * 0.9)
        ..lineTo(head.dx, head.dy - r * 1.65)
        ..lineTo(head.dx + r * 0.35, head.dy - r * 0.9)
        ..lineTo(head.dx + r * 0.9, head.dy - r * 1.5)
        ..cubicTo(head.dx + r * 1.1, head.dy - r * 1.1, head.dx + r * 1.5, head.dy + r * 0.5, head.dx, head.dy + r * 0.7)
        ..close(),
      Paint()..color = color,
    )
    ..drawPath(
      Path()
        ..moveTo(head.dx, head.dy + r * 0.7)
        ..cubicTo(head.dx - r * 0.75, head.dy, head.dx - r * 0.3, head.dy - r * 1.2, head.dx, head.dy - r * 1.65)
        ..cubicTo(head.dx + r * 0.3, head.dy - r * 1.2, head.dx + r * 0.75, head.dy, head.dx, head.dy + r * 0.7)
        ..close(),
      Paint()..color = dark.withLightness((dark.lightness - 0.1).clamp(0.0, 1.0)).toColor(),
    );
}

const tulipColors = [Color(0xFFD8493A), Color(0xFFF0B04A), Color(0xFFE58FA6)];

class _TulipsPainter extends CustomPainter {
  const _TulipsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(1, size.height - 1),
      Offset(size.width - 1, size.height - 1),
      _line(const Color(0xFF64B37C), 2),
    );
    final count = (size.width / 26).floor();
    final random = math.Random(21);
    for (var i = 0; i < count; i++) {
      final x = (i + 0.5) / count * size.width + (random.nextDouble() - 0.5) * 8;
      final tall = size.height * (0.62 + random.nextDouble() * 0.36);
      paintTulip(
        canvas,
        Offset(x, size.height - 1),
        tall,
        tulipColors[random.nextInt(3)],
        lean: (random.nextDouble() - 0.5) * 0.24,
      );
    }
  }

  @override
  bool shouldRepaint(_TulipsPainter old) => false;
}
