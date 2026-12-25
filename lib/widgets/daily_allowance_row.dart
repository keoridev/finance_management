import 'package:flutter/material.dart';
import '../models/daily_allowance.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';

/// «Можно тратить в день»; a tap shows how it was counted.
class DailyAllowanceRow extends StatelessWidget {
  final DailyAllowance allowance;

  const DailyAllowanceRow({super.key, required this.allowance});

  static String _days(int days) => '$days ${plural(days, 'день', 'дня', 'дней')}';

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
                child: Text(
                  isShort ? 'На платежи до конца месяца не хватает' : 'Можно тратить в день',
                  style: TextStyle(fontSize: 14, color: AppColors.textLight),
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
    title: 'Как это посчитано',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line('Сейчас на счетах', CurrencyFormatter.shown(allowance.balance, showSign: CurrencyFormatter.isBelowZero(allowance.balance))),
        _line('Подписки и платежи до конца месяца', CurrencyFormatter.shown(allowance.upcoming)),
        _line('Осталось дней, с сегодняшним', _days(allowance.daysLeft)),
        const SizedBox(height: 10),
        Text(
          'Из денег вычитаются платежи, остаток делится на дни. Будущая зарплата не '
          'учитывается: когда придёт, сумма вырастет сама.',
          style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
        ),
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
