import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../models/debt.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../state/debt_book.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'debt_sheets.dart';
import 'transaction_success_overlay.dart';
import 'transaction_tile.dart';
import '../l10n/tr.dart';

/// Transactions, one under another. Each can be opened, edited, repeated with a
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
          persist: false,
          content: Text(
            tr('«{0}» в архиве', [tx.title]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: tr('Вернуть'),
            onPressed: () {
              HapticFeedback.mediumImpact();
              controller.restoreTransaction(tx.id);
            },
          ),
          duration: const Duration(seconds: 4),
        ),
      );
  }

  void _join(BuildContext context, Transaction tx, Transaction other) {
    HapticFeedback.mediumImpact();
    controller.joinAsTransfer(tx, other);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(tr('Теперь это перевод: не трата и не доход')),
          action: SnackBarAction(
            label: tr('Вернуть'),
            onPressed: () => controller.splitTransfer(tx, other),
          ),
          duration: const Duration(seconds: 5),
        ),
      );
  }

  void _withdraw(BuildContext context, Transaction tx) {
    if (!controller.turnIntoWithdrawal(tx.id)) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(tr('Деньги теперь в «Наличных», это не трата')),
          action: SnackBarAction(label: tr('Вернуть'), onPressed: () => controller.undoWithdrawal(tx)),
        ),
      );
  }

  Future<void> _debt(BuildContext context, Transaction tx, Debt? debt) async {
    if (debt != null) return DebtSheet.show(context, controller, debt.id);
    final messenger = ScaffoldMessenger.of(context);
    final added = await AddDebtSheet.show(context, controller, transaction: tx);
    if (added == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(
            added.due == null || !DebtBook.reminderAt(added.due!).isAfter(DateTime.now())
                ? tr('Долг записан: {0}', [added.person])
                : tr('Долг записан: {0}, напомним {1}', [
                    added.person,
                    AppDateFormatter.formatDayMonth(added.due!),
                  ]),
          ),
          action: SnackBarAction(label: tr('Отменить'), onPressed: () => controller.debts.remove(added.id)),
        ),
      );
  }

  void _repeat(BuildContext context, Transaction tx, String bankName) {
    controller.duplicateTransaction(tx);
    TransactionSuccessOverlay.show(
      context,
      title: tr('Операция повторена'),
      amount: tx.amount,
      bankName: bankName,
      isIncome: tx.type == TransactionType.income,
      isTransfer: tx.type == TransactionType.transfer,
      category: controller.getCategoryById(tx.categoryId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [for (final tx in transactions) _buildTile(context, tx)],
    );
  }

  Widget _buildTile(BuildContext context, Transaction tx) {
    final account = controller.getAccountById(tx.accountId);
    final other = controller.counterpartOf(tx);
    return TransactionTile(
      key: ValueKey(tx.id),
      transaction: tx,
      category: controller.getCategoryById(tx.categoryId),
      onJoin: other == null ? null : () => _join(context, tx, other),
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
      onWithdrawal: tx.type != TransactionType.expense || account?.type == AccountType.cash
          ? null
          : () => _withdraw(context, tx),
      debts: controller.debts.ofTransaction(tx.id),
      onDebt: (debt) => _debt(context, tx, debt),
      onDebts: (names, part) {
        for (final name in names) {
          controller.debts.add(
            person: name,
            amount: part,
            isMine: false,
            note: tx.title,
            date: tx.date,
            transactionId: tx.id,
          );
        }
      },
      onCategoryChanged: (id) => controller.updateTransactionCategory(tx.id, id),
      strayCount: (id) => controller.strayPayments(tx.id, id).length,
      onMoveStray: (id) => controller.moveStrayPayments(tx.id, id),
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
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    AppDateFormatter.formatShortDate(transactions.first.date),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (spent > 0)
                  Text(
                    CurrencyFormatter.shown(-spent, showSign: true),
                    style: TextStyle(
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
