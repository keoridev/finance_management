import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'felt_ornament.dart';
import '../l10n/tr.dart';

enum CapybaraFace { calm, happy, surprised, sad, asleep }

/// What the capybara can wear.
enum CapybaraItem {
  mandarin('Мандарин', isOnHead: true),
  kalpak('Калпак', isOnHead: true),
  glasses('Очки'),
  scarf('Шарф'),
  tebetey('Тебетей', isOnHead: true, isEarned: true),
  chapan('Чапан', isEarned: true);

  /// Without extra spending, for the tebetey.
  static const int tebeteyDays = 30;

  final String _title;
  final bool isOnHead;

  /// Given for something, unlike the rest.
  final bool isEarned;
  String get title => tr(_title);
  const CapybaraItem(this._title, {this.isOnHead = false, this.isEarned = false});
}

/// The colour of the coat: the coat itself, its shade, the leg, and the ear
/// with the muzzle.
enum CapybaraFur {
  brown('Рыжая', Color(0xFFC9874A), Color(0xFFB57640), Color(0xFFA96C39), Color(0xFF8A5632)),
  chocolate('Шоколадная', Color(0xFF8A5A41), Color(0xFF774B35), Color(0xFF6C432F), Color(0xFF4E3024)),
  cream('Сливочная', Color(0xFFF0D5A8), Color(0xFFE2C08B), Color(0xFFD7B27B), Color(0xFFA97B4F)),
  silver('Серебристая', Color(0xFFAEB6BC), Color(0xFF9AA3AA), Color(0xFF8E979F), Color(0xFF646D75)),
  snow('Белая', Color(0xFFF4F1EA), Color(0xFFDFDBD2), Color(0xFFD3CEC4), Color(0xFFB79A88)),
  pink('Розовая', Color(0xFFF3A9B8), Color(0xFFE792A4), Color(0xFFDD8597), Color(0xFFB65F74));

  final String _title;
  String get title => tr(_title);
  final Color coat;
  final Color shade;
  final Color leg;
  final Color dark;
  const CapybaraFur(this._title, this.coat, this.shade, this.leg, this.dark);

  /// Set by AppearanceSettings.
  static CapybaraFur current = brown;
}

/// The capybara, cut out of flat pieces like felt appliqué, with a ram's-horn
/// curl on its haunch. The Android icon and widgets use the same drawing
/// (res/drawable/ic_capybara.xml).
class Capybara extends StatelessWidget {
  final double size;
  final CapybaraFace face;

  /// 1 while blinking.
  final double blink;

  /// Vertical squash, 0 for none.
  final double squash;

  /// How far above the head the mandarin is, in the units of a 120-wide
  /// drawing; null for none.
  final double? mandarinHeight;

  /// Where the mandarin has rolled from its place on the head, and how far it
  /// has turned.
  final Offset mandarinShift;
  final double mandarinTurn;

  /// How much of the curl is drawn, from 0 to 1.
  final double curl;

  /// The size of the bubble at the nose of a sleeping one, from 0 to 1.
  final double bubble;

  /// Besides the mandarin, which has its own height.
  final Set<CapybaraItem> clothes;

  /// Null: the one the person has chosen.
  final CapybaraFur? fur;

  const Capybara({
    super.key,
    required this.size,
    this.face = CapybaraFace.calm,
    this.blink = 0,
    this.squash = 0,
    this.mandarinHeight = 0,
    this.mandarinShift = Offset.zero,
    this.mandarinTurn = 0,
    this.curl = 1,
    this.bubble = 0,
    this.clothes = const {},
    this.fur,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('Капибара'),
      image: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: _CapybaraPainter(
          face: face,
          blink: blink,
          squash: squash,
          mandarinHeight: mandarinHeight,
          mandarinShift: mandarinShift,
          mandarinTurn: mandarinTurn,
          curl: curl,
          bubble: bubble,
          clothes: clothes,
          fur: fur ?? CapybaraFur.current,
        ),
      ),
    );
  }
}

class _CapybaraPainter extends CustomPainter {
  final CapybaraFace face;
  final double blink;
  final double squash;
  final double? mandarinHeight;
  final Offset mandarinShift;
  final double mandarinTurn;
  final double curl;
  final double bubble;
  final Set<CapybaraItem> clothes;
  final CapybaraFur fur;

  const _CapybaraPainter({
    required this.face,
    required this.blink,
    required this.squash,
    required this.mandarinHeight,
    required this.mandarinShift,
    required this.mandarinTurn,
    required this.curl,
    required this.bubble,
    required this.clothes,
    required this.fur,
  });

  static const _mandarinColor = Color(0xFFF47A2A);

  static const double _ground = 104;

  static final _ear = Path()
    ..moveTo(62, 30)
    ..cubicTo(56, 25, 57, 16, 64, 15)
    ..cubicTo(71, 15, 74, 22, 71, 28)
    ..close();

  static final _fur = Path()
    ..moveTo(20, 104)
    ..cubicTo(9, 88, 10, 62, 28, 51)
    ..cubicTo(38, 45, 50, 46, 58, 41)
    ..cubicTo(62, 38, 62, 33, 66, 28)
    ..cubicTo(71, 22, 80, 21, 89, 23)
    ..lineTo(101, 26)
    ..cubicTo(109, 28, 112, 34, 111, 42)
    ..cubicTo(110, 52, 104, 57, 95, 58)
    ..cubicTo(90, 59, 89, 62, 89, 68)
    ..lineTo(89, 100)
    ..cubicTo(89, 103, 87, 104, 85, 104)
    ..close();

  static final _haunch = Path()
    ..moveTo(20, 104)
    ..cubicTo(14, 86, 26, 70, 42, 72)
    ..cubicTo(56, 74, 60, 90, 52, 104)
    ..close();

  static final _leg = Path()
    ..moveTo(69, 86)
    ..cubicTo(69, 80, 73, 77, 79, 77)
    ..cubicTo(84, 77, 89, 79, 89, 84)
    ..lineTo(89, 100)
    ..cubicTo(89, 103, 87, 104, 85, 104)
    ..lineTo(72, 104)
    ..cubicTo(69, 104, 68, 102, 68.4, 99)
    ..close();

  static final _muzzle = Path()
    ..moveTo(101, 26)
    ..cubicTo(109, 28, 112, 34, 111, 42)
    ..cubicTo(110, 52, 104, 57, 95, 58)
    ..cubicTo(93, 58.4, 91.6, 59, 90.8, 60)
    ..cubicTo(95, 50, 93, 36, 101, 26)
    ..close();

  static final _leaf = Path()
    ..moveTo(81, 5)
    ..cubicTo(84, -1, 91, -1, 94, 2)
    ..cubicTo(91, 7, 86, 8, 81, 5)
    ..close();

  static final _curl = spiralPath(
    center: const Offset(38, 88),
    radius: 8.5,
    turns: 1.3,
    startAngle: math.pi * 0.75,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 120);
    canvas.save();
    // Squash towards the ground, keeping the volume
    canvas.translate(60, _ground);
    canvas.scale(1 + squash * 0.6, 1 - squash);
    canvas.translate(-60, -_ground);

    final fill = Paint();
    canvas.drawPath(_ear, fill..color = fur.dark);
    canvas.drawPath(_fur, fill..color = fur.coat);
    canvas.drawPath(_haunch, fill..color = fur.shade);
    if (curl > 0) {
      final metric = _curl.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * curl),
        _stroke(2.6, AppColors.primary),
      );
    }
    canvas.drawPath(_leg, fill..color = fur.leg);
    if (clothes.contains(CapybaraItem.chapan)) _paintChapan(canvas);
    canvas.drawPath(_muzzle, fill..color = fur.dark);
    canvas.drawLine(
      const Offset(104.5, 33),
      const Offset(106.5, 35.5),
      _stroke(2.6, AppColors.onHoney),
    );
    if (clothes.contains(CapybaraItem.scarf)) _paintScarf(canvas);
    _paintMouth(canvas);
    _paintEye(canvas);
    if (clothes.contains(CapybaraItem.glasses)) _paintGlasses(canvas);
    if (clothes.contains(CapybaraItem.kalpak)) _paintKalpak(canvas);
    if (clothes.contains(CapybaraItem.tebetey)) _paintTebetey(canvas);

    if (bubble > 0) {
      final radius = 1 + bubble * 6.5;
      final center = const Offset(107, 34) + Offset(radius * 0.8, -radius * 0.7);
      canvas
        ..drawCircle(center, radius, Paint()..color = const Color(0xFFBFE3E8))
        ..drawCircle(center + Offset(-radius * 0.3, -radius * 0.35), radius * 0.24, Paint()..color = Colors.white);
    }

    final height = mandarinHeight;
    if (height != null) {
      canvas.translate(mandarinShift.dx, mandarinShift.dy - height);
      if (mandarinTurn != 0) {
        canvas
          ..translate(80, 13)
          ..rotate(mandarinTurn)
          ..translate(-80, -13);
      }
      canvas.drawCircle(
        const Offset(80, 13),
        9.5,
        fill..color = _mandarinColor,
      );
      canvas.drawPath(_leaf, fill..color = AppColors.income);
    }
    canvas.restore();
  }

  static final _scarf = Path()
    ..moveTo(53, 43)
    ..cubicTo(62, 52, 77, 61, 93, 58)
    ..cubicTo(95, 63, 93, 68, 90, 70)
    ..cubicTo(74, 73, 56, 64, 47, 53)
    ..cubicTo(47, 49, 49, 45, 53, 43)
    ..close();

  static final _scarfEnd = Path()
    ..moveTo(62, 60)
    ..lineTo(76, 65)
    ..lineTo(72, 90)
    ..lineTo(58, 87)
    ..close();

  void _paintScarf(Canvas canvas) {
    final fill = Paint()..color = AppColors.primaryShade;
    canvas.drawPath(_scarfEnd, fill);
    final stripe = _stroke(2.4, const Color(0xFFFFF6E6));
    canvas
      ..drawLine(const Offset(60.6, 78), const Offset(73.6, 81), stripe)
      ..drawLine(const Offset(59.8, 83), const Offset(72.8, 86), stripe)
      ..drawPath(_scarf, fill..color = AppColors.primary);
  }

  static const _velvet = Color(0xFF34466E);
  static const _gold = Color(0xFFF0B04A);

  /// A velvet robe with a golden border and horns sewn on the back.
  static final _chapan = Path.combine(
    PathOperation.intersect,
    _fur,
    Path()
      ..moveTo(47, 30)
      ..quadraticBezierTo(66, 58, 100, 66)
      ..lineTo(100, 95)
      ..lineTo(0, 95)
      ..lineTo(0, 30)
      ..close(),
  );

  void _paintChapan(Canvas canvas) {
    canvas
      ..drawPath(_chapan, Paint()..color = _velvet)
      ..save()
      ..clipPath(_chapan)
      ..drawLine(const Offset(0, 92.5), const Offset(100, 92.5), _stroke(4, _gold))
      ..drawPath(
        Path()
          ..moveTo(46, 31.5)
          ..quadraticBezierTo(65, 60, 100, 68),
        _stroke(4, _gold),
      )
      // The sleeve
      ..drawPath(
        Path()
          ..moveTo(68, 96)
          ..cubicTo(67, 82, 70, 74, 80, 73),
        _stroke(1.6, const Color(0xFF5D71A0)),
      );
    final thread = _stroke(2.4, _gold);
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(40, 82)
        ..scale(side, 1)
        ..drawPath(
          spiralPath(
            center: const Offset(9, -13),
            radius: 5.6,
            turns: 1.15,
            from: Path()
              ..moveTo(0, 2)
              ..quadraticBezierTo(0, -9, 3.4, -13),
          ),
          thread,
        )
        ..restore();
    }
    canvas.restore();
  }

  /// The winter hat: a velvet crown in a wide ring of fur.
  static final _crown = Path()
    ..moveTo(66, 20)
    ..cubicTo(66, 7, 74, 1, 82.5, 1)
    ..cubicTo(91, 1, 99, 7, 99.5, 19)
    ..close();

  void _paintTebetey(Canvas canvas) {
    canvas
      ..drawPath(_crown, Paint()..color = const Color(0xFFB4362B))
      ..save()
      ..clipPath(_crown);
    final seam = _stroke(1.5, _gold);
    for (final x in const [-11.0, 0.0, 11.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(82.5, 1)
          ..quadraticBezierTo(82.5 + x * 1.1, 6, 82.5 + x * 1.15, 22),
        seam,
      );
    }
    canvas
      ..restore()
      ..drawCircle(const Offset(82.5, 1), 2.2, Paint()..color = _gold);
    // Tufts of fur along a slightly bent line
    final fur = Paint()..color = const Color(0xFF3B2B24);
    final tips = Paint()..color = const Color(0xFF6B5245);
    for (var i = 0; i <= 8; i++) {
      final t = i / 8;
      final at = Offset(63.5 + t * 39, 22 + math.sin(t * math.pi) * 2.6 + t * 1.2);
      canvas.drawOval(Rect.fromCenter(center: at, width: 9.4, height: 13), fur);
    }
    for (var i = 0; i <= 7; i++) {
      final t = (i + 0.5) / 8;
      final at = Offset(63.5 + t * 39, 19.6 + math.sin(t * math.pi) * 2.6 + t * 1.2);
      canvas.drawLine(at, at + const Offset(-0.8, 5), _stroke(1.5, tips.color));
    }
  }

  void _paintGlasses(Canvas canvas) {
    final frame = _stroke(2.2, AppColors.onHoney);
    canvas
      ..drawLine(const Offset(79, 33), const Offset(67, 29), frame)
      ..drawLine(const Offset(93, 33.5), const Offset(98, 33), frame)
      ..drawCircle(const Offset(86, 34), 7.2, Paint()..color = const Color(0x59FFFFFF))
      ..drawCircle(const Offset(86, 34), 7.2, frame);
  }

  /// The white felt hat with a dark turned-up brim.
  static final _kalpak = Path()
    ..moveTo(65, 25)
    ..cubicTo(67, 12, 73, 2, 80, -1)
    ..cubicTo(88, 1, 97, 12, 100, 24)
    ..close();

  static final _brim = Path()
    ..moveTo(61, 29)
    ..cubicTo(63, 24, 65, 21, 67, 18.5)
    ..quadraticBezierTo(83, 24, 98.5, 18)
    ..cubicTo(101, 21, 103, 25, 104, 28)
    ..quadraticBezierTo(83, 33, 61, 29)
    ..close();

  void _paintKalpak(Canvas canvas) {
    canvas
      ..drawPath(_kalpak, Paint()..color = const Color(0xFFFFFFFF))
      ..drawPath(_brim, Paint()..color = const Color(0xFF26302D));
    final thread = _stroke(1.5, const Color(0xFF26302D));
    for (final side in const [-1.0, 1.0]) {
      canvas
        ..save()
        ..translate(82, 10)
        ..scale(side, 1)
        ..drawPath(
          spiralPath(
            center: const Offset(5, -1),
            radius: 3.2,
            turns: 1.1,
            from: Path()
              ..moveTo(0, 8)
              ..quadraticBezierTo(0, 2, 1.8, -1),
          ),
          thread,
        )
        ..restore();
    }
    canvas
      ..drawLine(const Offset(80, -1), const Offset(80, -4), _stroke(2.2, AppColors.primaryShade))
      ..drawCircle(const Offset(80, -4), 2, Paint()..color = AppColors.primaryShade);
  }

  Paint _stroke(double width, Color color) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _paintMouth(Canvas canvas) {
    final smiles = face != CapybaraFace.surprised && face != CapybaraFace.sad;
    canvas.drawPath(
      Path()
        ..moveTo(109, smiles ? 48 : 50)
        ..quadraticBezierTo(103, smiles ? 52 : 45.5, 98, smiles ? 49.5 : 50),
      _stroke(2, AppColors.onHoney),
    );
  }

  void _paintEye(Canvas canvas) {
    final line = _stroke(2.4, AppColors.onHoney);
    const center = Offset(86, 34);
    if (blink > 0.5) {
      canvas.drawLine(const Offset(82.5, 34.5), const Offset(89.5, 34.5), line);
      return;
    }
    switch (face) {
      case CapybaraFace.asleep:
        canvas.drawPath(
          Path()
            ..moveTo(82, 33.5)
            ..cubicTo(83.5, 37.5, 88, 37.5, 89.5, 33.5),
          line,
        );
      case CapybaraFace.happy:
        canvas.drawPath(
          Path()
            ..moveTo(82, 35.5)
            ..cubicTo(83.5, 31.5, 88, 31.5, 89.5, 35.5),
          line,
        );
      case CapybaraFace.sad:
        canvas.drawPath(
          Path()
            ..moveTo(82, 33)
            ..cubicTo(84, 36.5, 88, 36.5, 90, 33),
          line,
        );
      case CapybaraFace.surprised:
        canvas.drawCircle(center, 5.2, Paint()..color = Colors.white);
        canvas.drawCircle(
          const Offset(87, 34),
          2.6,
          Paint()..color = AppColors.onHoney,
        );
      case CapybaraFace.calm:
        canvas.drawCircle(center, 3.2, Paint()..color = AppColors.onHoney);
        canvas.drawCircle(
          const Offset(87, 33),
          1,
          Paint()..color = Colors.white,
        );
    }
  }

  @override
  bool shouldRepaint(_CapybaraPainter old) =>
      old.face != face ||
      old.blink != blink ||
      old.squash != squash ||
      old.mandarinHeight != mandarinHeight ||
      old.mandarinShift != mandarinShift ||
      old.mandarinTurn != mandarinTurn ||
      old.bubble != bubble ||
      old.curl != curl ||
      old.clothes != clothes ||
      old.fur != fur;
}
