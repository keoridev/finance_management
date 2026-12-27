import 'recurring_payment.dart';

/// How much can be spent a day until the salary, or until the end of the month
/// when its day is not known, if nothing comes in: the money there is, less the
/// regular payments still due and what is put aside, by the days left.
class DailyAllowance {
  final double balance;
  final double upcoming;

  /// In the envelopes for the rent and the savings, without what [upcoming]
  /// has already.
  final double setAside;

  /// The last day the money has to last for.
  final DateTime until;

  /// Whether [until] is the eve of the salary, not the end of the month.
  final bool isToSalary;

  /// With today.
  final int daysLeft;

  const DailyAllowance({
    required this.balance,
    required this.upcoming,
    this.setAside = 0,
    required this.until,
    required this.isToSalary,
    required this.daysLeft,
  });

  /// The nearest of [payDays] after today. The 31st is the last day of a
  /// shorter month.
  static DateTime? nextPayDay(Set<int> payDays, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    DateTime? next;
    for (final month in [now.month, now.month + 1]) {
      final last = DateTime(now.year, month + 1, 0).day;
      for (final day in payDays) {
        final date = DateTime(now.year, month, day > last ? last : day);
        if (date.isAfter(today) && (next == null || date.isBefore(next))) next = date;
      }
    }
    return next;
  }

  factory DailyAllowance.of({
    required double balance,
    required Iterable<RecurringPayment> payments,
    required DateTime now,
    Set<int> payDays = const {},
    Map<String, double> setAside = const {},
  }) {
    final salary = nextPayDay(payDays, now);
    // The first day that is not counted.
    final end = salary ?? DateTime(now.year, now.month + 1);
    var upcoming = 0.0;
    final reserve = {...setAside};
    for (final payment in payments) {
      if (!payment.isActive) continue;
      var date = payment.nextDueDate;
      while (date.isBefore(end)) {
        upcoming += payment.amount;
        reserve.update(payment.categoryId, (v) => v - payment.amount, ifAbsent: () => 0);
        date = payment.frequency.computeNextDate(date, anchorDay: payment.anchorDay);
      }
    }
    return DailyAllowance(
      balance: balance,
      upcoming: upcoming,
      setAside: reserve.values.fold(0, (sum, v) => v > 0 ? sum + v : sum),
      until: DateTime(end.year, end.month, end.day - 1),
      isToSalary: salary != null,
      daysLeft: DateTime.utc(end.year, end.month, end.day)
          .difference(DateTime.utc(now.year, now.month, now.day))
          .inDays,
    );
  }

  /// The day after [until]: the salary, when [isToSalary].
  DateTime get next => DateTime(until.year, until.month, until.day + 1);

  double get free => balance - upcoming - setAside;

  /// Whole som: an estimate needs no tyiyn.
  double get perDay => free <= 0 ? 0 : (free / daysLeft).floorToDouble();
}
