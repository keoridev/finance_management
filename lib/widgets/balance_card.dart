import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'animated_currency_text.dart';
import 'felt_ornament.dart';
import 'som_coin.dart';
import '../l10n/tr.dart';

/// The balance and the month, divided by the felt ornament.
class BalanceCard extends StatelessWidget {
  final double totalBalance;
  final double periodIncome;
  final double periodExpense;
  /// Empty for the month that is named in the header.
  final String periodLabel;
  final String title;

  /// Shows or hides the sums. Null leaves out the eye.
  final VoidCallback? onToggleSums;

  /// On a coloured ground: one ink for everything, and the ornament belongs to
  /// the ground.
  final Color? ink;
  final AppAccent? coin;
  final bool hasFlows;

  BalanceCard on(Color ink, {required AppAccent coin, required bool hasFlows}) => BalanceCard(
    totalBalance: totalBalance,
    periodIncome: periodIncome,
    periodExpense: periodExpense,
    periodLabel: periodLabel,
    title: title,
    onToggleSums: onToggleSums,
    ink: ink,
    coin: coin,
    hasFlows: hasFlows,
  );

  Color get _quiet => ink?.withValues(alpha: 0.85) ?? AppColors.textSecondary;

  const BalanceCard({
    super.key,
    required this.totalBalance,
    required this.periodIncome,
    required this.periodExpense,
    required this.periodLabel,
    this.title = 'Общий баланс',
    this.onToggleSums,
    this.ink,
    this.coin,
    this.hasFlows = true,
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
          style: TextStyle(color: _quiet, fontSize: 15),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Flexible(
              child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCurrencyText(
            amount: totalBalance,
            isDisplay: true,
            sign: SomCoin(value: totalBalance, metal: coin),
            style: TextStyle(
              color: ink ?? AppColors.textPrimary,
              fontSize: 44,
              fontWeight: FontWeight.w700,
              letterSpacing: -1.2,
            ),
          ),
              ),
            ),
            if (onToggleSums != null)
              IconButton(
                onPressed: onToggleSums,
                tooltip: CurrencyFormatter.isHidden ? tr('Показать суммы') : tr('Скрыть суммы'),
                icon: Icon(
                  CurrencyFormatter.isHidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 22,
                  color: ink ?? AppColors.textMuted,
                ),
              ),
          ],
        ),
        if (ink == null) ...[
        const SizedBox(height: 12),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeOutCubic,
          builder: (context, drawn, _) => FeltOrnament(color: AppColors.primary, progress: drawn),
        ),
        ],
        if (hasFlows) ...[const SizedBox(height: 10), flows()],
      ],
    );
  }

  /// The income and the spending of the period.
  Widget flows() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (periodLabel.isNotEmpty) ...[
          Text(
            periodLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _quiet, fontSize: 14),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Expanded(child: _buildFlow(tr('Доходы'), periodIncome)),
            const SizedBox(width: 16),
            Expanded(child: _buildFlow(tr('Расходы'), -periodExpense.abs())),
          ],
        ),
      ],
    );

  Widget _buildFlow(String label, double amount) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: _quiet, fontSize: 14),
        ),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AnimatedCurrencyText(
            amount: amount,
            showSign: true,
            style: TextStyle(
              color: ink ?? AppColors.textPrimary,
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
