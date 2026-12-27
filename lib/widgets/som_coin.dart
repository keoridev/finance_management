import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'felt_ornament.dart';

/// A coin with the sign of the som, a С with a line under it. It turns over
/// once when it appears and each time [value] changes; the ram's horns are on
/// its back.
class SomCoin extends StatefulWidget {
  final double value;
  final double size;

  /// Null: the main colour.
  final AppAccent? metal;

  const SomCoin({super.key, required this.value, this.size = 32, this.metal});

  @override
  State<SomCoin> createState() => _SomCoinState();
}

class _SomCoinState extends State<SomCoin> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
    value: 1,
  );
  bool _hasAppeared = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasAppeared) _start();
    _hasAppeared = true;
  }

  @override
  void didUpdateWidget(SomCoin old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _start();
  }

  void _start() {
    if (!MediaQuery.disableAnimationsOf(context)) _turn.forward(from: 0);
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: _turn,
      builder: (context, _) {
        final angle = Curves.easeInOutCubic.transform(_turn.value) * 2 * math.pi;
        return SomCoinFace(size: widget.size, turn: angle, metal: widget.metal);
      },
    ),
  );
}

/// The coin turned by [turn] around its upright axis.
class SomCoinFace extends StatelessWidget {
  final double size;
  final double turn;
  final AppAccent? metal;

  const SomCoinFace({super.key, required this.size, this.turn = 0, this.metal});

  @override
  Widget build(BuildContext context) => Transform(
    alignment: Alignment.center,
    transform: Matrix4.identity()
      ..setEntry(3, 2, 0.004)
      ..rotateY(turn),
    child: CustomPaint(
      size: Size.square(size),
      painter: _CoinPainter(
        metal: (metal ?? AppColors.accent).color,
        rim: (metal ?? AppColors.accent).shade,
        isBack: math.cos(turn) < 0,
      ),
    ),
  );
}

class _CoinPainter extends CustomPainter {
  final Color metal;
  final Color rim;
  final bool isBack;

  const _CoinPainter({required this.metal, required this.rim, required this.isBack});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, s / 2, Paint()..color = rim);
    canvas.drawCircle(center, s * 0.43, Paint()..color = metal);

    final ink = Paint()
      ..color = AppColors.onHoney
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = s * 0.095;

    if (isBack) {
      final horn = spiralPath(
        center: Offset(s * 0.17, -s * 0.33),
        radius: s * 0.12,
        turns: 1.1,
        from: Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(0, -s * 0.2, s * 0.05, -s * 0.33),
      );
      for (final side in const [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(s / 2, s * 0.76);
        canvas.scale(side, 1);
        canvas.drawPath(horn, ink..strokeWidth = s * 0.07);
        canvas.restore();
      }
      return;
    }

    const gap = 0.80;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(s * 0.515, s * 0.445), radius: s * 0.165),
      gap,
      2 * math.pi - 2 * gap,
      false,
      ink,
    );
    canvas.drawLine(Offset(s * 0.36, s * 0.745), Offset(s * 0.64, s * 0.745), ink);
  }

  @override
  bool shouldRepaint(_CoinPainter old) =>
      old.metal != metal || old.rim != rim || old.isBack != isBack;
}
