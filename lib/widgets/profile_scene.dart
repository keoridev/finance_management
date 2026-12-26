import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../models/holiday.dart';
import 'felt_ornament.dart';
import 'holiday_garland.dart';

/// The land behind the capybara.
enum Scenery {
  mountains('Горы'),
  lake('Иссык-Куль'),
  pasture('Жайлоо'),
  night('Ночь');

  final String _title;
  String get title => tr(_title);
  const Scenery(this._title);

  Color get sky => switch (this) {
    mountains => const Color(0xFFCFE6EC),
    lake => const Color(0xFFF9DDB4),
    pasture => const Color(0xFFDDEBD0),
    night => const Color(0xFF1F2A44),
  };

  /// What the capybara stands on.
  Color get land => switch (this) {
    mountains => const Color(0xFF6FA57C),
    lake => const Color(0xFFE8BE7F),
    pasture => const Color(0xFF7DB56F),
    night => const Color(0xFF2F4A4A),
  };

  /// Text and icons over the sky.
  Color get ink => this == night ? const Color(0xFFF3F5F4) : const Color(0xFF1A1F1D);
}

/// Cut out of flat pieces, like felt laid on felt.
class SceneryView extends StatelessWidget {
  final Scenery scene;

  /// Where the land begins, from the top.
  final double horizon;

  /// Snow for New Year, tulips for Nooruz.
  final Holiday? holiday;

  const SceneryView({super.key, required this.scene, this.horizon = 0.8, this.holiday});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: Size.infinite, painter: _SceneryPainter(scene, horizon, holiday)),
  );
}

class _SceneryPainter extends CustomPainter {
  final Scenery scene;
  final double horizon;
  final Holiday? holiday;

  const _SceneryPainter(this.scene, this.horizon, this.holiday);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = scene.sky);
    final ground = size.height * horizon;
    switch (scene) {
      case Scenery.mountains:
        _sun(canvas, Offset(size.width * 0.2, size.height * 0.3), const Color(0xFFF6D27A));
        _ridge(canvas, size, ground, const Color(0xFF9DBFCB), const Color(0xFFF8FCFD), 0.62, 0);
        _ridge(canvas, size, ground, const Color(0xFF6E9AAA), const Color(0xFFF1F7F9), 0.44, 0.13);
        _hill(canvas, size, ground, const Color(0xFF8BBF95), 0.13, 0.3);
      case Scenery.lake:
        _sun(canvas, Offset(size.width * 0.24, ground - size.height * 0.25), const Color(0xFFEC7A68));
        _ridge(canvas, size, ground - size.height * 0.16, const Color(0xFFC9A6B4), const Color(0xFFFDF1E4), 0.34, 0.06);
        final water = Rect.fromLTRB(0, ground - size.height * 0.17, size.width, ground + 1);
        canvas.drawRect(water, Paint()..color = const Color(0xFF6FB6C4));
        final wave = Paint()
          ..color = const Color(0xFFB9DFE4)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        for (final (x, y, w) in const [(0.06, 0.3, 0.2), (0.34, 0.6, 0.13), (0.72, 0.25, 0.2), (0.86, 0.65, 0.1), (0.16, 0.8, 0.1)]) {
          canvas.drawLine(
            Offset(size.width * x, water.top + water.height * y),
            Offset(size.width * (x + w), water.top + water.height * y),
            wave,
          );
        }
      case Scenery.pasture:
        _sun(canvas, Offset(size.width * 0.78, size.height * 0.28), const Color(0xFFF6D27A));
        _ridge(canvas, size, ground, const Color(0xFFA9C7BE), const Color(0xFFF7FBF8), 0.46, 0.2);
        _hill(canvas, size, ground, const Color(0xFFA6CF93), 0.2, 0.7);
        _yurt(canvas, Offset(size.width * 0.17, ground - size.height * 0.04), size.height * 0.27);
      case Scenery.night:
        final star = Paint()..color = const Color(0xFFF3E6C0);
        final random = math.Random(7);
        for (var i = 0; i < 34; i++) {
          canvas.drawCircle(
            Offset(random.nextDouble() * size.width, random.nextDouble() * ground * 0.75),
            0.8 + random.nextDouble() * 1.3,
            star,
          );
        }
        final moon = Offset(size.width * 0.2, size.height * 0.32);
        canvas.drawPath(
          Path.combine(
            PathOperation.difference,
            Path()..addOval(Rect.fromCircle(center: moon, radius: 21)),
            Path()..addOval(Rect.fromCircle(center: moon + const Offset(10, -6), radius: 18)),
          ),
          star,
        );
        _ridge(canvas, size, ground, const Color(0xFF33446A), const Color(0xFF8E9DC2), 0.54, 0);
        _hill(canvas, size, ground, const Color(0xFF29405A), 0.12, 0.3);
    }
    canvas.drawRect(Rect.fromLTRB(0, ground, size.width, size.height), Paint()..color = scene.land);
    switch (holiday) {
      case Holiday.newYear:
        _snow(canvas, size, ground);
      case Holiday.nooruz:
        _tulips(canvas, size, ground);
      case null:
    }
  }

  /// Lies in drifts and falls in large flakes.
  void _snow(Canvas canvas, Size size, double ground) {
    final snow = Paint()..color = scene == Scenery.night ? const Color(0xFFD5DEEF) : const Color(0xFFFFFFFF);
    final drift = Path()..moveTo(0, size.height);
    const waves = 5;
    final step = size.width / waves;
    drift.lineTo(0, ground);
    for (var i = 0; i < waves; i++) {
      drift.relativeQuadraticBezierTo(step / 2, i.isEven ? -9 : 5, step, 0);
    }
    canvas.drawPath(
      drift
        ..lineTo(size.width, size.height)
        ..close(),
      snow,
    );
    final random = math.Random(12);
    for (var i = 0; i < 46; i++) {
      canvas.drawCircle(
        Offset(random.nextDouble() * size.width, random.nextDouble() * ground),
        1.2 + random.nextDouble() * 2,
        snow,
      );
    }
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

  void _sun(Canvas canvas, Offset at, Color color) => canvas.drawCircle(at, 22, Paint()..color = color);

  /// Peaks with snow on them; [shift] makes the second row differ.
  void _ridge(Canvas canvas, Size size, double ground, Color rock, Color snow, double height, double shift) {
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
        Paint()..color = rock,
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
        Paint()..color = snow,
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
      Paint()..color = color,
    );
  }

  void _yurt(Canvas canvas, Offset base, double h) {
    final w = h * 0.78;
    final wall = base.dy - h * 0.48;
    final felt = Paint()..color = const Color(0xFFFBF7EE);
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
      ..drawRect(
        Rect.fromLTRB(base.dx - w * 0.22, base.dy - h * 0.98, base.dx + w * 0.22, base.dy - h * 0.92),
        Paint()..color = const Color(0xFF8A5632),
      )
      ..drawRect(
        Rect.fromLTRB(base.dx - w * 0.98, wall - 1.5, base.dx + w * 0.98, wall + h * 0.09),
        Paint()..color = const Color(0xFFC03A28),
      )
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(base.dx - w * 0.2, base.dy - h * 0.34, base.dx + w * 0.2, base.dy),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFF8A5632),
      );
    final curl = Paint()
      ..color = const Color(0xFFC03A28)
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
  bool shouldRepaint(_SceneryPainter old) => old.scene != scene || old.horizon != horizon || old.holiday != holiday;
}
