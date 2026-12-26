import '../models/recurring_payment.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import 'merchant_memory_service.dart';

/// Charges that look like a subscription nobody has written down.
class FoundSubscription {
  /// To remember that the person has said no.
  final String key;

  /// From the first to the last.
  final List<Transaction> charges;

  const FoundSubscription(this.key, this.charges);

  Transaction get last => charges.last;
  String get title => last.title;
  double get amount => last.amount;
  DateTime get nextDate =>
      RecurringFrequency.monthly.computeNextDate(DateTime(last.date.year, last.date.month, last.date.day));
}

/// Looks for the same sum that the same place takes every month.
abstract final class SubscriptionFinder {
  /// Two could be a coincidence.
  static const int _enough = 3;

  static List<FoundSubscription> find(
    Iterable<Transaction> transactions, {
    required Iterable<RecurringPayment> known,
    required DateTime now,
    Set<String> ignored = const {},
  }) {
    final places = <String, List<Transaction>>{};
    for (final t in transactions) {
      if (t.type != TransactionType.expense || t.date.isAfter(now)) continue;
      final key = keyOf(t.title);
      if (key.isNotEmpty) (places[key] ??= []).add(t);
    }

    final found = <FoundSubscription>[];
    for (final MapEntry(:key, value: charges) in places.entries) {
      if (ignored.contains(key) || charges.length < _enough) continue;
      if (known.any((p) => isSame(p.title, charges.first.title))) continue;
      charges.sort((a, b) => a.date.compareTo(b.date));
      final last = charges.last;
      if (now.difference(last.date).inDays > 40) continue;

      // A price in dollars differs a little every month.
      final same = [
        for (final t in charges)
          if ((t.amount - last.amount).abs() <= last.amount * 0.05) t,
      ];
      var from = same.length - 1;
      while (from > 0 && _isMonth(same[from - 1].date, same[from].date)) {
        from--;
      }
      final run = same.sublist(from);
      if (run.length < _enough) continue;
      // A shop where something else is bought all the time is not a subscription.
      final all = charges.where((t) => !t.date.isBefore(run.first.date)).length;
      if (run.length * 2 <= all) continue;
      found.add(FoundSubscription(key, run));
    }
    return found..sort((a, b) => b.amount.compareTo(a.amount));
  }

  /// From 26 to 35 days: the bank moves a charge over a weekend.
  static bool _isMonth(DateTime a, DateTime b) {
    final days = DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
    return days >= 26 && days <= 35;
  }

  static String keyOf(String title) => (MerchantMemoryService.wordsOf(title).toList()..sort()).join(' ');

  /// «Netflix» and «NETFLIX.COM» are the same place.
  static bool isSame(String a, String b) {
    final one = MerchantMemoryService.wordsOf(a), other = MerchantMemoryService.wordsOf(b);
    if (one.isEmpty || other.isEmpty) return false;
    return one.every(other.contains) || other.every(one.contains);
  }
}
