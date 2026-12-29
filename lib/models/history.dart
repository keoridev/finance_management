import 'dart:math' as math;
import 'transaction.dart';
import 'transaction_type.dart';

/// From [from] up to, but not including, [end].
typedef DateSpan = ({DateTime from, DateTime end});

enum HistoryScale { month, week, all }

/// The time the history shows: a month, a week or everything.
class HistoryPeriod {
  final HistoryScale scale;

  /// The first day, not used for [HistoryScale.all].
  final DateTime from;

  HistoryPeriod.month(DateTime date) : scale = HistoryScale.month, from = DateTime(date.year, date.month);

  HistoryPeriod.week(DateTime date)
    : scale = HistoryScale.week,
      from = DateTime(date.year, date.month, date.day - date.weekday + 1);

  HistoryPeriod.all() : scale = HistoryScale.all, from = DateTime(1);

  DateTime get end => switch (scale) {
    HistoryScale.month => DateTime(from.year, from.month + 1),
    HistoryScale.week => DateTime(from.year, from.month, from.day + 7),
    HistoryScale.all => DateTime(9999),
  };

  HistoryPeriod shifted(int by) => switch (scale) {
    HistoryScale.month => HistoryPeriod.month(DateTime(from.year, from.month + by)),
    HistoryScale.week => HistoryPeriod.week(DateTime(from.year, from.month, from.day + 7 * by)),
    HistoryScale.all => this,
  };

  bool contains(DateTime date) => !date.isBefore(from) && date.isBefore(end);

  @override
  bool operator ==(Object other) => other is HistoryPeriod && other.scale == scale && other.from == from;

  @override
  int get hashCode => Object.hash(scale, from);
}

/// What the person has asked the history for.
class HistoryQuery {
  final HistoryPeriod period;
  final TransactionType? type;
  final Set<String> categoryIds;

  /// One bar of the chart, or null for all of them.
  final DateSpan? picked;

  /// Not null while the search is open. It looks through all the time.
  final String? words;

  const HistoryQuery({required this.period, this.type, this.categoryIds = const {}, this.picked, this.words});

  bool get isSearching => words != null;

  HistoryPeriod get shownPeriod => isSearching ? HistoryPeriod.all() : period;

  HistoryQuery withPeriod(HistoryPeriod period) =>
      HistoryQuery(period: period, type: type, categoryIds: categoryIds);

  HistoryQuery withType(TransactionType? type) =>
      HistoryQuery(period: period, type: type, categoryIds: categoryIds, picked: picked, words: words);

  HistoryQuery withPicked(DateSpan? picked) =>
      HistoryQuery(period: period, type: type, categoryIds: categoryIds, picked: picked, words: words);

  HistoryQuery withCategories(Set<String> ids) =>
      HistoryQuery(period: period, type: type, categoryIds: ids, picked: picked, words: words);

  /// Opens the search, changes its words, or closes it with null.
  HistoryQuery withWords(String? words) => HistoryQuery(
    period: period,
    type: type,
    categoryIds: categoryIds,
    // The bars are days outside the search and months in it.
    picked: isSearching == (words != null) ? picked : null,
    words: words,
  );
}

/// The operations that answer a [HistoryQuery], and their sums.
class History {
  final double spent;
  final double income;

  /// The spending, or the income when only it is shown, of each of [spans].
  final List<double> bars;
  final List<DateSpan> spans;

  /// By days, the newest first.
  final List<List<Transaction>> days;

  /// The categories met in the period, the largest sum first.
  final Map<String, double> categories;

  /// How many operations the filter leaves.
  final int count;

  const History._({
    required this.spent,
    required this.income,
    required this.bars,
    required this.spans,
    required this.days,
    required this.categories,
    required this.count,
  });

  /// More months than this do not fit under a finger.
  static const int maxMonths = 24;

  /// [transactions] have to be sorted, the newest first.
  factory History.of(
    List<Transaction> transactions,
    HistoryQuery query, {
    required DateTime now,
    String? accountId,
    String Function(Transaction tx)? textOf,
  }) {
    final period = query.shownPeriod;
    // The parts of a local date are slow to ask for: only whole dates are compared.
    final from = period.from, end = period.end;
    final words = _wordsOf(query.words ?? '');
    final found = <Transaction>[];
    final categories = <String, double>{};
    for (final tx in transactions) {
      if (tx.date.isBefore(from)) break;
      if (!tx.date.isBefore(end)) continue;
      if (accountId != null && tx.accountId != accountId && tx.toAccountId != accountId) continue;
      if (words.isNotEmpty && !_matches(tx, words, textOf?.call(tx) ?? '')) continue;
      if (query.type == null || tx.type == query.type) {
        categories[tx.categoryId] = (categories[tx.categoryId] ?? 0) + tx.amount;
      }
      if (query.categoryIds.isEmpty || query.categoryIds.contains(tx.categoryId)) found.add(tx);
    }

    final spans = _spansOf(period, transactions, now);
    final bars = List.filled(spans.length, 0.0);
    final barType = query.type ?? TransactionType.expense;
    var spent = 0.0, income = 0.0, count = 0;
    final days = <List<Transaction>>[];
    final picked = query.picked;
    var bar = spans.length - 1;
    DateTime? dayBegins;
    for (final tx in found) {
      if (tx.type == barType) {
        while (bar >= 0 && tx.date.isBefore(spans[bar].from)) {
          bar--;
        }
        if (bar >= 0) bars[bar] += tx.amount;
      }
      if (picked != null && (tx.date.isBefore(picked.from) || !tx.date.isBefore(picked.end))) continue;
      if (tx.type == TransactionType.expense) spent += tx.amount;
      if (tx.type == TransactionType.income) income += tx.amount;
      if (query.type != null && tx.type != query.type) continue;
      count++;
      if (dayBegins == null || tx.date.isBefore(dayBegins)) {
        days.add([]);
        dayBegins = DateTime(tx.date.year, tx.date.month, tx.date.day);
      }
      days.last.add(tx);
    }

    return History._(
      spent: spent,
      income: income,
      bars: bars,
      spans: spans,
      days: days,
      categories: Map.fromEntries(categories.entries.toList()..sort((a, b) => b.value.compareTo(a.value))),
      count: count,
    );
  }

  /// The height of each bar from 0 to 1, and whether it is cut. One rent must
  /// not flatten all the other days.
  static List<({double height, bool isCut})> heightsOf(List<double> bars) {
    final some = [
      for (final b in bars)
        if (b > 0) b,
    ]..sort();
    if (some.isEmpty) return [for (final _ in bars) (height: 0, isCut: false)];
    final usual = some[(some.length - 1) ~/ 2];
    final top = some.last > usual * 6 ? usual * 4 : some.last;
    return [for (final b in bars) (height: math.min(1, b / top), isCut: b > top * 1.001)];
  }

  static List<DateSpan> _spansOf(HistoryPeriod period, List<Transaction> transactions, DateTime now) {
    final from = period.from;
    switch (period.scale) {
      case HistoryScale.month || HistoryScale.week:
        final count = period.scale == HistoryScale.week ? 7 : DateTime(from.year, from.month + 1, 0).day;
        return [
          for (var i = 0; i < count; i++)
            (from: DateTime(from.year, from.month, from.day + i), end: DateTime(from.year, from.month, from.day + i + 1)),
        ];
      case HistoryScale.all:
        if (transactions.isEmpty) return const [];
        final first = transactions.last.date;
        final last = transactions.first.date.isAfter(now) ? transactions.first.date : now;
        final months = (last.year - first.year) * 12 + last.month - first.month + 1;
        return [
          for (var i = math.min(months, maxMonths) - 1; i >= 0; i--)
            (from: DateTime(last.year, last.month - i), end: DateTime(last.year, last.month - i + 1)),
        ];
    }
  }

  static String _plain(String text) => text.toLowerCase().replaceAll('ё', 'е');

  static final _spaces = RegExp(r'\s+');
  static final _thousands = RegExp(r'(?<=\d)\s(?=\d{3}(?:\D|$))');
  static final _number = RegExp(r'^\d+(?:[.,]\d{1,2})?$');

  static List<String> _wordsOf(String words) => [
    for (final word in _plain(words).replaceAll(_thousands, '').split(_spaces))
      if (word.isNotEmpty) word,
  ];

  /// Every word has to be there: in the text, or as the beginning of the sum.
  static bool _matches(Transaction tx, List<String> words, String more) {
    final text = _plain('${tx.title}\n${tx.note ?? ''}\n${tx.comment ?? ''}\n$more');
    return words.every(
      (word) =>
          text.contains(word) ||
          _number.hasMatch(word) && tx.amount.toStringAsFixed(2).startsWith(word.replaceAll(',', '.')),
    );
  }
}
