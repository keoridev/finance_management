import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';

/// Spending as the roof of a yurt seen from inside: the ring in the middle is
/// the tunduk, every pole that leaves it is a day of the month or a month of
/// the year. The more was spent, the longer the pole is wound with felt. From
/// one month to another the same poles are wound longer or shorter.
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
  late final AnimationController _growth = AnimationController(vsync: this);

  /// What the change began with, null for bare poles.
  TundukShape? _from;

  TundukPainter get _painter => TundukPainter(
    values: widget.values,
    begun: widget.begun,
    selected: widget.selected,
    from: _from,
    progress: _growth.value,
    felt: AppColors.primary,
    ringColor: AppColors.primaryShade,
    pole: AppColors.surface,
    picked: AppColors.textPrimary,
    number: AppColors.textSecondary,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_growth.isDismissed) _start(const Duration(milliseconds: 900));
  }

  @override
  void didUpdateWidget(TundukChart old) {
    super.didUpdateWidget(old);
    if (old.values.length == widget.values.length && _isSame(old.values, widget.values)) return;
    // Leafing fast goes on from where the poles are at the moment.
    _from = TundukPainter(
      values: old.values,
      begun: old.begun,
      from: _from,
      progress: _growth.value,
      felt: AppColors.primary,
      ringColor: AppColors.primaryShade,
      pole: AppColors.surface,
      picked: AppColors.textPrimary,
    ).shape;
    _start(const Duration(milliseconds: 650));
  }

  static bool _isSame(List<double> a, List<double> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _start(Duration duration) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _growth.value = 1;
    } else {
      _growth
        ..duration = duration
        ..forward(from: 0);
    }
  }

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
                        builder: (context, _) => CustomPaint(painter: _painter),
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

/// One pole at one moment.
class TundukPole {
  /// From 0 to 1 around the roof.
  final double turn;

  /// How much of it is wound with felt.
  final double wound;

  /// 1 when the day has begun, 0 when it is still to come.
  final double begun;

  /// How thick it is, 0 for a pole that is gone.
  final double body;

  const TundukPole({required this.turn, required this.wound, required this.begun, this.body = 1});

  static TundukPole lerp(TundukPole a, TundukPole b, double t) => TundukPole(
    turn: a.turn + (b.turn - a.turn) * t,
    wound: a.wound + (b.wound - a.wound) * t,
    begun: a.begun + (b.begun - a.begun) * t,
    body: a.body + (b.body - a.body) * t,
  );
}

/// All the poles at one moment, the leaving ones at the end.
class TundukShape {
  final List<TundukPole> poles;

  /// How many of [poles] stay.
  final int count;

  const TundukShape(this.poles, this.count);
}

class TundukPainter extends CustomPainter {
  final List<double> values;
  final int begun;
  final int? selected;

  /// What it changes from; without it the poles are wound from nothing.
  final TundukShape? from;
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
    this.from,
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

  /// Where the poles are at [progress].
  TundukShape get shape {
    final count = values.length;
    final full = top(values);
    TundukPole goal(int i) => TundukPole(
      turn: i / count,
      wound: i < begun ? math.min(1.0, values[i] / full) : 0,
      begun: i < begun ? 1 : 0,
    );

    final from = this.from;
    if (from == null) {
      return TundukShape([
        for (var i = 0; i < count; i++)
          // The winding goes round the roof, like hands do it.
          TundukPole.lerp(
            TundukPole(turn: i / count, wound: 0, begun: i < begun ? 1 : 0),
            goal(i),
            Curves.easeOutCubic.transform((progress * 1.6 - i / count * 0.6).clamp(0.0, 1.0)),
          ),
      ], count);
    }

    final t = Curves.easeInOutCubic.transform(progress);
    final had = from.count;
    // The fifth of March becomes the fifth of April. A year has no such days, so
    // its poles take the place of the nearest ones.
    final isSameKind = (had - count).abs() <= 3;
    TundukPole? old(int i) {
      if (isSameKind) return i < had ? from.poles[i] : null;
      final near = from.poles[(i / count * had).round() % had];
      return TundukPole(turn: i / count, wound: near.wound, begun: near.begun, body: near.body);
    }

    return TundukShape([
      for (var i = 0; i < count; i++)
        TundukPole.lerp(old(i) ?? TundukPole(turn: i / count, wound: 0, begun: 0, body: 0), goal(i), t),
      if (isSameKind && t < 1)
        for (var i = count; i < had; i++)
          TundukPole.lerp(from.poles[i], TundukPole(turn: from.poles[i].turn, wound: 0, begun: 0, body: 0), t),
    ], count);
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

    for (final (i, one) in shape.poles.indexed) {
      final angle = one.turn * 2 * math.pi - math.pi / 2;
      final way = Offset(math.cos(angle), math.sin(angle));
      if (one.body > 0) {
        canvas.drawLine(
          center + way * from,
          center + way * to,
          line
            ..color = pole.withValues(alpha: pole.a * (0.5 + 0.5 * one.begun))
            ..strokeWidth = width * (0.4 + 0.6 * one.begun) * one.body,
        );
      }

      if (one.wound > 0) {
        final end = from + (to - from) * one.wound;
        final color = selected == i ? picked : felt.withValues(alpha: selected == null ? 1 : 0.45);
        canvas.drawLine(
          center + way * from,
          center + way * end,
          line
            ..color = color
            ..strokeWidth = width * one.body,
        );
        if (i < count && values[i] > full && one.wound == 1) {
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
      if (i >= count) continue;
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
      old.from != from ||
      old.begun != begun ||
      old.selected != selected ||
      old.progress != progress ||
      old.felt != felt ||
      old.pole != pole;
}
