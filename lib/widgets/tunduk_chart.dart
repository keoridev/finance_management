import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';

/// Spending as the roof of a yurt seen from inside: the ring in the middle is
/// the tunduk, every pole that leaves it is a day of the month or a month of
/// the year. The more was spent, the longer the pole is wound with felt.
class TundukChart extends StatefulWidget {
  final List<double> values;

  /// How many of [values] have begun; the rest are bare poles.
  final int begun;

  /// The pole that is picked, or null.
  final int? selected;
  final ValueChanged<int?> onSelected;

  /// Read aloud in place of the drawing.
  final String label;

  /// Inside the ring.
  final Widget child;

  const TundukChart({
    super.key,
    required this.values,
    required this.begun,
    required this.selected,
    required this.onSelected,
    required this.label,
    required this.child,
  });

  @override
  State<TundukChart> createState() => _TundukChartState();
}

class _TundukChartState extends State<TundukChart> with SingleTickerProviderStateMixin {
  late final AnimationController _growth = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_growth.isDismissed) _start();
  }

  @override
  void didUpdateWidget(TundukChart old) {
    super.didUpdateWidget(old);
    if (old.values.length != widget.values.length || !_isSame(old.values, widget.values)) _start();
  }

  static bool _isSame(List<double> a, List<double> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _start() => MediaQuery.disableAnimationsOf(context) ? _growth.value = 1 : _growth.forward(from: 0);

  @override
  void dispose() {
    _growth.dispose();
    super.dispose();
  }

  void _pick(Offset at, double side) {
    final from = at - Offset(side / 2, side / 2);
    final count = widget.values.length;
    if (from.distance < side / 2 * TundukPainter.ring) {
      if (widget.selected != null) widget.onSelected(null);
      return;
    }
    final turn = (math.atan2(from.dy, from.dx) + math.pi / 2) / (2 * math.pi) % 1;
    final index = (turn * count).round() % count;
    if (index >= widget.begun) return;
    HapticFeedback.selectionClick();
    widget.onSelected(index == widget.selected ? null : index);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = math.min(constraints.maxWidth, 380.0);
      return Center(
        child: SizedBox.square(
          dimension: side,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: Semantics(
                  label: widget.label,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) => _pick(details.localPosition, side),
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: _growth,
                        builder: (context, _) => CustomPaint(
                          painter: TundukPainter(
                            values: widget.values,
                            begun: widget.begun,
                            selected: widget.selected,
                            progress: _growth.value,
                            felt: AppColors.primary,
                            ringColor: AppColors.primaryShade,
                            pole: AppColors.surface,
                            picked: AppColors.textPrimary,
                            number: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                child: SizedBox(width: side * TundukPainter.ring * 0.84, child: widget.child),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class TundukPainter extends CustomPainter {
  final List<double> values;
  final int begun;
  final int? selected;
  final double progress;
  final Color felt;
  final Color ringColor;
  final Color pole;
  final Color picked;

  /// The colour of the numbers at the ends, null for none.
  final Color? number;

  /// How far the poles reach, 1 for the edge of the square.
  final double reach;

  const TundukPainter({
    required this.values,
    required this.begun,
    this.selected,
    this.progress = 1,
    required this.felt,
    required this.ringColor,
    required this.pole,
    required this.picked,
    this.number,
    this.reach = 0.9,
  });

  /// The radius of the ring, in the halves of the square.
  static const double ring = 0.50;

  /// The value of a full pole. One rent must not flatten the other days, so the
  /// largest is cut when it is far above the next one; its pole has a notch.
  static double top(List<double> values) {
    final sorted = [...values]..sort((a, b) => b.compareTo(a));
    if (sorted.isEmpty || sorted.first <= 0) return 1;
    final next = sorted.firstWhere((v) => v < sorted.first, orElse: () => sorted.first);
    return next > 0 && sorted.first > next * 2.2 ? next * 1.35 : sorted.first;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final half = size.shortestSide / 2;
    final count = values.length;
    final from = half * (ring + 0.075);
    final to = half * reach;
    final width = math.min(2 * math.pi * from / count * 0.52, half * 0.12);
    final full = top(values);
    final line = Paint()..strokeCap = StrokeCap.round;

    for (var i = 0; i < count; i++) {
      final angle = i / count * 2 * math.pi - math.pi / 2;
      final way = Offset(math.cos(angle), math.sin(angle));
      final hasBegun = i < begun;
      canvas.drawLine(
        center + way * from,
        center + way * to,
        line
          ..color = hasBegun ? pole : pole.withValues(alpha: pole.a * 0.5)
          ..strokeWidth = hasBegun ? width : width * 0.4,
      );

      if (hasBegun && values[i] > 0) {
        // The winding goes round the roof, like hands do it.
        final own = Curves.easeOutCubic.transform(((progress * 1.6) - i / count * 0.6).clamp(0.0, 1.0));
        final share = math.min(1.0, values[i] / full);
        final end = from + (to - from) * share * own;
        final color = selected == i ? picked : felt.withValues(alpha: selected == null ? 1 : 0.45);
        canvas.drawLine(
          center + way * from,
          center + way * end,
          line
            ..color = color
            ..strokeWidth = width,
        );
        if (values[i] > full && own == 1) {
          final at = center + way * (to - width * 1.6);
          final side = Offset(-way.dy, way.dx) * width * 0.9;
          canvas.drawLine(
            at - side,
            at + side,
            Paint()
              ..color = pole.withValues(alpha: 1)
              ..strokeWidth = width * 0.32,
          );
        }
      }
      if (number case final color? when count == 12 || i % 7 == 0 && i < 28) {
        final text = TextPainter(
          text: TextSpan(
            text: '${i + 1}',
            style: TextStyle(
              fontFamily: 'GolosText',
              fontSize: 12,
              fontWeight: selected == i ? FontWeight.w700 : FontWeight.w500,
              color: selected == i ? picked : color,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final at = center + way * (half - 7);
        text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
        text.dispose();
      }
    }

    canvas.drawCircle(
      center,
      half * ring,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = half * 0.035,
    );
  }

  @override
  bool shouldRepaint(TundukPainter old) =>
      old.values != values ||
      old.begun != begun ||
      old.selected != selected ||
      old.progress != progress ||
      old.felt != felt ||
      old.pole != pole;
}
