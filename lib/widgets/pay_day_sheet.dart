import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

/// The days of the month when the salary comes. There may be two: an advance
/// and the rest.
class PayDaySheet extends StatelessWidget {
  final FinanceController controller;

  const PayDaySheet({super.key, required this.controller});

  static Future<void> show(BuildContext context, FinanceController controller) =>
      SheetFrame.show<void>(
        context,
        title: tr('Когда приходит зарплата'),
        child: PayDaySheet(controller: controller),
      );

  /// «5 и 20 числа», or null when no day is chosen.
  static String? label(Set<int> days) =>
      days.isEmpty ? null : tr('{0} числа', [(days.toList()..sort()).join(tr(' и '))]);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final days = controller.payDays;
      final known = controller.lastSalaryDay;
      final allowance = controller.dailyAllowance;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Отметьте один или два дня. Если в месяце нет такого числа, считается последний день.'),
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
          ),
          if (days.isEmpty && known != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => controller.setPayDays({known}),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(tr('В прошлый раз пришла {0} числа, отметить', [known])),
              ),
            ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 1.1,
            children: [for (var day = 1; day <= 31; day++) _day(day, days)],
          ),
          const SizedBox(height: 12),
          Text(
            days.isEmpty
                ? tr('Сейчас «Можно тратить в день» считается до конца месяца.')
                : tr('До зарплаты {0} {1}, '
                      'можно тратить по {2} в день.', [allowance.daysLeft, plural(allowance.daysLeft, tr('день'), tr('дня'), tr('дней')), CurrencyFormatter.format(allowance.perDay)]),
            style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.textPrimary),
          ),
          if (days.isNotEmpty)
            TextButton(
              onPressed: () => controller.setPayDays(const {}),
              child: Text(tr('Считать до конца месяца')),
            ),
        ],
      );
    },
  );

  Widget _day(int day, Set<int> days) {
    final isChosen = days.contains(day);
    return Semantics(
      button: true,
      selected: isChosen,
      child: Material(
        color: isChosen ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.selectionClick();
            // A third day takes the place of the first of the two.
            final next = isChosen
                ? (days.toSet()..remove(day))
                : {if (days.length < 2) ...days else days.last, day};
            controller.setPayDays(next);
          },
          child: Center(
            child: Text(
              '$day',
              style: TextStyle(
                fontSize: 16,
                fontWeight: isChosen ? FontWeight.w700 : FontWeight.w500,
                color: isChosen ? AppColors.onHoney : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
