import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// An open envelope with a banknote in it. The less is left, the deeper the
/// note sits.
class EnvelopeView extends StatelessWidget {
  final Color color;
  final IconData icon;

  /// From 1 for full to 0 for empty.
  final double share;
  final double height;

  const EnvelopeView({super.key, required this.color, required this.icon, required this.share, this.height = 62});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: share),
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 700),
    curve: Curves.easeInOutCubic,
    builder: (context, value, child) => CustomPaint(
      painter: _EnvelopePainter(color, value),
      child: child,
    ),
    child: SizedBox(
      height: height,
      child: Align(
        alignment: const Alignment(0, 0.72),
        child: Icon(icon, size: height * 0.27, color: AppColors.onHoney),
      ),
    ),
  );
}

class _EnvelopePainter extends CustomPainter {
  final Color color;
  final double share;

  const _EnvelopePainter(this.color, this.share);

  static Color _darker(Color color, double by) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness - by).clamp(0.0, 1.0)).toColor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    final mouth = h * 0.42;
    final inside = Paint()..color = _darker(color, 0.17);

    // The flap is lifted.
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.04, mouth + 1)
        ..lineTo(w * 0.42, h * 0.07)
        ..quadraticBezierTo(w * 0.5, 0, w * 0.58, h * 0.07)
        ..lineTo(w * 0.96, mouth + 1)
        ..close(),
      inside,
    );
    canvas.drawRect(Rect.fromLTRB(0, mouth, w, h * 0.8), inside);

    if (share > 0) {
      final top = ui.lerpDouble(mouth + h * 0.2, h * 0.1, share)!;
      final note = RRect.fromRectAndRadius(Rect.fromLTRB(w * 0.15, top, w * 0.85, h * 0.9), const Radius.circular(3));
      canvas
        ..drawRRect(note, Paint()..color = const Color(0xFFF7F2E2))
        ..drawRRect(
          note.deflate(h * 0.05),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFF6FA57C),
        )
        ..drawCircle(Offset(w / 2, top + h * 0.22), h * 0.085, Paint()..color = const Color(0xFF6FA57C));
    }

    canvas.drawPath(
      Path()
        ..moveTo(0, mouth)
        ..lineTo(w * 0.42, h * 0.68)
        ..quadraticBezierTo(w * 0.5, h * 0.73, w * 0.58, h * 0.68)
        ..lineTo(w, mouth)
        ..lineTo(w, h - 8)
        ..quadraticBezierTo(w, h, w - 8, h)
        ..lineTo(8, h)
        ..quadraticBezierTo(0, h, 0, h - 8)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_EnvelopePainter old) => old.color != color || old.share != share;
}
