import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../models/debt.dart';
import '../models/transaction.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'receipt_detail_modal.dart';
import 'split_bill_sheet.dart';
import 'swipe_question.dart';
import '../l10n/tr.dart';

class TransactionTile extends StatelessWidget {
  final Transaction transaction;
  final TransactionCategory? category;
  final Account? account;
  final VoidCallback? onDelete;
  final VoidCallback? onDuplicate;
  final VoidCallback? onTap;
  final bool Function(double amount)? onAmountChanged;
  final List<TransactionCategory> categories;
  final bool Function(String categoryId)? onCategoryChanged;
  final int Function(String categoryId)? strayCount;
  final int Function(String categoryId)? onMoveStray;
  final String? photoPath;
  final bool Function(String comment)? onCommentChanged;
  final PhotoChanged? onPhotoChanged;
  final DebtsOfFriends? onDebts;
  final VoidCallback? onWithdrawal;

  /// The accounts to choose from. The callback returns how many other payments
  /// of the same card went along, or null when nothing was moved.
  final List<Account> accounts;
  final int? Function(String accountId)? onAccountChanged;

  /// The debts this operation has begun or paid.
  final List<Debt> debts;

  /// Makes a debt of the operation, or opens the one that is there.
  final void Function(Debt? debt)? onDebt;

  /// Shows the date instead of the time, for lists not grouped by day.
  final bool showDate;

  /// Names the account next to the category.
  final bool showAccount;

  /// Offers to make one transfer of this and its other half.
  final VoidCallback? onJoin;

  const TransactionTile({
    super.key,
    required this.transaction,
    required this.category,
    required this.account,
    this.onDelete,
    this.onDuplicate,
    this.onTap,
    this.onAmountChanged,
    this.categories = const [],
    this.onCategoryChanged,
    this.strayCount,
    this.onMoveStray,
    this.photoPath,
    this.onCommentChanged,
    this.onPhotoChanged,
    this.onDebts,
    this.onWithdrawal,
    this.accounts = const [],
    this.onAccountChanged,
    this.debts = const [],
    this.onDebt,
    this.showDate = true,
    this.showAccount = false,
    this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final isExpense = transaction.type == TransactionType.expense;
    final isIncome = transaction.type == TransactionType.income;
    final catColor = category?.color ?? AppColors.catOther;
    final catIcon = category?.icon ?? Icons.category_rounded;

    // Strict color differentiation: Income strictly green, expenses neutral white
    final amountColor = isExpense
        ? AppColors.textPrimary
        : isIncome
            ? AppColors.income
            : AppColors.textPrimary;

    final canDelete = onDelete != null;
    final canDuplicate = onDuplicate != null;

    final dismissDirection = canDelete && canDuplicate
        ? DismissDirection.horizontal
        : canDelete
            ? DismissDirection.endToStart
            : canDuplicate
                ? DismissDirection.startToEnd
                : DismissDirection.none;

    return Dismissible(
      key: ValueKey('tx_${transaction.id}'),
      direction: dismissDirection,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          // Swipe right: Quick repeat / duplicate
          if (!await SwipeQuestion.ask(context, transaction, isDelete: false) || !context.mounted) return false;
          HapticFeedback.heavyImpact();
          onDuplicate?.call();
          return false; // Snap back smoothly after trigger
        } else if (direction == DismissDirection.endToStart) {
          // Swipe left: Delete
          if (!canDelete || !await SwipeQuestion.ask(context, transaction, isDelete: true)) return false;
          HapticFeedback.mediumImpact();
          return true; // Allow dismiss animation
        }
        return false;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          onDelete?.call();
        }
      },
      // Swipe Right Background (Repeat / Duplicate)
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        decoration: BoxDecoration(
          color: AppColors.income.withValues(alpha: 0.20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.replay_rounded, color: AppColors.income, size: 22),
            SizedBox(width: 8),
            Text(
              tr('Повторить'),
              style: TextStyle(
                color: AppColors.income,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
      // Swipe Left Background (Move to Archive)
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr('В архив'),
              style: TextStyle(
                color: AppColors.accentText,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.archive_outlined, color: AppColors.accentText, size: 22),
          ],
        ),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (onTap != null) {
            onTap!();
          } else {
            ReceiptDetailModal.show(
              context,
              transaction: transaction,
              category: category,
              account: account,
              onAmountChanged: onAmountChanged,
              categories: categories,
              onCategoryChanged: onCategoryChanged,
              strayCount: strayCount,
              onMoveStray: onMoveStray,
              photoPath: photoPath,
              onCommentChanged: onCommentChanged,
              onPhotoChanged: onPhotoChanged,
              onDebts: onDebts,
              onWithdrawal: onWithdrawal,
              accounts: accounts,
              onAccountChanged: onAccountChanged,
              debts: debts,
              onDebt: onDebt,
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: catColor.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(catIcon, color: AppColors.ink(catColor), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(transaction.title),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        category?.name ?? tr('Без категории'),
                        if (showAccount)
                          if (account case final account?) tr(account.name),
                      ].join(', '),
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (onJoin != null)
                      InkWell(
                        onTap: onJoin,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            tr('Это перевод между своими счетами?'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        ),
                      ),
                    if (debts.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          debts.any((d) => d.isOpen)
                              ? tr('Долг: {0}', [debts.where((d) => d.isOpen).map((d) => d.person).join(', ')])
                              : tr('Долг закрыт: {0}', [debts.map((d) => d.person).join(', ')]),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: debts.any((d) => d.isOpen) ? AppColors.secondaryText : AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    if (transaction.comment case final comment?)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          comment,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textLight,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              if (photoPath case final path?)
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(path),
                      width: 40,
                      height: 40,
                      cacheWidth: 160,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              const SizedBox(width: 10),
              // A long sum shrinks before it pushes the title out.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.45),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        CurrencyFormatter.shown(
                          isExpense ? -transaction.amount : transaction.amount,
                          showSign: isExpense || isIncome,
                        ),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: amountColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        showDate
                            ? AppDateFormatter.formatShortDate(transaction.date)
                            : AppDateFormatter.formatTime(transaction.date),
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
