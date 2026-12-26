import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/budget_limits_section.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/spending_calendar.dart';
import '../l10n/tr.dart';

class AnalyticsScreen extends StatefulWidget {
  final FinanceController controller;

  const AnalyticsScreen({super.key, required this.controller});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final breakdown = controller.getCategoryExpensesBreakdown();
    final sortedBreakdown = breakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));


    final totalExpense = controller.periodExpense;
    final totalIncome = controller.periodIncome;
    final netSavings = controller.periodCashFlow;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(
          tr('Аналитика расходов'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // Period Filter Glass Chips
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: PeriodFilter.values.map((period) {
                final isSelected = controller.selectedPeriod == period;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.setPeriod(period);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        period.label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? AppColors.onHoney
                              : AppColors.textPrimary.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 18),

          Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Поступления'), style: TextStyle(color: AppColors.textLight)),
                    Text(
                      CurrencyFormatter.format(totalIncome, showSign: true),
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.income),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr('Траты'), style: TextStyle(color: AppColors.textLight)),
                    Text(
                      '- ${CurrencyFormatter.format(totalExpense)}',
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.expense),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(color: AppColors.surfaceElevated),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('Осталось'),
                      style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    Text(
                      CurrencyFormatter.format(netSavings, showSign: true),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: netSavings >= 0 ? AppColors.income : AppColors.expense,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          const SizedBox(height: 28),
          Text(
            tr('На что уходит'),
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 6),
          if (sortedBreakdown.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: EmptyStateView(
                icon: Icons.pie_chart_outline_rounded,
                title: tr('Пока нет расходов'),
                subtitle: tr('За выбранный период трат нет. Выберите другой период.'),
              ),
            )
          else
            for (final MapEntry(key: cat, value: amount) in sortedBreakdown)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(cat.icon, color: AppColors.ink(cat.color), size: 22),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            cat.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, color: AppColors.textPrimary),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(amount / totalExpense * 100).round()}%',
                          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          CurrencyFormatter.format(amount),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: amount / totalExpense,
                        minHeight: 6,
                        backgroundColor: AppColors.surface,
                        valueColor: AlwaysStoppedAnimation(cat.color),
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 24),
          SpendingCalendar(controller: controller),
          const SizedBox(height: 28),
          BudgetLimitsSection(controller: controller),
          const SizedBox(height: 100),
        ],
      ),
    );
  }
}
