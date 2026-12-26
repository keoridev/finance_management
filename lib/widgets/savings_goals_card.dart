import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/savings_goal.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/sound_player.dart';
import 'glass_container.dart';
import 'transaction_success_overlay.dart';
import '../l10n/tr.dart';

class SavingsGoalsCard extends StatelessWidget {
  final FinanceController controller;

  const SavingsGoalsCard({super.key, required this.controller});

  void _showInsufficientFunds(
    BuildContext context, {
    required String bankName,
    required double balance,
    required double amount,
  }) {
    HapticFeedback.heavyImpact();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Не хватает денег')),
        content: Text(
          tr('На счёте {0} {1}. '
          'До {2} не хватает '
          '{3}.', [bankName, CurrencyFormatter.shownBalance(balance), CurrencyFormatter.shown(amount), CurrencyFormatter.shown(amount - balance)]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('Понятно')),
          ),
        ],
      ),
    );
  }

  void _showDepositModal(BuildContext context, SavingsGoal goal) {
    final amountCtrl = TextEditingController(text: '1000');
    String selectedAccId = controller.accounts.first.id;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) {
          final account = controller.getAccountById(selectedAccId);
          final currentInputAmt = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0.0;
          final isShort = (account != null && currentInputAmt > account.balance);

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.textPrimary.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr('Пополнить: {0}', [tr(goal.title)]),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr('Накоплено: {0} из {1}', [CurrencyFormatter.shown(goal.currentAmount), CurrencyFormatter.shown(goal.targetAmount)]),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Account Selector
                    Text(
                      tr('Списать со счета'),
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 42,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: controller.accounts.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          final acc = controller.accounts[idx];
                          final isSelected = acc.id == selectedAccId;
                          return InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => selectedAccId = acc.id);
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppColors.textPrimary
                                    : AppColors.textPrimary.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    acc.type.icon,
                                    size: 14,
                                    color: isSelected ? Colors.black : acc.color,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    acc.bankName,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                      color: isSelected ? Colors.black : AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    CurrencyFormatter.shownBalance(acc.balance),
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                                      color: isSelected ? Colors.black54 : AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Amount Field
                    GlassContainer(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      borderRadius: BorderRadius.circular(14),
                      surfaceColor: AppColors.textPrimary.withValues(alpha: 0.05),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: amountCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              autofocus: true,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: '0',
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          Text(
                            'сом',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.iosGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Account balance hint
                    if (account != null)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            tr('На счете: {0}', [CurrencyFormatter.shownBalance(account.balance)]),
                            style: TextStyle(
                              fontSize: 13,
                              color: isShort ? AppColors.expense : AppColors.textMuted,
                              fontWeight: isShort ? FontWeight.w600 : FontWeight.normal,
                            ),
                          ),
                          if (isShort)
                            Text(
                              tr('Не хватает: {0}', [CurrencyFormatter.shown(currentInputAmt - account.balance)]),
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.expense,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    const SizedBox(height: 18),

                    // Confirm Button
                    GlassContainer(
                      height: 52,
                      borderRadius: BorderRadius.circular(16),
                      surfaceColor: isShort ? AppColors.surfaceElevated : AppColors.iosBlue,
                      onTap: () {
                        final amt = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0.0;
                        if (amt <= 0) return;

                        if (account == null || account.balance < amt) {
                          _showInsufficientFunds(
                            ctx,
                            bankName: account?.bankName ?? tr('Счет'),
                            balance: account?.balance ?? 0.0,
                            amount: amt,
                          );
                          return;
                        }

                        final ok = controller.depositToGoal(
                          goalId: goal.id,
                          amount: amt,
                          fromAccountId: selectedAccId,
                        );

                        if (ok) {
                          SoundPlayer.playAtmSound();
                          Navigator.of(ctx).pop();
                          TransactionSuccessOverlay.show(
                            context,
                            title: tr('В копилку: {0}', [tr(goal.title)]),
                            amount: amt,
                            bankName: account.bankName,
                            isIncome: false,
                          );
                        }
                      },
                      child: Center(
                        child: Text(
                          isShort ? tr('Не хватает денег') : tr('Пополнить цель'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isShort ? AppColors.expense : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showAddGoalModal(BuildContext context) {
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr('Новая цель накопления'),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  style: TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AppColors.textPrimary.withValues(alpha: 0.05),
                    labelText: tr('Название цели'),
                    hintText: tr('Например: Поездка на Иссык-Куль'),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.1)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: targetCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AppColors.textPrimary.withValues(alpha: 0.05),
                    labelText: tr('Целевая сумма'),
                    suffixText: 'сом',
                    hintText: '50 000',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.1)),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                GlassContainer(
                  height: 52,
                  borderRadius: BorderRadius.circular(16),
                  surfaceColor: AppColors.iosBlue,
                  onTap: () {
                    final title = titleCtrl.text.trim();
                    final target = double.tryParse(targetCtrl.text.replaceAll(',', '.')) ?? 0.0;
                    if (title.isNotEmpty && target > 0) {
                      controller.addSavingsGoal(
                        title: title,
                        targetAmount: target,
                        icon: Icons.savings_rounded,
                        color: AppColors.iosPurple,
                      );
                      Navigator.of(ctx).pop();
                    }
                  },
                  child: Center(
                    child: Text(
                      tr('Создать цель'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final goals = controller.savingsGoals;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                tr('Цели и копилка'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 12),
            InkWell(
              onTap: () => _showAddGoalModal(context),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.textPrimary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.add, size: 13, color: AppColors.textPrimary),
                    SizedBox(width: 4),
                    Text(
                      tr('Новая цель'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: goals.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final goal = goals[index];
            final pct = (goal.progress * 100).toInt();

            return GlassContainer(
              padding: const EdgeInsets.fromLTRB(16, 16, 18, 16),
              borderRadius: BorderRadius.circular(18),
              surfaceColor: AppColors.surface.withValues(alpha: 0.65),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: goal.color.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(goal.icon, size: 18, color: AppColors.ink(goal.color)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(goal.title),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tr('{0} из {1}', [CurrencyFormatter.shown(goal.currentAmount), CurrencyFormatter.shown(goal.targetAmount)]),
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: InkWell(
                          onTap: () => _showDepositModal(context, goal),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.34),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                tr('Пополнить'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.onHoney,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Progress Bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: goal.progress,
                      minHeight: 6,
                      backgroundColor: AppColors.textPrimary.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation<Color>(goal.color),
                    ),
                  ),
                  const SizedBox(height: 6),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '$pct%',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink(goal.color),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          tr('Осталось {0}', [CurrencyFormatter.shown(goal.targetAmount - goal.currentAmount)]),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
