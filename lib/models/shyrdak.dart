import 'transaction.dart';
import 'transaction_type.dart';

/// One day sewn into the rug.
class RugPiece {
  /// The categories that took the most money, the largest first. Empty for a
  /// day without spending.
  final List<String> categories;
  final double spent;

  /// How large the pattern is: 0 without spending, 3 for an expensive day.
  final int size;

  const RugPiece({this.categories = const [], this.spent = 0, this.size = 0});
}

/// A month as a felt rug: every day sews on a piece of the colour of what was
/// bought. It is counted from the operations, so there is nothing to keep.
class Shyrdak {
  /// Its first day.
  final DateTime month;

  /// One for every day; null for the days to come and before the first record.
  final List<RugPiece?> pieces;

  /// The categories of the month, the largest first.
  final List<String> categories;

  /// Whether the month is over.
  final bool isDone;

  const Shyrdak({required this.month, required this.pieces, required this.categories, required this.isDone});

  int get sewn => pieces.where((p) => p != null).length;
  bool get isEmpty => categories.isEmpty;

  /// The last piece, sewn on just now.
  int get last => pieces.lastIndexWhere((p) => p != null);

  static const _notSpending = {'cat_savings'};

  /// [transactions] come with the newest first.
  factory Shyrdak.of(List<Transaction> transactions, DateTime month, DateTime now) {
    final from = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final before = DateTime(month.year, month.month - 2);
    final days = [for (var i = 0; i < DateTime(month.year, month.month + 1, 0).day; i++) <String, double>{}];
    final all = <String, double>{};
    final earlier = <DateTime, double>{};
    for (final t in transactions) {
      if (t.date.isBefore(before)) break;
      if (t.type != TransactionType.expense || _notSpending.contains(t.categoryId)) continue;
      if (t.date.isBefore(from)) {
        final day = DateTime(t.date.year, t.date.month, t.date.day);
        earlier.update(day, (v) => v + t.amount, ifAbsent: () => t.amount);
      } else if (t.date.isBefore(end)) {
        days[t.date.day - 1].update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
        all.update(t.categoryId, (v) => v + t.amount, ifAbsent: () => t.amount);
      }
    }

    // Compared with the two months before, so that a piece does not change
    // after it is sewn on.
    final sums = [for (final d in days) if (d.isNotEmpty) _sum(d)];
    final usual = _middle(earlier.length >= 10 ? earlier.values.toList() : sums);

    final first = transactions.isEmpty ? now : transactions.last.date;
    final firstDay = DateTime(first.year, first.month, first.day);
    return Shyrdak(
      month: from,
      isDone: !now.isBefore(end),
      categories: _largest(all),
      pieces: [
        for (final (i, day) in days.indexed)
          if (DateTime(from.year, from.month, i + 1) case final date
              when date.isAfter(now) || date.isBefore(firstDay))
            null
          else if (day.isEmpty)
            const RugPiece()
          else
            RugPiece(
              categories: _largest(day),
              spent: _sum(day),
              size: _sum(day) < usual * 0.6
                  ? 1
                  : _sum(day) <= usual * 2
                  ? 2
                  : 3,
            ),
      ],
    );
  }

  static double _sum(Map<String, double> day) => day.values.fold(0, (sum, v) => sum + v);

  static List<String> _largest(Map<String, double> sums) =>
      (sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((e) => e.key).toList();

  static double _middle(List<double> sums) => sums.isEmpty ? 0 : (sums..sort())[sums.length ~/ 2];
}
