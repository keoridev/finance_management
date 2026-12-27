import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/card_background.dart';
import '../theme/app_colors.dart';
import 'felt_ornament.dart';

/// The ground of a card: a pattern of a darker felt with a light stitch along
/// it, or the own photo of the person.
class CardBackgroundView extends StatelessWidget {
  final CardBackground background;
  final Color color;

  /// Needed for [CardBackground.photo] only. Without it the pattern of the
  /// theme is drawn.
  final String? photoPath;

  /// How much darker the pattern is than its ground.
  final double depth;

  const CardBackgroundView({
    super.key,
    required this.background,
    required this.color,
    this.photoPath,
    this.depth = 0.13,
  });

  static CardBackground get _ofTheme => switch (FeltPattern.current) {
    FeltPattern.horns => CardBackground.horns,
    FeltPattern.waves => CardBackground.waves,
    FeltPattern.peaks => CardBackground.mountains,
    FeltPattern.yurts => CardBackground.tunduk,
    FeltPattern.tulips => CardBackground.tulips,
    FeltPattern.diamonds => CardBackground.diamonds,
  };

  static bool _isPhoto(CardBackground background, String? path) =>
      background == CardBackground.photo && path != null && !kIsWeb;

  /// The colour of the text that is read over it.
  static Color inkOn(Color color, CardBackground background, String? photoPath) =>
      _isPhoto(background, photoPath) || color.computeLuminance() <= 0.22 ? Colors.white : AppColors.onHoney;

  @override
  Widget build(BuildContext context) {
    final pattern = ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _PatternPainter(
            background == CardBackground.photo || background == CardBackground.theme ? _ofTheme : background,
            AppColors.shown(color),
            depth,
          ),
        ),
      ),
    );
    if (!_isPhoto(background, photoPath)) return pattern;
    return ExcludeSemantics(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(File(photoPath!), fit: BoxFit.cover, cacheWidth: 1000, errorBuilder: (_, _, _) => pattern),
          // The text stands on the left, so it is darker there.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xB8000000), Color(0x6B000000)]),
            ),
          ),
        ],
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  final CardBackground background;
  final Color color;
  final double depth;

  const _PatternPainter(this.background, this.color, this.depth);

  Color get _felt {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness((hsl.lightness - depth).clamp(0.0, 1.0)).toColor();
  }

  Paint _wide(double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _felt
    ..strokeWidth = width;

  Paint get _stitch => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..color = CardBackgroundView.inkOn(color, background, null).withValues(alpha: 0.28)
    ..strokeWidth = 1.2;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = color);
    switch (background) {
      case CardBackground.horns || CardBackground.photo || CardBackground.theme:
        _horns(canvas, size);
      case CardBackground.tunduk:
        _tunduk(canvas, size);
      case CardBackground.mountains:
        _mountains(canvas, size);
      case CardBackground.waves:
        _waves(canvas, size);
      case CardBackground.diamonds:
        _diamonds(canvas, size);
      case CardBackground.tulips:
        _tulips(canvas, size);
      case CardBackground.plain:
        break;
    }
  }

  void _both(Canvas canvas, Path path, double width) => canvas
    ..drawPath(path, _wide(width))
    ..drawPath(path, _stitch);

  /// Ram's horns sewn on the card the way they are on a shyrdak rug.
  void _horns(Canvas canvas, Size size) {
    final h = size.height;
    final radius = h * 0.24;
    final center = Offset(h * 0.27, -h * 0.60);
    final horn = spiralPath(
      center: center,
      radius: radius,
      turns: 1.4,
      from: Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(0, -h * 0.42, center.dx - radius, center.dy),
    );
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(size.width - h * 0.20, h * 1.04)
        ..scale(side, 1);
      _both(canvas, horn, h * 0.085);
      canvas.restore();
    }
  }

  /// The ring of a yurt with its crossed poles, half behind the edge.
  void _tunduk(Canvas canvas, Size size) {
    final h = size.height;
    final center = Offset(size.width - h * 0.30, h * 0.62);
    final radius = h * 0.52;
    final width = h * 0.075;
    canvas
      ..save()
      ..clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: radius)));
    for (final angle in const [math.pi / 4, -math.pi / 4]) {
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(angle);
      for (final shift in const [-0.32, 0.0, 0.32]) {
        final y = radius * shift;
        _both(
          canvas,
          Path()
            ..moveTo(-radius, y * 0.6)
            ..quadraticBezierTo(0, y * 1.7, radius, y * 0.6),
          width * 0.62,
        );
      }
      canvas.restore();
    }
    canvas.restore();
    _both(canvas, Path()..addOval(Rect.fromCircle(center: center, radius: radius)), width * 1.35);
  }

  void _mountains(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Path ridge(List<(double, double)> points) {
      final path = Path()..moveTo(points.first.$1 * w, points.first.$2 * h);
      for (final (x, y) in points.skip(1)) {
        path.lineTo(x * w, y * h);
      }
      return path;
    }

    const far = [(0.30, 1.05), (0.60, 0.42), (0.70, 0.60), (0.84, 0.22), (1.10, 0.86)];
    const near = [(0.52, 1.05), (0.74, 0.68), (0.82, 0.80), (0.95, 0.56), (1.10, 0.78)];
    final felt = _felt;
    canvas
      ..drawPath(
        ridge(far)
          ..lineTo(w * 1.1, h * 1.1)
          ..close(),
        Paint()..color = Color.lerp(color, felt, 0.55)!,
      )
      ..drawPath(ridge(far).shift(Offset(0, h * 0.045)), _stitch)
      ..drawPath(
        ridge(near)
          ..lineTo(w * 1.1, h * 1.1)
          ..close(),
        Paint()..color = felt,
      )
      ..drawPath(ridge(near).shift(Offset(0, h * 0.045)), _stitch);
  }

  void _waves(Canvas canvas, Size size) {
    final h = size.height;
    final step = h * 0.34;
    for (var row = 0; row < 3; row++) {
      final y = h * (0.58 + row * 0.19);
      final path = Path()..moveTo(size.width + step, y);
      // Shorter at the top, so the numbers stay on a clean ground.
      final from = size.width * (0.52 - row * 0.16);
      var x = size.width + step;
      var isUp = row.isEven;
      while (x > from) {
        path.relativeQuadraticBezierTo(-step / 2, isUp ? -h * 0.15 : h * 0.15, -step, 0);
        x -= step;
        isUp = !isUp;
      }
      _both(canvas, path, h * 0.07);
    }
  }

  void _diamonds(Canvas canvas, Size size) {
    final h = size.height;
    final half = Size(h * 0.17, h * 0.25);
    Path diamond(Offset at, double scale) => Path()
      ..addPolygon([
        at + Offset(0, -half.height * scale),
        at + Offset(half.width * scale, 0),
        at + Offset(0, half.height * scale),
        at + Offset(-half.width * scale, 0),
      ], true);
    final fill = Paint()..color = _felt;
    for (var column = 0; column < 5; column++) {
      for (var row = -1; row < 5; row++) {
        final at = Offset(
          size.width - column * half.width,
          (row * 2 + (column.isEven ? 0 : 1)) * half.height,
        );
        // Fewer of them towards the text
        if (column >= 3 && row < 1) continue;
        canvas
          ..drawPath(diamond(at, 0.84), fill)
          ..drawPath(diamond(at, 0.5), _stitch);
      }
    }
  }

  /// Three flowers of different height at the right edge.
  void _tulips(Canvas canvas, Size size) {
    final h = size.height;
    final fill = Paint()..color = _felt;
    for (final (x, top, scale) in const [(0.98, 0.42, 0.8), (0.24, 0.50, 0.72), (0.60, 0.14, 1.0)]) {
      final at = Offset(size.width - h * x, h * top);
      final r = h * 0.17 * scale;
      final cup = Path()
        ..moveTo(at.dx - r, at.dy)
        ..lineTo(at.dx - r * 0.45, at.dy + r * 0.62)
        ..lineTo(at.dx, at.dy - r * 0.15)
        ..lineTo(at.dx + r * 0.45, at.dy + r * 0.62)
        ..lineTo(at.dx + r, at.dy)
        ..cubicTo(at.dx + r * 1.35, at.dy + r * 1.5, at.dx + r * 0.7, at.dy + r * 2.1, at.dx, at.dy + r * 2.1)
        ..cubicTo(at.dx - r * 0.7, at.dy + r * 2.1, at.dx - r * 1.35, at.dy + r * 1.5, at.dx - r, at.dy)
        ..close();
      final root = Offset(at.dx, h * 1.05);
      canvas
        ..drawPath(cup, fill)
        ..drawPath(
          Path()
            ..moveTo(at.dx, at.dy + r * 2)
            ..lineTo(root.dx, root.dy),
          _wide(h * 0.035),
        );
      for (final side in const [-1.0, 1.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(root.dx, root.dy)
            ..quadraticBezierTo(at.dx + side * r * 0.4, h * 0.86, at.dx + side * r * 1.5, h * (0.62 + top * 0.2))
            ..quadraticBezierTo(at.dx + side * r * 1.6, h * 0.95, root.dx, root.dy)
            ..close(),
          fill,
        );
      }
      canvas.drawPath(
        Path()
          ..moveTo(at.dx - r * 0.72, at.dy + r * 0.9)
          ..quadraticBezierTo(at.dx - r * 0.5, at.dy + r * 1.75, at.dx, at.dy + r * 1.78)
          ..quadraticBezierTo(at.dx + r * 0.5, at.dy + r * 1.75, at.dx + r * 0.72, at.dy + r * 0.9),
        _stitch,
      );
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) => old.background != background || old.color != color || old.depth != depth;
}
