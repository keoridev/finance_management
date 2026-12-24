import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';
import 'transaction_success_overlay.dart';
import 'transaction_tile.dart';

/// Transactions on one surface. Each can be opened, edited, repeated with a
/// swipe right and archived with a swipe left.
class TransactionGroup extends StatelessWidget {
  final FinanceController controller;
  final List<Transaction> transactions;
  final bool showDate;

  const TransactionGroup({
    super.key,
    required this.controller,
    required this.transactions,
    this.showDate = false,
  });

  void _archive(BuildContext context, Transaction tx) {
    controller.deleteTransaction(tx.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '«${tx.title}» в архиве',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: 'Вернуть',
            onPressed: () {
              HapticFeedback.mediumImpact();
              controller.restoreTransaction(tx.id);
            },
          ),
          duration: const Duration(seconds: 4),
        ),
      );
  }

  void _repeat(BuildContext context, Transaction tx, String bankName) {
    controller.duplicateTransaction(tx);
    TransactionSuccessOverlay.show(
      context,
      title: 'Операция повторена',
      amount: tx.amount,
      bankName: bankName,
      isIncome: tx.type == TransactionType.income,
    );
  }

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final tx in transactions) _buildTile(context, tx),
        ],
      ),
    );
  }

  Widget _buildTile(BuildContext context, Transaction tx) {
    final account = controller.getAccountById(tx.accountId);
    return TransactionTile(
      key: ValueKey(tx.id),
      transaction: tx,
      category: controller.getCategoryById(tx.categoryId),
      account: account,
      showDate: showDate,
      onDelete: () => _archive(context, tx),
      onDuplicate: () => _repeat(context, tx, account?.bankName ?? ''),
      onAmountChanged: (amount) =>
          controller.updateTransactionAmount(tx.id, amount),
      categories: [
        for (final c in controller.categories)
          if (c.type == tx.type) c,
      ],
      photoPath: controller.photoOf(tx.id),
      onCommentChanged: (text) => controller.updateTransactionComment(tx.id, text),
      onPhotoChanged: (path) async {
        final isDone = await controller.setTransactionPhoto(tx.id, path);
        return (isDone, controller.photoOf(tx.id));
      },
      onCategoryChanged: (id) => controller.updateTransactionCategory(tx.id, id),
    );
  }
}

/// A day of the history: its date, what was spent, and the transactions.
class TransactionDay extends StatelessWidget {
  final FinanceController controller;
  final List<Transaction> transactions;

  const TransactionDay({
    super.key,
    required this.controller,
    required this.transactions,
  });

  /// Splits transactions sorted by date into days.
  static List<List<Transaction>> split(List<Transaction> transactions) {
    final days = <List<Transaction>>[];
    for (final tx in transactions) {
      if (days.isEmpty || !DateUtils.isSameDay(days.last.first.date, tx.date)) {
        days.add([]);
      }
      days.last.add(tx);
    }
    return days;
  }

  @override
  Widget build(BuildContext context) {
    final spent = transactions
        .where((t) => t.type == TransactionType.expense)
        .fold(0.0, (sum, t) => sum + t.amount);

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    AppDateFormatter.formatShortDate(transactions.first.date),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (spent > 0)
                  Text(
                    CurrencyFormatter.formatExact(-spent, showSign: true),
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          TransactionGroup(controller: controller, transactions: transactions),
        ],
      ),
    );
  }
}
