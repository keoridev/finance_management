import 'package:flutter/material.dart';
import '../models/category_budget.dart';
import '../models/transaction_category.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';
import '../l10n/tr.dart';

class BudgetProgressCard extends StatelessWidget {
  final CategoryBudget budget;
  final TransactionCategory category;
  final double spent;
  final VoidCallback? onTap;

  const BudgetProgressCard({
    super.key,
    required this.budget,
    required this.category,
    required this.spent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = budget.monthlyLimit > 0 ? (spent / budget.monthlyLimit) : 0.0;
    final progress = ratio.clamp(0.0, 1.0);
    final isExceeded = spent > budget.monthlyLimit;
    final isWarning = !isExceeded && ratio >= 0.70;
    final remaining = budget.monthlyLimit - spent;

    final progressColor = isExceeded
        ? AppColors.expense
        : (isWarning ? AppColors.iosOrange : category.color);

    return GlassContainer(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(vertical: 8),
      borderRadius: BorderRadius.circular(12),
      surfaceColor: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(category.icon, color: AppColors.ink(category.color), size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  category.name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFormatter.format(spent),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isExceeded ? AppColors.expense : AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    tr('из {0}', [CurrencyFormatter.format(budget.monthlyLimit)]),
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: AppColors.textPrimary.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
            ),
          ),
          const SizedBox(height: 8),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('{0}% израсходовано', [(ratio * 100).toInt()]),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isWarning ? FontWeight.w600 : FontWeight.w400,
                  color: isExceeded
                      ? AppColors.expense
                      : (isWarning
                            ? AppColors.iosOrange
                            : AppColors.textPrimary.withValues(alpha: 0.45)),
                ),
              ),
              Text(
                isExceeded
                    ? tr('Превышен на {0}', [CurrencyFormatter.format(remaining.abs())])
                    : tr('Осталось {0}', [CurrencyFormatter.format(remaining)]),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isExceeded
                      ? AppColors.expense
                      : (isWarning ? AppColors.iosOrange : AppColors.income),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
