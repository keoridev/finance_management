import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../models/money_forecast.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';

/// Whether the money lasts to the end of the month, with the way it goes down.
class ForecastSection extends StatelessWidget {
  /// Null while too little is written down.
  final MoneyForecast? forecast;

  const ForecastSection({super.key, required this.forecast});

  @override
  Widget build(BuildContext context) {
    final f = forecast;
    final small = TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary);
    final title = Text(
      tr('Хватит ли до конца месяца'),
      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
    );
    if (f == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: 6),
          Text(
            tr('Прогноз появится, когда на счетах есть деньги, а в записях неделя и хотя бы пять трат. '
                'Быстрее всего загрузить выписку банка в настройках.'),
            style: small,
          ),
        ],
      );
    }

    final end = AppDateFormatter.formatDayMonth(f.until);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: 6),
        Text(
          f.isEnough
              ? tr('Да, останется около {0}', [CurrencyFormatter.shown(_round(f.left))])
              : tr('Нет, деньги кончатся {0}', [AppDateFormatter.formatDayMonth(f.emptyOn!)]),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: f.isEnough ? AppColors.income : AppColors.expense,
          ),
        ),
        const SizedBox(height: 14),
        Semantics(
          label: tr('Сейчас {0}, {1} {2}', [
            CurrencyFormatter.shown(f.balance),
            end,
            CurrencyFormatter.shown(_round(f.left), showSign: f.left < 0),
          ]),
          child: SizedBox(
            height: 96,
            child: CustomPaint(
              painter: _PathPainter(
                path: f.path,
                line: AppColors.primaryShade,
                fill: AppColors.primary.withValues(alpha: AppColors.isDark ? 0.22 : 0.28),
                below: AppColors.expense,
                axis: AppColors.surfaceElevated,
                ground: AppColors.background,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: Text(tr('Сегодня'), style: small)),
            Text(end, style: small),
          ],
        ),
        const SizedBox(height: 12),
        _line(tr('Обычно уходит в день'), CurrencyFormatter.shown(_round(f.perDay))),
        if (f.upcoming > 0) _line(tr('Подписки и платежи до конца месяца'), CurrencyFormatter.shown(f.upcoming)),
        if (!f.isEnough) _line(tr('Чтобы хватило, тратьте в день не больше'), CurrencyFormatter.shown(f.affordable)),
        const SizedBox(height: 6),
        Text(
          [
            tr('Посчитано по тратам за {0} {1}, без новых поступлений.', [
              f.days,
              plural(f.days, tr('день'), tr('дня'), tr('дней')),
            ]),
            if (f.oneOffs.isNotEmpty)
              tr('Разовые крупные траты не учтены: {0}.', [
                f.oneOffs.map((t) => tr(t.title)).join(', '),
              ]),
          ].join(' '),
          style: small,
        ),
      ],
    );
  }

  /// An estimate does not know the last som.
  static double _round(double v) {
    final step = v.abs() >= 10000 ? 100.0 : 10.0;
    return (v / step).round() * step;
  }

  Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 15, color: AppColors.textPrimary))),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
      ],
    ),
  );
}

class _PathPainter extends CustomPainter {
  final List<double> path;
  final Color line;
  final Color fill;
  final Color below;
  final Color axis;
  final Color ground;

  const _PathPainter({
    required this.path,
    required this.line,
    required this.fill,
    required this.below,
    required this.axis,
    required this.ground,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 7.0;
    final high = math.max(0.0, path.reduce(math.max));
    final low = math.min(0.0, path.reduce(math.min));
    final span = high - low == 0 ? 1.0 : high - low;
    double y(double v) => pad + (high - v) / span * (size.height - 2 * pad);
    double x(int i) => pad + (path.length == 1 ? 0 : i / (path.length - 1)) * (size.width - 2 * pad);
    final zero = y(0);

    final way = Path()..moveTo(x(0), y(path.first));
    for (var i = 1; i < path.length; i++) {
      way.lineTo(x(i), y(path[i]));
    }
    final area = Path.from(way)
      ..lineTo(x(path.length - 1), zero)
      ..lineTo(x(0), zero)
      ..close();

    void half(Rect clip, Color stroke, Color wash) {
      canvas
        ..save()
        ..clipRect(clip)
        ..drawPath(area, Paint()..color = wash)
        ..drawPath(
          way,
          Paint()
            ..color = stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        )
        ..restore();
    }

    half(Rect.fromLTRB(0, 0, size.width, zero), line, fill);
    half(Rect.fromLTRB(0, zero, size.width, size.height), below, below.withValues(alpha: 0.18));
    canvas.drawLine(Offset(0, zero), Offset(size.width, zero), Paint()..color = axis..strokeWidth = 1);

    for (final i in {0, path.length - 1}) {
      final at = Offset(x(i), y(path[i]));
      canvas
        ..drawCircle(at, 6.5, Paint()..color = ground)
        ..drawCircle(at, 4.5, Paint()..color = path[i] < 0 ? below : line);
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.path != path || old.line != line || old.ground != ground;
}
