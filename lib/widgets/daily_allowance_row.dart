import 'package:flutter/material.dart';
import '../models/daily_allowance.dart';
import '../models/money_forecast.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'forecast_section.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

/// «Можно тратить в день»; a tap shows how it was counted.
class DailyAllowanceRow extends StatelessWidget {
  final DailyAllowance allowance;

  /// Opens the choice of the salary days.
  final VoidCallback? onPayDay;

  /// Null while it is not known or the sum is about one account.
  final MoneyForecast? forecast;

  const DailyAllowanceRow({super.key, required this.allowance, this.onPayDay, this.forecast});

  /// «до зарплаты 5 января»
  static String until(DailyAllowance allowance) => allowance.isToSalary
      ? tr('до зарплаты {0}', [AppDateFormatter.formatDayMonth(allowance.next)])
      : tr('до конца месяца');

  static String _days(int days) => '$days ${plural(days, tr('день'), tr('дня'), tr('дней'))}';

  @override
  Widget build(BuildContext context) {
    final isShort = allowance.free <= 0;
    return Material(
      color: AppColors.secondarySoft,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _explain(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isShort ? tr('На платежи не хватает') : tr('Можно тратить в день'),
                      style: TextStyle(fontSize: 14, color: AppColors.textLight),
                    ),
                    Text(
                      until(allowance),
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                    if (forecast?.emptyOn case final day?)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          tr('При таких тратах деньги кончатся {0}', [AppDateFormatter.formatDayMonth(day)]),
                          style: TextStyle(fontSize: 13, height: 1.3, color: AppColors.expense),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                CurrencyFormatter.shown(isShort ? -allowance.free : allowance.perDay),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isShort ? AppColors.expense : AppColors.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _explain(BuildContext context) => SheetFrame.show<void>(
    context,
    title: tr('Как это посчитано'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line(tr('Сейчас на счетах'), CurrencyFormatter.shown(allowance.balance, showSign: CurrencyFormatter.isBelowZero(allowance.balance))),
        _line(tr('Подписки и платежи {0}', [until(allowance)]), CurrencyFormatter.shown(allowance.upcoming)),
        if (allowance.setAside > 0) _line(tr('Отложено в конвертах'), CurrencyFormatter.shown(allowance.setAside)),
        _line(tr('Осталось дней, с сегодняшним'), _days(allowance.daysLeft)),
        const SizedBox(height: 10),
        Text(
          tr('Из денег вычитаются платежи, остаток делится на дни. Будущая зарплата не '
          'учитывается: когда придёт, сумма вырастет сама.'),
          style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
        ),
        if (forecast != null) ...[
          const SizedBox(height: 22),
          ForecastSection(forecast: forecast),
        ],
        if (onPayDay != null) ...[
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              onPayDay!();
            },
            child: Text(allowance.isToSalary ? tr('Изменить день зарплаты') : tr('Считать до зарплаты')),
          ),
        ],
      ],
    ),
  );

  Widget _line(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: TextStyle(fontSize: 15, color: AppColors.textPrimary)),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    ),
  );
}
