import 'transaction.dart';
import 'transaction_type.dart';

/// What the capybara does when something happens to the money. The later one is
/// the more important: one act is played, not a row of them.
enum CapybaraReaction {
  /// Drops the mandarin.
  largeExpense,

  /// Dances: a debt is closed or a goal is reached.
  joy,

  /// Jumps and catches a coin.
  salary;

  /// Null when [tx] is an ordinary one or happened long ago. [all] is the whole
  /// history, [tx] may be in it.
  static CapybaraReaction? to(Transaction tx, List<Transaction> all, DateTime now) {
    if (now.difference(tx.date).inHours.abs() > 72) return null;
    if (tx.type == TransactionType.income && tx.categoryId == 'cat_salary') return salary;
    return isLarge(tx, all) ? largeExpense : null;
  }

  /// An expense is large when it takes more than three usual days do. Nobody
  /// knows what is usual before a week of records.
  static bool isLarge(Transaction tx, List<Transaction> all) {
    // Money put into a savings goal is not lost.
    if (tx.type != TransactionType.expense || tx.toAccountId != null || tx.amount < 500) return false;
    final from = tx.date.subtract(const Duration(days: 30));
    var sum = 0.0;
    var count = 0;
    var first = tx.date;
    for (final t in all) {
      if (t.id == tx.id || t.type != TransactionType.expense || t.toAccountId != null) continue;
      if (t.date.isBefore(from) || t.date.isAfter(tx.date)) continue;
      sum += t.amount;
      count++;
      if (t.date.isBefore(first)) first = t.date;
    }
    final days = tx.date.difference(first).inDays;
    return days >= 7 && count >= 5 && tx.amount > sum / days * 3;
  }
}
