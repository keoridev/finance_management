import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../l10n/tr.dart';
import '../models/holiday.dart';
import '../models/scene_moment.dart';
import 'felt_ornament.dart';
import 'holiday_garland.dart';

/// The land behind the capybara.
enum Scenery {
  mountains('Горы'),
  lake('Иссык-Куль'),
  gorge('Ала-Арча'),
  highLake('Сон-Куль'),
  pasture('Жайлоо'),

  /// The mountains at night, whatever the clock says.
  night('Ночь');

  final String _title;
  String get title => tr(_title);
  const Scenery(this._title);

  Color get _sky => switch (this) {
    mountains || night => const Color(0xFFCFE6EC),
    lake => const Color(0xFFC9E8F3),
    gorge => const Color(0xFFD3E8EA),
    highLake => const Color(0xFFC3DCF3),
    pasture => const Color(0xFFDDEBD0),
  };

  /// What the capybara stands on.
  Color get _land => switch (this) {
    mountains || night => const Color(0xFF6FA57C),
    lake => const Color(0xFFE8BE7F),
    gorge => const Color(0xFF5E9270),
    highLake => const Color(0xFF8ABF72),
    pasture => const Color(0xFF7DB56F),
  };

  DayLight lightAt(SceneMoment moment) => this == night ? DayLight.night : moment.light;

  /// Text and icons over the sky.
  Color inkAt(SceneMoment moment) =>
      lightAt(moment) == DayLight.night ? const Color(0xFFF3F5F4) : const Color(0xFF1A1F1D);
}

/// Cut out of flat pieces, like felt laid on felt. The sky and the land do not
/// change from frame to frame; only the clouds and the flakes do.
class SceneryView extends StatefulWidget {
  final Scenery scene;

  /// Where the land begins, from the top.
  final double horizon;

  /// Snow for New Year, tulips for Nooruz.
  final Holiday? holiday;
  final SceneMoment moment;

  /// Clouds float and snow falls.
  final bool isMoving;

  const SceneryView({
    super.key,
    required this.scene,
    this.horizon = 0.8,
    this.holiday,
    this.moment = SceneMoment.still,
    this.isMoving = false,
  });

  @override
  State<SceneryView> createState() => _SceneryViewState();
}

class _SceneryViewState extends State<SceneryView> with SingleTickerProviderStateMixin {
  /// Seconds of the movement.
  final ValueNotifier<double> _time = ValueNotifier(0);
  double _before = 0;
  late final Ticker _ticker = createTicker(
    (elapsed) => _time.value = _before + elapsed.inMicroseconds / Duration.microsecondsPerSecond,
  );

  void _check() {
    final isMoving = widget.isMoving && !MediaQuery.disableAnimationsOf(context);
    if (isMoving == _ticker.isActive) return;
    if (isMoving) {
      _before = _time.value;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _check();
  }

  @override
  void didUpdateWidget(SceneryView old) {
    super.didUpdateWidget(old);
    _check();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = widget.scene.lightAt(widget.moment);
    final hasSnow = widget.holiday == Holiday.newYear || widget.moment.isWinter;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(painter: _SkyPainter(widget.scene, light, widget.moment.way, widget.horizon)),
          ),
          if (widget.isMoving) CustomPaint(painter: _CloudsPainter(_time, light, widget.horizon)),
          RepaintBoundary(
            child: CustomPaint(
              painter: _LandPainter(
                widget.scene,
                light,
                widget.horizon,
                hasSnow: hasSnow,
                hasTulips: widget.holiday == Holiday.nooruz,
              ),
            ),
          ),
          if (hasSnow) CustomPaint(painter: _FlakesPainter(_time, light, widget.horizon)),
        ],
      ),
    );
  }
}

Color _snowIn(DayLight light) => light == DayLight.night ? const Color(0xFFD5DEEF) : const Color(0xFFFFFFFF);

/// Snow on the ground in front. Never quite white: the pattern of the page
/// lies on it and would not be seen on a white ground.
Color _driftIn(DayLight light) => switch (light) {
  DayLight.dawn => const Color(0xFFDFE3F0),
  DayLight.day => const Color(0xFFD9E8F0),
  DayLight.dusk => const Color(0xFFE6DFE6),
  DayLight.night => _snowIn(light),
};

class _SkyPainter extends CustomPainter {
  final Scenery scene;
  final DayLight light;
  final double way;
  final double horizon;

  const _SkyPainter(this.scene, this.light, this.way, this.horizon);

  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.height * horizon;
    final (sky, layers) = switch (light) {
      DayLight.dawn => (const Color(0xFFEFD5DE), const [Color(0xFFF8DDD0), Color(0xFFFBE8C6)]),
      DayLight.day => (scene._sky, const <Color>[]),
      DayLight.dusk => (const Color(0xFFF9DDB4), const [Color(0xFFF7C79B), Color(0xFFF2AC8A)]),
      DayLight.night => (const Color(0xFF1F2A44), const <Color>[]),
    };
    canvas.drawRect(Offset.zero & size, Paint()..color = sky);

    // It goes along an arc, but not lower than the peaks.
    final at = Offset(
      size.width * (0.08 + 0.84 * way),
      ground - size.height * (0.32 + 0.24 * math.sin(math.pi * way)),
    );
    if (light == DayLight.night) {
      _stars(canvas, size, ground, at);
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: at, radius: 21)),
          Path()..addOval(Rect.fromCircle(center: at + const Offset(10, -6), radius: 18)),
        ),
        Paint()..color = _star,
      );
      return;
    }
    for (final (i, color) in layers.indexed) {
      _layer(canvas, size, ground - size.height * (0.36 - 0.14 * i), i.isEven, color);
    }
    canvas.drawCircle(
      at,
      22,
      Paint()
        ..color = switch (light) {
          DayLight.dawn => const Color(0xFFF3A98C),
          DayLight.dusk => const Color(0xFFEC7A68),
          _ => const Color(0xFFF6D27A),
        },
    );
  }

  static const Color _star = Color(0xFFF3E6C0);

  void _stars(Canvas canvas, Size size, double ground, Offset moon) {
    final star = Paint()..color = _star;
    final random = math.Random(7);
    for (var i = 0; i < 34; i++) {
      final at = Offset(random.nextDouble() * size.width, random.nextDouble() * ground * 0.75);
      final radius = 0.8 + random.nextDouble() * 1.3;
      if ((at - moon).distance > 28) canvas.drawCircle(at, radius, star);
    }
  }

  /// A wavy strip of the sky, down to the ground.
  void _layer(Canvas canvas, Size size, double top, bool isUp, Color color) {
    final path = Path()..moveTo(0, top);
    final step = size.width / 3;
    for (var i = 0; i < 3; i++) {
      path.relativeQuadraticBezierTo(step / 2, (i.isEven == isUp) ? -11 : 11, step, 0);
    }
    canvas.drawPath(
      path
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.scene != scene || old.light != light || old.way != way || old.horizon != horizon;
}

class _CloudsPainter extends CustomPainter {
  final ValueListenable<double> time;
  final DayLight light;
  final double horizon;

  _CloudsPainter(this.time, this.light, this.horizon) : super(repaint: time);

  /// Where it is at first, how high, how wide, and the seconds to cross.
  static const _clouds = [(0.16, 0.30, 74.0, 95.0), (0.52, 0.45, 54.0, 125.0), (0.86, 0.36, 92.0, 75.0)];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = switch (light) {
        DayLight.dawn => const Color(0xFFFDF3EE),
        DayLight.day => const Color(0xFFFFFFFF),
        DayLight.dusk => const Color(0xFFFDEBD9),
        DayLight.night => const Color(0xFF34425F),
      };
    for (final (from, height, width, seconds) in _clouds) {
      final way = (from + time.value / seconds) % 1.0;
      final left = way * (size.width + width) - width;
      final bottom = size.height * horizon * height;
      canvas.drawPath(_cloud(left, bottom, width), paint);
    }
  }

  static Path _cloud(double left, double bottom, double w) {
    final h = w * 0.34;
    return Path()
      ..moveTo(left + w * 0.12, bottom)
      ..cubicTo(left - w * 0.05, bottom, left, bottom - h * 0.62, left + w * 0.2, bottom - h * 0.5)
      ..cubicTo(left + w * 0.24, bottom - h * 1.15, left + w * 0.56, bottom - h * 1.25, left + w * 0.62, bottom - h * 0.66)
      ..cubicTo(left + w * 0.76, bottom - h * 0.92, left + w * 0.92, bottom - h * 0.66, left + w * 0.86, bottom - h * 0.36)
      ..cubicTo(left + w * 1.04, bottom - h * 0.34, left + w * 1.02, bottom, left + w * 0.88, bottom)
      ..close();
  }

  @override
  bool shouldRepaint(_CloudsPainter old) => old.light != light || old.horizon != horizon;
}

class _FlakesPainter extends CustomPainter {
  final ValueListenable<double> time;
  final DayLight light;
  final double horizon;

  _FlakesPainter(this.time, this.light, this.horizon) : super(repaint: time);

  static final List<({double x, double y, double radius, double speed})> _flakes = () {
    final random = math.Random(12);
    return [
      for (var i = 0; i < 46; i++)
        (
          x: random.nextDouble(),
          y: random.nextDouble(),
          radius: 1.2 + random.nextDouble() * 2,
          speed: 9 + random.nextDouble() * 9,
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final ground = size.height * horizon;
    final paint = Paint()..color = _snowIn(light);
    for (final (i, f) in _flakes.indexed) {
      final y = (f.y * ground + time.value * f.speed) % ground;
      final sway = math.sin(time.value * 0.7 + i) * 5;
      canvas.drawCircle(Offset(f.x * size.width + sway, y), f.radius, paint);
    }
  }

  @override
  bool shouldRepaint(_FlakesPainter old) => old.light != light || old.horizon != horizon;
}

class _LandPainter extends CustomPainter {
  final Scenery scene;
  final DayLight light;
  final double horizon;
  final bool hasSnow;
  final bool hasTulips;

  const _LandPainter(this.scene, this.light, this.horizon, {required this.hasSnow, required this.hasTulips});

  /// The colour of a piece in this light.
  Color _lit(Color color, {bool isBright = false}) => switch (light) {
    DayLight.dawn => Color.lerp(color, const Color(0xFFEFA9A6), 0.2)!,
    DayLight.day => color,
    DayLight.dusk => Color.lerp(color, const Color(0xFFD9785F), 0.24)!,
    DayLight.night => Color.lerp(color, const Color(0xFF17233F), isBright ? 0.42 : 0.7)!,
  };

  Paint _fill(Color color, {bool isBright = false}) => Paint()..color = _lit(color, isBright: isBright);

  /// Grass, or the snow on it.
  Paint _grass(Color color, [double snow = 0.72]) =>
      _fill(hasSnow ? Color.lerp(color, const Color(0xFFF2F8FB), snow)! : color, isBright: hasSnow);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ground = size.height * horizon;
    final land = _grass(scene._land);
    switch (scene) {
      case Scenery.mountains || Scenery.night:
        _ridge(canvas, size, ground, const Color(0xFF9DBFCB), 0.62, 0);
        _ridge(canvas, size, ground, const Color(0xFF6E9AAA), 0.44, 0.13);
        _hill(canvas, size, ground, const Color(0xFF8BBF95), 0.13, 0.3);
        _ground(canvas, size, ground, land);
      case Scenery.lake:
        _ridge(canvas, size, ground - size.height * 0.16, const Color(0xFFA5B9D2), 0.36, 0.06);
        _water(canvas, Rect.fromLTRB(0, ground - size.height * 0.17, size.width, ground + 1), const Color(0xFF5FB3C6));
        _ground(canvas, size, ground, land);
      case Scenery.gorge:
        _ridge(canvas, size, ground, const Color(0xFFA6C2CC), 0.62, -0.02);
        _slope(canvas, size, ground, const Color(0xFF7FAE95), 0.5, 0.44, isLeft: true);
        _slope(canvas, size, ground, const Color(0xFF6D9F87), 0.42, 0.5, isLeft: false);
        _ground(canvas, size, ground, land);
        _river(canvas, size, ground);
        for (final (x, y, h) in _firs) {
          _fir(canvas, Offset(size.width * x, ground + size.height * y), size.height * h);
        }
      case Scenery.highLake:
        _ridge(canvas, size, ground - size.height * 0.2, const Color(0xFF93AACB), 0.24, 0.05);
        _hill(canvas, size, ground - size.height * 0.17, const Color(0xFFA9CB93), 0.07, 0.65);
        _water(canvas, Rect.fromLTRB(0, ground - size.height * 0.19, size.width, ground - size.height * 0.03), const Color(0xFF4E93CE));
        _hill(canvas, size, ground, const Color(0xFF9CCB80), 0.05, 0.2);
        _ground(canvas, size, ground, land);
        if (hasSnow) _drifts(canvas, size, ground);
        _yurt(canvas, Offset(size.width * 0.13, ground + size.height * 0.02), size.height * 0.2);
        _yurt(canvas, Offset(size.width * 0.87, ground + size.height * 0.05), size.height * 0.27);
      case Scenery.pasture:
        _ridge(canvas, size, ground, const Color(0xFFA9C7BE), 0.46, 0.2);
        _hill(canvas, size, ground, const Color(0xFFA6CF93), 0.2, 0.7);
        _yurt(canvas, Offset(size.width * 0.17, ground - size.height * 0.04), size.height * 0.27);
        _ground(canvas, size, ground, land);
    }
    // By the high lake the yurts stand on it.
    if (hasSnow && scene != Scenery.highLake) _drifts(canvas, size, ground);
    if (hasTulips) _tulips(canvas, size, ground);
  }

  void _ground(Canvas canvas, Size size, double ground, Paint paint) =>
      canvas.drawRect(Rect.fromLTRB(0, ground, size.width, size.height), paint);

  void _water(Canvas canvas, Rect water, Color color) {
    canvas.drawRect(water, _fill(color));
    final wave = _fill(const Color(0xFFC4E5EA), isBright: true)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final (x, y, w) in const [(0.06, 0.3, 0.2), (0.34, 0.6, 0.13), (0.72, 0.25, 0.2), (0.86, 0.65, 0.1), (0.16, 0.8, 0.1)]) {
      canvas.drawLine(
        Offset(water.left + water.width * x, water.top + water.height * y),
        Offset(water.left + water.width * (x + w), water.top + water.height * y),
        wave,
      );
    }
  }

  /// A side of the gorge, from the edge of the picture down to [to].
  void _slope(Canvas canvas, Size size, double ground, Color color, double height, double to, {required bool isLeft}) {
    double x(double part) => size.width * (isLeft ? part : 1 - part);
    final h = size.height * height;
    canvas.drawPath(
      Path()
        ..moveTo(x(0), ground)
        ..lineTo(x(0), ground - h)
        ..lineTo(x(to * 0.22), ground - h * 0.78)
        ..lineTo(x(to * 0.4), ground - h * 0.66)
        ..lineTo(x(to * 0.72), ground - h * 0.22)
        ..lineTo(x(to), ground)
        ..close(),
      _grass(color, 0.45),
    );
  }

  /// Comes out between the slopes and runs away to the right.
  void _river(Canvas canvas, Size size, double ground) {
    final h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(size.width * 0.46, ground - h * 0.02)
        ..cubicTo(size.width * 0.56, ground + h * 0.02, size.width * 0.66, ground + h * 0.02, size.width * 0.72, h)
        ..lineTo(size.width * 0.9, h)
        ..cubicTo(size.width * 0.78, ground + h * 0.02, size.width * 0.6, ground - h * 0.01, size.width * 0.5, ground - h * 0.02)
        ..close(),
      _fill(const Color(0xFF9BD0DA), isBright: true),
    );
  }

  /// The far ones first. The middle is left for the capybara.
  static const _firs = [
    (0.23, -0.16, 0.13), (0.31, -0.07, 0.12), (0.78, -0.13, 0.13), (0.7, -0.05, 0.11), //
    (0.13, -0.08, 0.2), (0.89, -0.06, 0.21), (0.04, 0.03, 0.3), (0.21, 0.03, 0.22), (0.98, 0.04, 0.32),
  ];

  /// The spruce of Tien Shan: narrow, to the very ground.
  void _fir(Canvas canvas, Offset foot, double h) {
    canvas.drawRect(
      Rect.fromLTRB(foot.dx - h * 0.03, foot.dy - h * 0.1, foot.dx + h * 0.03, foot.dy),
      _fill(const Color(0xFF7A5237)),
    );
    final green = _fill(const Color(0xFF3E7A5E));
    for (final (top, bottom, half) in const [(0.45, 0.07, 0.2), (0.72, 0.3, 0.155), (1.0, 0.55, 0.11)]) {
      canvas.drawPath(
        Path()
          ..moveTo(foot.dx, foot.dy - h * top)
          ..lineTo(foot.dx + h * half, foot.dy - h * bottom)
          ..lineTo(foot.dx - h * half, foot.dy - h * bottom)
          ..close(),
        green,
      );
      if (!hasSnow) continue;
      canvas.drawPath(
        Path()
          ..moveTo(foot.dx, foot.dy - h * top)
          ..lineTo(foot.dx + h * half * 0.45, foot.dy - h * (top - (top - bottom) * 0.45))
          ..lineTo(foot.dx, foot.dy - h * (top - (top - bottom) * 0.32))
          ..lineTo(foot.dx - h * half * 0.45, foot.dy - h * (top - (top - bottom) * 0.45))
          ..close(),
        Paint()..color = _driftIn(light),
      );
    }
  }

  void _drifts(Canvas canvas, Size size, double ground) {
    final drift = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, ground);
    const waves = 5;
    final step = size.width / waves;
    for (var i = 0; i < waves; i++) {
      drift.relativeQuadraticBezierTo(step / 2, i.isEven ? -9 : 5, step, 0);
    }
    canvas.drawPath(
      drift
        ..lineTo(size.width, size.height)
        ..close(),
      Paint()..color = _driftIn(light),
    );
  }

  /// On both sides, not in front of the capybara.
  void _tulips(Canvas canvas, Size size, double ground) {
    final random = math.Random(3);
    for (var i = 0; i < 14; i++) {
      final side = i.isEven ? random.nextDouble() * 0.27 : 0.73 + random.nextDouble() * 0.27;
      paintTulip(
        canvas,
        Offset(size.width * side, ground + (size.height - ground) * (0.1 + 0.5 * i / 14)),
        size.height * (0.13 + random.nextDouble() * 0.05),
        tulipColors[random.nextInt(3)],
        lean: (random.nextDouble() - 0.5) * 0.2,
      );
    }
  }

  /// Peaks with snow on them; [shift] makes the second row differ.
  void _ridge(Canvas canvas, Size size, double ground, Color rock, double height, double shift) {
    const peaks = [(0.02, 0.62), (0.27, 0.86), (0.52, 0.66), (0.76, 1.0), (1.02, 0.7)];
    final h = size.height * height;
    for (final (x, tall) in peaks) {
      final top = Offset(size.width * (x + shift), ground - h * tall);
      final half = h * tall * 0.95;
      canvas.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..lineTo(top.dx + half, ground)
          ..lineTo(top.dx - half, ground)
          ..close(),
        _fill(rock),
      );
      final cap = h * tall * 0.27;
      final w = cap * 0.95;
      canvas.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..lineTo(top.dx + w, top.dy + cap)
          ..lineTo(top.dx + w * 0.45, top.dy + cap * 0.72)
          ..lineTo(top.dx + w * 0.1, top.dy + cap * 1.12)
          ..lineTo(top.dx - w * 0.4, top.dy + cap * 0.76)
          ..lineTo(top.dx - w, top.dy + cap)
          ..close(),
        _fill(const Color(0xFFF6FBFC), isBright: true),
      );
    }
  }

  void _hill(Canvas canvas, Size size, double ground, Color color, double height, double at) {
    final h = size.height * height;
    canvas.drawPath(
      Path()
        ..moveTo(0, ground)
        ..lineTo(0, ground - h * 0.4)
        ..quadraticBezierTo(size.width * at, ground - h * 1.7, size.width, ground - h * 0.3)
        ..lineTo(size.width, ground)
        ..close(),
      _grass(color),
    );
  }

  void _yurt(Canvas canvas, Offset base, double h) {
    final w = h * 0.78;
    final wall = base.dy - h * 0.48;
    final felt = _fill(const Color(0xFFFBF7EE), isBright: true);
    final wood = _fill(const Color(0xFF8A5632));
    // At night there is a fire inside.
    final door = light == DayLight.night ? (Paint()..color = const Color(0xFFF0B04A)) : wood;
    final red = _fill(const Color(0xFFC03A28), isBright: true);
    canvas
      ..drawPath(
        Path()
          ..moveTo(base.dx - w, wall)
          ..quadraticBezierTo(base.dx - w * 0.6, base.dy - h * 0.86, base.dx - w * 0.2, base.dy - h * 0.95)
          ..lineTo(base.dx + w * 0.2, base.dy - h * 0.95)
          ..quadraticBezierTo(base.dx + w * 0.6, base.dy - h * 0.86, base.dx + w, wall)
          ..close(),
        felt,
      )
      ..drawRect(Rect.fromLTRB(base.dx - w * 0.96, wall, base.dx + w * 0.96, base.dy), felt)
      ..drawRect(Rect.fromLTRB(base.dx - w * 0.22, base.dy - h * 0.98, base.dx + w * 0.22, base.dy - h * 0.92), wood)
      ..drawRect(Rect.fromLTRB(base.dx - w * 0.98, wall - 1.5, base.dx + w * 0.98, wall + h * 0.09), red)
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(base.dx - w * 0.2, base.dy - h * 0.34, base.dx + w * 0.2, base.dy),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        door,
      );
    final curl = Paint()
      ..color = red.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = h * 0.03
      ..strokeCap = StrokeCap.round;
    for (final x in const [-0.58, 0.58]) {
      canvas.drawPath(
        spiralPath(center: Offset(base.dx + w * x, base.dy - h * 0.19), radius: h * 0.09, turns: 1.2),
        curl,
      );
    }
  }

  @override
  bool shouldRepaint(_LandPainter old) =>
      old.scene != scene ||
      old.light != light ||
      old.horizon != horizon ||
      old.hasSnow != hasSnow ||
      old.hasTulips != hasTulips;
}
