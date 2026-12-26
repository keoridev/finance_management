import 'savings_goal.dart';
import 'transaction.dart';
import 'transaction_type.dart';

/// When a goal is reached if the money goes on coming the way it did in the last
/// three months.
class GoalPace {
  /// Som in a day.
  final double perDay;
  final DateTime date;

  const GoalPace({required this.perDay, required this.date});

  /// Null while there is nothing to judge by: fewer than two deposits or less
  /// than a week, nothing put for three months, or the goal is reached.
  static GoalPace? of(SavingsGoal goal, List<Transaction> transactions, DateTime now) {
    final left = goal.targetAmount - goal.currentAmount;
    if (left <= 0) return null;
    final from = now.subtract(const Duration(days: 90));
    var sum = 0.0;
    var days = <DateTime>{};
    var first = now;
    for (final t in transactions) {
      if (t.toAccountId != goal.id || t.type != TransactionType.expense) continue;
      if (t.date.isBefore(from) || t.date.isAfter(now)) continue;
      sum += t.amount;
      days.add(DateTime(t.date.year, t.date.month, t.date.day));
      if (t.date.isBefore(first)) first = t.date;
    }
    final span = now.difference(first).inHours / 24;
    if (days.length < 2 || span < 7 || sum <= 0) return null;
    final perDay = sum / span;
    final wait = (left / perDay).ceil();
    // Nobody plans for thirty years with a savings jar.
    if (wait > 365 * 30) return null;
    return GoalPace(perDay: perDay, date: DateTime(now.year, now.month, now.day + wait));
  }
}
