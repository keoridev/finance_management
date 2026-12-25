import 'recurring_payment.dart';

/// How much can be spent a day until the end of the month, if nothing comes in:
/// the money there is, less the regular payments still due, by the days left.
class DailyAllowance {
  final double balance;
  final double upcoming;

  /// With today.
  final int daysLeft;

  const DailyAllowance({
    required this.balance,
    required this.upcoming,
    required this.daysLeft,
  });

  factory DailyAllowance.of({
    required double balance,
    required Iterable<RecurringPayment> payments,
    required DateTime now,
  }) {
    final nextMonth = DateTime(now.year, now.month + 1);
    var upcoming = 0.0;
    for (final payment in payments) {
      if (!payment.isActive) continue;
      var date = payment.nextDueDate;
      while (date.isBefore(nextMonth)) {
        upcoming += payment.amount;
        date = payment.frequency.computeNextDate(date, anchorDay: payment.anchorDay);
      }
    }
    return DailyAllowance(
      balance: balance,
      upcoming: upcoming,
      daysLeft: DateTime(now.year, now.month + 1, 0).day - now.day + 1,
    );
  }

  double get free => balance - upcoming;

  /// Whole som: an estimate needs no tyiyn.
  double get perDay => free <= 0 ? 0 : (free / daysLeft).floorToDouble();
}
