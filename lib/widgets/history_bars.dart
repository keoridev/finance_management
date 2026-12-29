import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/history.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';

/// The days of the month, or the months, as bars on the coloured header. A
/// finger along them chooses one, and the history shows only it.
class HistoryBars extends StatelessWidget {
  final History history;
  final HistoryScale scale;
  final DateSpan? picked;
  final ValueChanged<DateSpan?> onPicked;

  const HistoryBars({
    super.key,
    required this.history,
    required this.scale,
    required this.picked,
    required this.onPicked,
  });

  static const double _height = 56;

  String _nameOf(DateSpan span) =>
      scale == HistoryScale.all ? AppDateFormatter.formatMonthTitle(span.from) : AppDateFormatter.formatDayMonth(span.from);

  String _labelOf(int i) {
    final date = history.spans[i].from;
    return switch (scale) {
      HistoryScale.month => '${date.day}',
      HistoryScale.week => AppDateFormatter.formatWeekday(date),
      HistoryScale.all => AppDateFormatter.formatMonth(date),
    };
  }

  @override
  Widget build(BuildContext context) {
    final spans = history.spans;
    if (spans.isEmpty) return const SizedBox(height: 8);
    final index = spans.indexWhere((s) => s == picked);
    final step = switch (scale) {
      HistoryScale.month => 7,
      HistoryScale.week => 1,
      HistoryScale.all => (spans.length / 6).ceil(),
    };

    void pick(int i, {bool canClear = false}) {
      if (i == index && !canClear) return;
      HapticFeedback.selectionClick();
      onPicked(i == index ? null : spans[i]);
    }

    String said(int i) => i < 0 ? tr('Все') : '${_nameOf(spans[i])}, ${CurrencyFormatter.shown(history.bars[i])}';

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth / spans.length;
        int at(double x) => (x / width).floor().clamp(0, spans.length - 1);
        return Semantics(
          label: scale == HistoryScale.all ? tr('Суммы по месяцам') : tr('Суммы по дням'),
          value: said(index),
          increasedValue: said((index + 1).clamp(0, spans.length - 1)),
          decreasedValue: said((index - 1).clamp(-1, spans.length - 1)),
          onIncrease: () => pick((index + 1).clamp(0, spans.length - 1)),
          onDecrease: () => index <= 0 ? onPicked(null) : pick(index - 1),
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => pick(at(d.localPosition.dx), canClear: true),
            onHorizontalDragUpdate: (d) => pick(at(d.localPosition.dx)),
            child: Column(
              children: [
                TweenAnimationBuilder<double>(
                  key: ValueKey((scale, spans.first)),
                  tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  builder: (context, grown, _) => CustomPaint(
                    size: Size(box.maxWidth, _height),
                    painter: _BarsPainter(
                      heights: History.heightsOf(history.bars),
                      picked: index,
                      grown: grown,
                      color: AppColors.onHoney,
                      ground: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(12) * 1.4,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (var i = 0; i < spans.length; i += step)
                        Positioned(
                          left: (i + 0.5) * width - 30,
                          width: 60,
                          child: Text(
                            _labelOf(i),
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: AppColors.onHoney.withValues(alpha: 0.75)),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BarsPainter extends CustomPainter {
  final List<({double height, bool isCut})> heights;
  final int picked;
  final double grown;
  final Color color;
  final Color ground;

  const _BarsPainter({
    required this.heights,
    required this.picked,
    required this.grown,
    required this.color,
    required this.ground,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / heights.length;
    final width = (step - 3).clamp(2.0, 22.0);
    final paint = Paint();
    for (final (i, bar) in heights.indexed) {
      final left = step * (i + 0.5) - width / 2;
      final isQuiet = picked >= 0 && picked != i;
      if (bar.height <= 0) {
        // A day without operations is a dot on the line.
        paint.color = color.withValues(alpha: picked == i ? 1 : 0.28);
        canvas.drawCircle(Offset(left + width / 2, size.height - 1.5), 1.5, paint);
        continue;
      }
      final height = (bar.height * size.height).clamp(4.0, size.height) * grown;
      paint.color = color.withValues(alpha: isQuiet ? 0.32 : 1);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left, size.height - height, width, height),
          topLeft: Radius.circular(width < 6 ? 2 : 4),
          topRight: Radius.circular(width < 6 ? 2 : 4),
        ),
        paint,
      );
      if (!bar.isCut || grown < 1) continue;
      // The bar is taller than the header: a slanting gap says so.
      canvas.drawLine(
        Offset(left - 1, 13),
        Offset(left + width + 1, 9),
        Paint()
          ..color = ground
          ..strokeWidth = 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.heights != heights || old.picked != picked || old.grown != grown || old.color != color || old.ground != ground;
}
