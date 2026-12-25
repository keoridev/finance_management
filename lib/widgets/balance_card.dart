import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'animated_currency_text.dart';
import 'felt_ornament.dart';

/// The balance and the month, divided by the felt ornament.
class BalanceCard extends StatelessWidget {
  final double totalBalance;
  final double periodIncome;
  final double periodExpense;
  final String periodLabel;
  final String title;

  const BalanceCard({
    super.key,
    required this.totalBalance,
    required this.periodIncome,
    required this.periodExpense,
    required this.periodLabel,
    this.title = 'Общий баланс',
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCurrencyText(
            amount: totalBalance,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 40,
              fontWeight: FontWeight.w700,
              letterSpacing: -1.2,
            ),
          ),
        ),
        const SizedBox(height: 12),
        FeltOrnament(color: AppColors.primary),
        const SizedBox(height: 14),
        Text(
          periodLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: _buildFlow('Доходы', periodIncome)),
            const SizedBox(width: 16),
            Expanded(child: _buildFlow('Расходы', -periodExpense.abs())),
          ],
        ),
      ],
    );
  }

  Widget _buildFlow(String label, double amount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCurrencyText(
            amount: amount,
            showSign: true,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    );
  }
}
