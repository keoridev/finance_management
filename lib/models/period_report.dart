import 'dart:math' as math;
import 'transaction.dart';
import 'transaction_type.dart';

/// What happened in a month or in a year.
class PeriodReport {
  final DateTime from;
  final bool isYear;

  /// The first moment after the period.
  final DateTime end;
  final double spent;
  final double income;
  final int count;

  /// Spending of every day of the month or of every month of the year.
  final List<double> parts;

  /// How many of [parts] have begun.
  final int begun;

  /// By the id of the category, the largest first.
  final Map<String, double> byCategory;

  /// The same stretch of the period before. For the current month it ends on
  /// the same day, so that half a month is not compared with a whole one.
  final double before;
  final Map<String, double> beforeByCategory;

  /// The largest expenses, no more than five.
  final List<Transaction> largest;

  const PeriodReport._({
    required this.from,
    required this.isYear,
    required this.end,
    required this.spent,
    required this.income,
    required this.count,
    required this.parts,
    required this.begun,
    required this.byCategory,
    required this.before,
    required this.beforeByCategory,
    required this.largest,
  });

  double get net => income - spent;
  bool get isEmpty => count == 0;

  /// Days or months that have begun and cost nothing.
  int get free => parts.take(begun).where((v) => v == 0).length;

  /// The most expensive day or month, null when nothing was spent.
  int? get peak {
    if (spent <= 0) return null;
    var best = 0;
    for (var i = 1; i < parts.length; i++) {
      if (parts[i] > parts[best]) best = i;
    }
    return best;
  }

  DateTime dateOf(int part) =>
      isYear ? DateTime(from.year, part + 1) : DateTime(from.year, from.month, part + 1);

  /// How much more was spent than before, 0.2 for a fifth. Null when there is
  /// nothing to compare with.
  double? get change => before <= 0 ? null : (spent - before) / before;

  factory PeriodReport.of(
    Iterable<Transaction> transactions, {
    required DateTime month,
    required bool isYear,
    required DateTime now,
    String? accountId,
  }) {
    final from = isYear ? DateTime(month.year) : DateTime(month.year, month.month);
    final end = isYear ? DateTime(month.year + 1) : DateTime(month.year, month.month + 1);
    final previous = isYear ? DateTime(month.year - 1) : DateTime(month.year, month.month - 1);
    final isCurrent = !now.isBefore(from) && now.isBefore(end);
    final length = isYear ? 12 : DateTime(month.year, month.month + 1, 0).day;

    // Up to the same moment, but never past the end of a shorter month.
    var cut = from;
    if (isCurrent) {
      final last = DateTime(previous.year, isYear ? now.month + 1 : previous.month + 1, 0).day;
      cut = DateTime(
        previous.year,
        isYear ? now.month : previous.month,
        math.min(now.day, last),
        now.hour,
        now.minute,
        59,
      );
    }

    var income = 0.0, spent = 0.0, before = 0.0, count = 0;
    final parts = List.filled(length, 0.0);
    final byCategory = <String, double>{};
    final beforeByCategory = <String, double>{};
    final expenses = <Transaction>[];
    for (final t in transactions) {
      if (accountId != null && t.accountId != accountId) continue;
      if (!t.date.isBefore(from) && t.date.isBefore(end)) {
        if (t.type != TransactionType.transfer) count++;
        if (t.type == TransactionType.income) income += t.amount;
        if (t.type != TransactionType.expense) continue;
        spent += t.amount;
        parts[(isYear ? t.date.month : t.date.day) - 1] += t.amount;
        byCategory.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
        expenses.add(t);
      } else if (t.type == TransactionType.expense && !t.date.isBefore(previous) && t.date.isBefore(cut)) {
        before += t.amount;
        beforeByCategory.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
      }
    }
    expenses.sort((a, b) => b.amount.compareTo(a.amount));
    final sorted = byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return PeriodReport._(
      from: from,
      isYear: isYear,
      end: end,
      spent: spent,
      income: income,
      count: count,
      parts: parts,
      begun: now.isBefore(from)
          ? 0
          : !isCurrent
          ? length
          : isYear
          ? now.month
          : now.day,
      byCategory: Map.fromEntries(sorted),
      before: before,
      beforeByCategory: beforeByCategory,
      largest: expenses.take(5).toList(),
    );
  }
}
