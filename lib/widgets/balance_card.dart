import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'animated_currency_text.dart';
import 'felt_ornament.dart';

/// The honey felt panel with the balance: the one loud element of the app.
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
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.onHoney,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedCurrencyText(
                    amount: totalBalance,
                    style: const TextStyle(
                      fontFamily: AppTheme.displayFont,
                      color: AppColors.onHoney,
                      fontSize: 36,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: FeltOrnament(color: AppColors.capybaraCopper),
          ),
          Container(
            color: AppColors.capybaraCopper,
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  periodLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.onHoney,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _buildFlow('Доходы', periodIncome)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildFlow('Расходы', -periodExpense.abs())),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlow(String label, double amount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.onHoney, fontSize: 13),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCurrencyText(
            amount: amount,
            showSign: true,
            style: const TextStyle(
              color: AppColors.onHoney,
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
