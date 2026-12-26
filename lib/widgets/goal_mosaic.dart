import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/goal_picture.dart';
import '../theme/app_colors.dart';
import 'felt_ornament.dart';

/// The picture of a goal sewn together from triangles, like a kurak, the
/// patchwork of a Kyrgyz blanket. There are as many of them as money was put
/// aside; the rest is only chalked on the ground. New pieces drop into place.
class GoalMosaic extends StatefulWidget {
  final GoalPicture picture;

  /// From 0 to 1.
  final double progress;

  /// Makes the order of the pieces its own for every goal.
  final int seed;
  final double radius;

  const GoalMosaic({super.key, required this.picture, required this.progress, this.seed = 0, this.radius = 16});

  static const double aspectRatio = 16 / 9;

  @override
  State<GoalMosaic> createState() => _GoalMosaicState();
}

class _GoalMosaicState extends State<GoalMosaic> with SingleTickerProviderStateMixin {
  late final AnimationController _sewing = AnimationController(vsync: this, value: 1);
  late double _from = widget.progress;

  @override
  void didUpdateWidget(GoalMosaic old) {
    super.didUpdateWidget(old);
    if (old.progress == widget.progress) return;
    final added = MosaicPainter.countFor(widget.progress) - MosaicPainter.countFor(old.progress);
    _from = old.progress;
    if (added <= 0 || MediaQuery.disableAnimationsOf(context)) {
      _sewing.value = 1;
      return;
    }
    // One piece takes half a second, a whole picture no more than two.
    _sewing.duration = Duration(milliseconds: math.min(2000, 450 + added * 55));
    _sewing.forward(from: 0);
  }

  @override
  void dispose() {
    _sewing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: GoalMosaic.aspectRatio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _sewing,
            builder: (context, _) => CustomPaint(
              painter: MosaicPainter(
                picture: widget.picture,
                from: _from,
                progress: widget.progress,
                time: _sewing.value,
                seed: widget.seed,
                ground: AppColors.surface,
                chalk: AppColors.surfaceElevated,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class MosaicPainter extends CustomPainter {
  final GoalPicture picture;
  final double from;
  final double progress;

  /// How far the pieces between [from] and [progress] have dropped, from 0 to 1.
  final double time;
  final int seed;
  final Color ground;
  final Color chalk;

  const MosaicPainter({
    required this.picture,
    required this.progress,
    double? from,
    this.time = 1,
    this.seed = 0,
    required this.ground,
    required this.chalk,
  }) : from = from ?? progress;

  static const int _columns = 8;
  static const int _rows = 5;
  static const int pieces = _columns * _rows * 2;
  static const Size _size = Size(160, 90);

  /// The first som is seen, and the last piece waits for the last som.
  static int countFor(double progress) {
    if (progress <= 0) return 0;
    if (progress >= 1) return pieces;
    return (progress * pieces).floor().clamp(1, pieces - 1);
  }

  /// The places of the pieces in the order they are sewn on: at random, but
  /// rather from below.
  static List<int> orderFor(int seed) {
    final random = math.Random(seed);
    final weight = [for (var i = 0; i < pieces; i++) random.nextDouble() * 3 - (i ~/ 2 ~/ _columns) * 0.8];
    return [for (var i = 0; i < pieces; i++) i]..sort((a, b) => weight[a].compareTo(weight[b]));
  }

  static List<Offset> _corners(int piece) {
    final cell = piece ~/ 2;
    final column = cell % _columns, row = cell ~/ _columns;
    final w = _size.width / _columns, h = _size.height / _rows;
    final a = Offset(column * w, row * h);
    final b = a + Offset(w, 0), c = a + Offset(w, h), d = a + Offset(0, h);
    // The cut turns from square to square, so the triangles make diamonds.
    final isFirst = piece.isEven;
    return (column + row).isEven ? (isFirst ? [a, b, c] : [a, c, d]) : (isFirst ? [a, b, d] : [b, c, d]);
  }

  static Path _triangle(int piece) => Path()..addPolygon(_corners(piece), true);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _size.width, size.height / _size.height);
    canvas.clipRect(Offset.zero & _size);
    final isWhole = progress >= 1 && time == 1;
    if (!isWhole) {
      canvas.drawRect(Offset.zero & _size, Paint()..color = ground);
      _GoalDrawing(canvas, chalk: chalk).draw(picture);
    }

    final order = orderFor(seed);
    final now = countFor(progress);
    final before = time == 1 ? now : math.min(countFor(from), now);
    final sewn = Path();
    for (final piece in order.take(before)) {
      sewn.addPath(_triangle(piece), Offset.zero);
    }
    if (before > 0) {
      canvas.save();
      if (before < pieces) canvas.clipPath(sewn);
      _GoalDrawing(canvas).draw(picture);
      canvas.restore();
      canvas.drawPath(sewn, _seam);
    }

    // Each one starts a little later than the one before it.
    final dropping = now - before;
    for (var i = 0; i < dropping; i++) {
      final start = dropping == 1 ? 0.0 : i / (dropping - 1) * 0.7;
      final own = ((time - start) / 0.3).clamp(0.0, 1.0);
      if (own == 0) continue;
      final piece = order[before + i];
      final path = _triangle(piece);
      final down = Curves.easeInCubic.transform(own);
      final corners = _corners(piece);
      final middle = (corners[0] + corners[1] + corners[2]) / 3;
      canvas
        ..save()
        ..translate(middle.dx, middle.dy - (1 - down) * 14)
        ..rotate((1 - down) * (piece.isEven ? 0.7 : -0.7))
        ..scale(1 + (1 - down) * 0.9)
        ..translate(-middle.dx, -middle.dy)
        ..clipPath(path);
      _GoalDrawing(canvas).draw(picture);
      canvas
        ..drawPath(path, _seam)
        ..restore();
    }
  }

  static final _seam = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.35
    ..color = const Color(0x40000000);

  @override
  bool shouldRepaint(MosaicPainter old) =>
      old.picture != picture ||
      old.progress != progress ||
      old.time != time ||
      old.seed != seed ||
      old.ground != ground ||
      old.chalk != chalk;
}

/// The pictures themselves, 160 by 90, cut out of plain felt. With a [chalk]
/// every shape is only outlined in place of its colour.
class _GoalDrawing {
  final Canvas canvas;
  final Color? chalk;

  _GoalDrawing(this.canvas, {this.chalk});

  static const _cream = Color(0xFFFBF1DC);
  static const _ink = Color(0xFF26302D);
  static const _honey = Color(0xFFF0B04A);
  static const _red = Color(0xFFD9503F);

  Paint _fill(Color color) {
    final chalk = this.chalk;
    return Paint()..color = chalk ?? color;
  }

  Paint _line(double width, Color color) => _fill(color)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _ground(Color color, [Color? land]) {
    if (chalk != null) return;
    canvas.drawRect(const Rect.fromLTWH(0, 0, 160, 90), Paint()..color = color);
    if (land != null) canvas.drawRect(const Rect.fromLTWH(0, 74, 160, 16), Paint()..color = land);
  }

  void _box(double x, double y, double w, double h, double r, Color color) =>
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), _fill(color));

  void _shape(List<(double, double)> points, Color color) =>
      canvas.drawPath(Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true), _fill(color));

  void draw(GoalPicture picture) => switch (picture) {
    GoalPicture.bicycle => _bicycle(),
    GoalPicture.trip => _trip(),
    GoalPicture.phone => _phone(),
    GoalPicture.laptop => _laptop(),
    GoalPicture.car => _car(),
    GoalPicture.home => _home(),
    GoalPicture.gift => _gift(),
    GoalPicture.ornament => _ornament(),
  };

  void _bicycle() {
    _ground(const Color(0xFF2F6F6B), const Color(0xFF285D5A));
    const back = Offset(50, 58), front = Offset(110, 58), pedals = Offset(76, 58);
    const saddle = Offset(66, 32), head = Offset(100, 31);
    for (final wheel in [back, front]) {
      canvas
        ..drawCircle(wheel, 19, _line(4, _cream))
        ..drawCircle(wheel, 3, _fill(_cream));
      for (var i = 0; i < 4; i++) {
        final way = Offset.fromDirection(i * math.pi / 4 + 0.2, 17);
        canvas.drawLine(wheel - way, wheel + way, _line(0.8, _cream));
      }
    }
    final frame = _line(4.6, _red);
    canvas
      ..drawPath(
        Path()
          ..moveTo(back.dx, back.dy)
          ..lineTo(saddle.dx + 2, saddle.dy + 6)
          ..lineTo(head.dx + 1, head.dy + 5)
          ..lineTo(pedals.dx, pedals.dy)
          ..close()
          ..moveTo(pedals.dx, pedals.dy)
          ..lineTo(saddle.dx, saddle.dy),
        frame,
      )
      ..drawLine(front, head + const Offset(-2, -6), frame)
      ..drawPath(
        Path()
          ..moveTo(98, 25)
          ..quadraticBezierTo(108, 20, 112, 27),
        _line(3.6, _ink),
      )
      ..drawLine(const Offset(58, 31), const Offset(73, 31), _line(5, _ink))
      ..drawCircle(pedals, 5.5, _fill(_honey))
      ..drawLine(pedals, pedals + const Offset(5, 10), _line(2.6, _honey))
      ..drawLine(pedals + const Offset(1, 11), pedals + const Offset(9, 10), _line(3, _ink));
  }

  void _trip() {
    _ground(const Color(0xFFBFE0E8), const Color(0xFF3F8FA6));
    canvas.drawCircle(const Offset(122, 22), 10, _fill(_honey));
    _shape([(0, 74), (38, 24), (62, 56), (78, 38), (106, 74)], const Color(0xFF5F8F9E));
    _shape([(38, 24), (26, 40), (34, 37), (40, 43), (50, 40)], _cream);
    _shape([(78, 38), (70, 47), (77, 46), (82, 50), (87, 49)], _cream);
    _shape([(70, 74), (112, 42), (160, 74)], const Color(0xFF7FB08A));
    // The suitcase stands on the shore
    canvas.drawPath(
      Path()
        ..moveTo(98, 40)
        ..lineTo(98, 32)
        ..lineTo(118, 32)
        ..lineTo(118, 40),
      _line(3.4, _ink),
    );
    _box(82, 40, 52, 38, 6, _red);
    for (final x in [93.0, 120.0]) {
      _box(x, 40, 4, 38, 0, _honey);
    }
    _box(103, 55, 10, 7, 2, _cream);
    canvas
      ..drawCircle(const Offset(92, 80), 3, _fill(_ink))
      ..drawCircle(const Offset(124, 80), 3, _fill(_ink));
  }

  void _phone() {
    _ground(const Color(0xFF8A3B4C));
    canvas
      ..save()
      ..translate(80, 46)
      ..rotate(0.14);
    _box(-21, -40, 42, 80, 8, _ink);
    _box(-18, -36, 36, 72, 5, _cream);
    _box(-6, -34, 12, 3.4, 1.7, _ink);
    canvas.drawCircle(const Offset(0, -12), 9, _fill(_honey));
    _box(-12, 4, 24, 4, 2, const Color(0xFF8A3B4C));
    _box(-12, 12, 15, 4, 2, const Color(0xFFD7A9A9));
    _box(-12, 22, 24, 9, 4.5, const Color(0xFF3E7C52));
    canvas.restore();
    for (final (x, y, r) in [(24.0, 24.0, 6.0), (36.0, 66.0, 4.0), (130.0, 22.0, 4.0), (138.0, 62.0, 7.0)]) {
      canvas.drawCircle(Offset(x, y), r, _fill(_honey));
    }
  }

  void _laptop() {
    _ground(const Color(0xFF454A80), const Color(0xFF393E6C));
    _box(42, 16, 76, 50, 5, _ink);
    _box(46, 20, 68, 42, 2, const Color(0xFFBFE0E8));
    _shape([(46, 62), (66, 38), (80, 52), (92, 42), (114, 62)], const Color(0xFF5F8F9E));
    canvas.drawCircle(const Offset(98, 30), 5, _fill(_honey));
    _shape([(42, 66), (118, 66), (130, 77), (30, 77)], _cream);
    _box(68, 69, 24, 4, 1, const Color(0xFFD9CDB4));
  }

  void _car() {
    _ground(const Color(0xFFE9B872), const Color(0xFF8C6A45));
    canvas.drawPath(
      Path()
        ..moveTo(18, 70)
        ..lineTo(18, 54)
        ..quadraticBezierTo(19, 48, 28, 47)
        ..lineTo(44, 45)
        ..cubicTo(52, 28, 58, 26, 70, 26)
        ..lineTo(92, 26)
        ..cubicTo(104, 26, 108, 36, 116, 45)
        ..lineTo(134, 48)
        ..quadraticBezierTo(143, 50, 143, 58)
        ..lineTo(143, 70)
        ..close(),
      _fill(_red),
    );
    _shape([(53, 45), (60, 32), (76, 32), (76, 45)], const Color(0xFFD8EEF2));
    _shape([(81, 45), (81, 32), (94, 32), (105, 45)], const Color(0xFFD8EEF2));
    _box(84, 50, 9, 3, 1.5, _ink);
    _box(136, 53, 7, 6, 2, _honey);
    _box(18, 53, 5, 6, 2, _cream);
    for (final x in [46.0, 115.0]) {
      canvas
        ..drawCircle(Offset(x, 70), 12, _fill(_ink))
        ..drawCircle(Offset(x, 70), 5, _fill(_cream));
    }
  }

  void _home() {
    _ground(const Color(0xFFCFE6D2), const Color(0xFF6FA57C));
    canvas.drawCircle(const Offset(24, 20), 8, _fill(_honey));
    _box(96, 22, 9, 18, 0, const Color(0xFF9B5B45));
    _box(48, 42, 64, 36, 0, _cream);
    _shape([(40, 45), (80, 14), (120, 45)], _red);
    canvas.drawCircle(const Offset(80, 34), 5, _fill(_cream));
    _box(72, 54, 16, 24, 1, const Color(0xFF9B5B45));
    canvas.drawCircle(const Offset(84, 67), 1.3, _fill(_honey));
    for (final x in [54.0, 94.0]) {
      _box(x, 52, 12, 12, 1, const Color(0xFF5F8F9E));
      if (chalk == null) {
        canvas
          ..drawLine(Offset(x + 6, 52), Offset(x + 6, 64), _line(1.2, _cream))
          ..drawLine(Offset(x, 58), Offset(x + 12, 58), _line(1.2, _cream));
      }
    }
    _box(132, 58, 4, 20, 0, const Color(0xFF9B5B45));
    canvas.drawOval(const Rect.fromLTWH(121, 30, 26, 34), _fill(const Color(0xFF3E7C52)));
  }

  void _gift() {
    _ground(const Color(0xFF7A3F73), const Color(0xFF68345F));
    _box(48, 42, 64, 38, 2, _cream);
    _box(43, 32, 74, 13, 2, _honey);
    _box(74, 32, 12, 48, 0, _red);
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(80, 32)
        ..scale(side, 1)
        ..drawPath(
          spiralPath(
            center: const Offset(13, -11),
            radius: 6,
            turns: 1.1,
            from: Path()
              ..moveTo(0, 0)
              ..quadraticBezierTo(2, -9, 7, -11),
          ),
          _line(4, _red),
        )
        ..restore();
    }
    for (final (x, y) in [(22.0, 22.0), (34.0, 50.0), (130.0, 18.0), (138.0, 46.0)]) {
      _shape([(x, y - 5), (x + 5, y), (x, y + 5), (x - 5, y)], _honey);
    }
  }

  /// The horns of a shyrdak: a cross of four pairs in a diamond.
  void _ornament() {
    _ground(const Color(0xFFA8322E));
    _shape([(80, -6), (148, 45), (80, 96), (12, 45)], _cream);
    _shape([(80, 6), (132, 45), (80, 84), (28, 45)], const Color(0xFFA8322E));
    for (var i = 0; i < 4; i++) {
      canvas
        ..save()
        ..translate(80, 45)
        ..scale(1.28, 1)
        ..rotate(i * math.pi / 2);
      for (final side in const [-1.0, 1.0]) {
        canvas
          ..save()
          ..scale(side, 1)
          ..drawPath(
            spiralPath(
              center: const Offset(9, -19),
              radius: 7,
              turns: 1.15,
              from: Path()
                ..moveTo(0, 0)
                ..quadraticBezierTo(0, -10, 2, -19),
            ),
            _line(2.8, _cream),
          )
          ..restore();
      }
      canvas.restore();
    }
    for (final (x, y) in [(14.0, 12.0), (146.0, 12.0), (14.0, 78.0), (146.0, 78.0)]) {
      _shape([(x, y - 9), (x + 11, y), (x, y + 9), (x - 11, y)], _honey);
    }
  }
}
