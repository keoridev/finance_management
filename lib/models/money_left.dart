import 'dart:convert';
import '../l10n/tr.dart';
import '../utils/formatters.dart';

/// A payment the app has not taken yet: it waits in the queue.
typedef WaitingPayment = ({String id, String title, String category, double amount, bool isIncome, DateTime date});

/// What is left for today and of the limits, written down by the app for the
/// times when it is closed. The payments that came later are counted on top.
class MoneyLeft {
  static const String storageKey = 'arc_money_left';

  /// The day it was written.
  final DateTime day;

  /// What is free until [until], see DailyAllowance.
  final double free;
  final DateTime until;
  final bool isToSalary;

  /// Without the regular payments and what is spent out of the envelopes: they
  /// are not in [free] in the first place.
  final double spentToday;

  /// The limits of the month and what is spent of them, by category.
  final Map<String, ({double limit, double spent})> limits;

  /// The category of the last payments the app has already, by the id of the
  /// operation. The deleted ones are here too, without a category.
  final Map<String, String> seen;

  /// The names of the regular payments with their sums.
  final Map<String, double> planned;

  /// The categories of the envelopes that are put aside.
  final Set<String> aside;

  const MoneyLeft({
    required this.day,
    required this.free,
    required this.until,
    required this.isToSalary,
    this.spentToday = 0,
    this.limits = const {},
    this.seen = const {},
    this.planned = const {},
    this.aside = const {},
  });

  String encode() => jsonEncode({
    'day': day.toIso8601String(),
    'free': free,
    'until': until.toIso8601String(),
    'isToSalary': isToSalary,
    'spentToday': spentToday,
    'limits': {
      for (final MapEntry(:key, :value) in limits.entries) key: [value.limit, value.spent],
    },
    'seen': seen,
    'planned': planned,
    'aside': [...aside],
  });

  static MoneyLeft? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      double number(Object? value) => (value as num).toDouble();
      return MoneyLeft(
        day: DateTime.parse(map['day'] as String),
        free: number(map['free']),
        until: DateTime.parse(map['until'] as String),
        isToSalary: map['isToSalary'] as bool,
        spentToday: number(map['spentToday']),
        limits: {
          for (final MapEntry(:key, :value) in (map['limits'] as Map<String, dynamic>).entries)
            key: (limit: number((value as List)[0]), spent: number(value[1])),
        },
        seen: Map<String, String>.from(map['seen'] as Map),
        planned: {
          for (final MapEntry(:key, :value) in (map['planned'] as Map<String, dynamic>).entries) key: number(value),
        },
        aside: {...(map['aside'] as List).cast<String>()},
      );
    } catch (_) {
      // Written by another version of the app: it will be written anew.
      return null;
    }
  }

  static bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// As it is [now], with the payments that wait. [isSame] compares names.
  MoneyLeft after(
    Iterable<WaitingPayment> waiting, {
    required DateTime now,
    required bool Function(String, String) isSame,
  }) {
    var free = this.free;
    var spent = _isSameDay(day, now) ? spentToday : 0.0;
    final isThisMonth = day.year == now.year && day.month == now.month;
    final limits = {
      for (final MapEntry(:key, :value) in this.limits.entries)
        key: isThisMonth ? value : (limit: value.limit, spent: 0.0),
    };
    for (final p in waiting) {
      if (seen.containsKey(p.id)) continue;
      if (p.isIncome) {
        free += p.amount;
        continue;
      }
      final limit = limits[p.category];
      if (limit != null && p.date.year == now.year && p.date.month == now.month) {
        limits[p.category] = (limit: limit.limit, spent: limit.spent + p.amount);
      }
      if (isPlanned(p.title, p.amount, isSame) || aside.contains(p.category)) continue;
      free -= p.amount;
      if (_isSameDay(p.date, now)) spent += p.amount;
    }
    return MoneyLeft(
      day: now, free: free, until: until, isToSalary: isToSalary, spentToday: spent,
      limits: limits, seen: seen, planned: planned, aside: aside,
    );
  }

  /// As FinanceController recognises a charge of a subscription.
  bool isPlanned(String title, double amount, bool Function(String, String) isSame) => planned.entries.any(
    (p) => (amount - p.value).abs() <= p.value * 0.1 && isSame(p.key, title),
  );

  /// With today; not positive when the days it was counted for are over.
  int get daysLeft => DateTime.utc(until.year, until.month, until.day)
      .difference(DateTime.utc(day.year, day.month, day.day))
      .inDays + 1;

  /// What was there for today in the morning, less what is spent since.
  double get forToday => (free + spentToday) / daysLeft - spentToday;

  /// «Сегодня можно ещё 640 сом». Null when nothing is known for sure.
  String? get today {
    if (CurrencyFormatter.isHidden || daysLeft < 1) return null;
    String sum(double value) => CurrencyFormatter.shown(value.floorToDouble());
    if (forToday >= 1 && free >= 1) return tr('Сегодня можно ещё {0}', [sum(forToday < free ? forToday : free)]);
    if (free < daysLeft) {
      return isToSalary ? tr('Свободных денег до зарплаты нет') : tr('Свободных денег до конца месяца нет');
    }
    return daysLeft == 1
        ? tr('На сегодня всё')
        : tr('На сегодня всё, дальше по {0} в день', [sum(free / (daysLeft - 1))]);
  }

  /// Said when a limit is nearly used up. [extra] is not counted in it yet.
  String? limitOf(String category, {double extra = 0}) {
    final limit = limits[category];
    if (limit == null || limit.limit <= 0 || CurrencyFormatter.isHidden) return null;
    final left = limit.limit - limit.spent - extra;
    if (left < 0) return tr('Лимит превышен на {0}', [CurrencyFormatter.shown(-left)]);
    return left < limit.limit * 0.25 ? tr('По лимиту осталось {0}', [CurrencyFormatter.shown(left)]) : null;
  }
}
