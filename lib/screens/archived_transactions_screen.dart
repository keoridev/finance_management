import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/glass_container.dart';
import '../l10n/tr.dart';

/// Screen displaying all archived (deleted) transactions with 1-tap restore capabilities.
class ArchivedTransactionsScreen extends StatelessWidget {
  final FinanceController controller;

  const ArchivedTransactionsScreen({super.key, required this.controller});

  void _confirmClearArchive(BuildContext context) {
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.15)),
        ),
        title: Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: AppColors.expense, size: 24),
            SizedBox(width: 10),
            Text(
              tr('Очистить весь архив?'),
              style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Text(
          tr('Все удалённые операции будут стёрты навсегда. Балансы счетов не изменятся.'),
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('Отмена'), style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: AppColors.onTone,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              controller.clearArchive();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  content: Text(tr('Архив полностью очищен'), style: TextStyle(color: AppColors.textPrimary)),
                ),
              );
            },
            child: Text(tr('Очистить'), style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _confirmDeletePermanently(BuildContext context, Transaction tx) {
    HapticFeedback.selectionClick();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.15)),
        ),
        title: Text(
          tr('Удалить навсегда?'),
        ),
        content: Text(
          tr('Операция «{0}» ({1}) будет удалена навсегда.', [tx.title, CurrencyFormatter.format(tx.amount)]),
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('Отмена'), style: TextStyle(color: AppColors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.expense,
              foregroundColor: AppColors.onTone,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              controller.permanentlyDeleteTransaction(tx.id);
            },
            child: Text(tr('Удалить'), style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GlassBackgroundScaffold(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            tr('Архив операций'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: AppColors.textPrimary,
            ),
          ),
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: AppColors.textPrimary,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: [
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                if (controller.archivedTransactions.isEmpty) return const SizedBox.shrink();
                return TextButton.icon(
                  onPressed: () => _confirmClearArchive(context),
                  icon: Icon(Icons.delete_sweep_rounded, color: AppColors.expense, size: 18),
                  label: Text(
                    tr('Очистить'),
                    style: TextStyle(
                      color: AppColors.expense,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final archived = controller.archivedTransactions;

            if (archived.isEmpty) {
              return Center(
                child: EmptyStateView(
                  icon: Icons.inventory_2_outlined,
                  title: tr('Архив пуст'),
                  subtitle: tr('Сюда попадают операции, удалённые свайпом или вручную. '
                      'Вы всегда сможете вернуть их обратно в один тап.'),
                ),
              );
            }

            return ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                // Info Banner
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.restore_page_rounded,
                        color: AppColors.accentText,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('В архиве: {0} {1}', [archived.length, plural(archived.length, tr('операция'), tr('операции'), tr('операций'))]),
                              style: TextStyle(
                                color: AppColors.accentText,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr('При удалении свайпом сумма вернулась на баланс счета. '
                              'Нажмите «Вернуть», чтобы вернуть запись в историю.'),
                              style: TextStyle(
                                color: AppColors.textPrimary.withValues(alpha: 0.75),
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Transactions List
                ...archived.map((tx) => _buildArchivedTile(context, tx)),
                const SizedBox(height: 40),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildArchivedTile(BuildContext context, Transaction tx) {
    final category = controller.getCategoryById(tx.categoryId);
    final account = controller.getAccountById(tx.accountId);
    final isExpense = tx.type == TransactionType.expense;
    final catColor = category?.color ?? AppColors.iosBlue;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassContainer(
        borderRadius: BorderRadius.circular(18),
        surfaceColor: AppColors.surface.withValues(alpha: 0.65),
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                // Category Icon
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: catColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    category?.icon ?? Icons.category_rounded,
                    color: AppColors.ink(catColor),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),

                // Title & Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.title,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          if (account != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.textPrimary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                account.bankName,
                                style: TextStyle(
                                  color: AppColors.textPrimary.withValues(alpha: 0.7),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Text(
                            '${AppDateFormatter.formatShortDate(tx.date)}, ${AppDateFormatter.formatTime(tx.date)}',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Amount
                Text(
                  '${tx.type == TransactionType.transfer ? "" : isExpense ? "−" : "+"}${CurrencyFormatter.format(tx.amount)}',
                  style: TextStyle(
                    color: switch (tx.type) {
                      TransactionType.expense => AppColors.expense,
                      TransactionType.income => AppColors.income,
                      TransactionType.transfer => AppColors.textPrimary,
                    },
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: AppColors.surfaceElevated, height: 1),
            const SizedBox(height: 10),

            // Action Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // Permanent Delete
                TextButton.icon(
                  onPressed: () => _confirmDeletePermanently(context, tx),
                  icon: Icon(Icons.delete_outline_rounded, color: AppColors.textMuted, size: 16),
                  label: Text(
                    tr('Удалить'),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),

                // Restore Button
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.iosGreen.withValues(alpha: 0.18),
                    foregroundColor: AppColors.iosGreen,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: AppColors.iosGreen, width: 0.8),
                    ),
                  ),
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    controller.restoreTransaction(tx.id);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        content: Row(
                          children: [
                            Icon(Icons.check_circle_rounded, color: AppColors.iosGreen, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                tr('«{0}» возвращена в историю', [tx.title]),
                                style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        duration: const Duration(seconds: 3),
                      ),
                    );
                  },
                  icon: const Icon(Icons.restore_from_trash_rounded, size: 17),
                  label: Text(
                    tr('Восстановить'),
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
