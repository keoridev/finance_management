import 'dart:math' as math;
import '../services/subscription_finder.dart';
import 'recurring_payment.dart';
import 'transaction.dart';
import 'transaction_type.dart';

/// Whether the money lasts to the end of the month if it is spent as fast as
/// in the last weeks and nothing comes in.
class MoneyForecast {
  final double balance;

  /// Everyday spending: without the regular payments and the one-off purchases.
  final double perDay;

  /// The regular payments still due this month.
  final double upcoming;

  /// The last day of the month.
  final DateTime until;

  /// How many days [perDay] was counted from.
  final int days;

  /// Large purchases that are not expected to repeat.
  final List<Transaction> oneOffs;

  /// The money now and at the end of every day left, today first.
  final List<double> path;

  /// The day the money runs out, or null when it lasts.
  final DateTime? emptyOn;

  const MoneyForecast({
    required this.balance,
    required this.perDay,
    required this.upcoming,
    required this.until,
    required this.days,
    required this.oneOffs,
    required this.path,
    required this.emptyOn,
  });

  static const int _window = 30;

  /// Fewer days or purchases say nothing about habits.
  static const int minDays = 7;
  static const int _minExpenses = 5;

  bool get isEnough => emptyOn == null;
  int get daysLeft => path.length - 1;

  /// At the end of the month; below zero when it is not enough.
  double get left => path.last;

  /// What can be spent a day to make it to the end of the month.
  double get affordable => math.max(0, ((balance - upcoming) / daysLeft).floorToDouble());

  /// [transactions] come with the newest first. Null when too little is known.
  static MoneyForecast? of({
    required Iterable<Transaction> transactions,
    required double balance,
    required Iterable<RecurringPayment> payments,
    required DateTime now,
    Set<String> notEveryday = const {},
  }) {
    if (balance <= 0) return null;
    final today = DateTime(now.year, now.month, now.day);
    final from = DateTime(now.year, now.month, now.day - _window);
    final active = [for (final p in payments) if (p.isActive) p];

    var spentToday = 0.0;
    var first = today;
    final everyday = <Transaction>[];
    for (final t in transactions) {
      if (t.date.isBefore(from)) {
        first = from;
        break;
      }
      if (t.date.isBefore(first)) first = DateTime(t.date.year, t.date.month, t.date.day);
      if (t.type != TransactionType.expense || notEveryday.contains(t.categoryId)) continue;
      if (active.any((p) => SubscriptionFinder.isSame(p.title, t.title))) continue;
      if (t.date.isBefore(today)) {
        everyday.add(t);
      } else if (!t.date.isAfter(now)) {
        spentToday += t.amount;
      }
    }
    final days = _daysBetween(first, today);
    if (days < minDays || everyday.length < _minExpenses) return null;

    everyday.sort((a, b) => b.amount.compareTo(a.amount));
    var total = everyday.fold(0.0, (sum, t) => sum + t.amount);
    final oneOffs = <Transaction>[];
    while (oneOffs.length < 3 && everyday.length > _minExpenses && everyday.first.amount > total * 0.25) {
      total -= everyday.first.amount;
      oneOffs.add(everyday.removeAt(0));
    }
    final perDay = total / days;

    final end = DateTime(now.year, now.month + 1);
    final left = _daysBetween(today, end);
    final due = List.filled(left, 0.0);
    for (final p in active) {
      var date = p.nextDueDate;
      while (date.isBefore(end)) {
        // An overdue one is paid today.
        due[math.max(0, _daysBetween(today, date))] += p.amount;
        date = p.frequency.computeNextDate(date, anchorDay: p.anchorDay);
      }
    }

    final path = [balance];
    DateTime? emptyOn;
    for (var i = 0; i < left; i++) {
      final spend = i == 0 ? math.max(0.0, perDay - spentToday) : perDay;
      path.add(path.last - spend - due[i]);
      if (path.last < 0) emptyOn ??= DateTime(now.year, now.month, now.day + i);
    }
    return MoneyForecast(
      balance: balance,
      perDay: perDay,
      upcoming: due.fold(0, (sum, v) => sum + v),
      until: DateTime(end.year, end.month, 0),
      days: days,
      oneOffs: oneOffs,
      path: path,
      emptyOn: emptyOn,
    );
  }

  static int _daysBetween(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
