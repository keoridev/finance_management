import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../models/account.dart';
import '../models/recurring_payment.dart';
import '../utils/formatters.dart';
import 'widget_launch_service.dart';

/// Whether there is money for a payment that is about to be taken.
class ChargeOutlook {
  /// What the account has now, null when the account is gone.
  final double? balance;

  /// What other payments take from the same account before this one.
  final double earlier;
  final double shortBy;

  const ChargeOutlook({this.balance, this.earlier = 0, this.shortBy = 0});

  bool get isShort => shortBy > 0.005;

  static ChargeOutlook of(RecurringPayment payment, List<RecurringPayment> all, List<Account> accounts) {
    final balance = accounts.where((a) => a.id == payment.accountId).firstOrNull?.balance;
    if (balance == null) return const ChargeOutlook();
    var earlier = 0.0;
    var isBefore = true;
    for (final other in all) {
      if (other.id == payment.id) {
        // Of two on one day the one written first is taken first.
        isBefore = false;
        continue;
      }
      if (!other.isActive || other.accountId != payment.accountId || other.daysUntilDue < 0) continue;
      final days = other.daysUntilDue - payment.daysUntilDue;
      if (days < 0 || days == 0 && isBefore) earlier += other.amount;
    }
    return ChargeOutlook(
      balance: balance,
      earlier: earlier,
      shortBy: math.max(0, payment.amount + earlier - balance),
    );
  }
}

class PaymentWarning {
  final DateTime at;
  final String title;
  final String body;

  const PaymentWarning({required this.at, required this.title, required this.body});

  @override
  String toString() => '$at|$title|$body';
}

/// Tells about a subscription three days before the money goes, and once more on
/// the eve when there is not enough. The phone shows them by itself, so they are
/// set anew each time the money or the payments change.
class PaymentWarnings {
  static const isOnKey = 'arc_payment_warnings';
  static const _countKey = 'arc_payment_warnings_set';

  /// The reminders of debts have smaller numbers.
  static const _firstId = 30001;
  static const _most = 40;

  bool _isOn = true;
  int _set = 0;
  String _last = '';

  bool get isOn => _isOn;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _isOn = prefs.getBool(isOnKey) ?? true;
    _set = prefs.getInt(_countKey) ?? 0;
    // The language or the hidden sums could have changed.
    _last = '';
  }

  Future<void> setOn(bool value) async {
    _isOn = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(isOnKey, value);
  }

  /// The warnings that are still to come, the nearest first.
  static List<PaymentWarning> plan(List<RecurringPayment> payments, List<Account> accounts, DateTime now) {
    final plan = <PaymentWarning>[];
    for (final p in payments) {
      // Who pays something every day knows about it.
      if (!p.isActive || p.frequency == RecurringFrequency.daily) continue;
      final outlook = ChargeOutlook.of(p, payments, accounts);
      for (final days in [3, 1]) {
        if (days == 1 && !outlook.isShort) continue;
        final at = DateTime(p.nextDueDate.year, p.nextDueDate.month, p.nextDueDate.day - days, 10);
        if (at.isAfter(now)) {
          plan.add(PaymentWarning(at: at, title: _title(p, days), body: bodyOf(outlook)));
        }
      }
    }
    plan.sort((a, b) => a.at.compareTo(b.at));
    return plan.take(_most).toList();
  }

  static String _title(RecurringPayment p, int days) {
    final sum = CurrencyFormatter.shown(p.amount);
    return days == 1
        ? tr('Завтра спишется {0}: {1}', [p.title, sum])
        : tr('Через 3 дня спишется {0}: {1}', [p.title, sum]);
  }

  /// The balance is the one the app knows, and the bank may know better.
  static String bodyOf(ChargeOutlook outlook) {
    final balance = outlook.balance;
    if (balance == null) return tr('Проверьте, хватит ли денег на карте.');
    final has = tr('На карте по последним данным {0}.', [CurrencyFormatter.shownBalance(balance)]);
    if (!outlook.isShort) return '$has ${tr('Этого хватит.')}';
    final short = tr('Не хватает {0}.', [CurrencyFormatter.shown(outlook.shortBy)]);
    if (outlook.earlier == 0) return '$has $short';
    return '$has ${tr('До этого спишут ещё {0}.', [CurrencyFormatter.shown(outlook.earlier)])} $short';
  }

  Future<void> update(List<RecurringPayment> payments, List<Account> accounts) async {
    final next = _isOn ? plan(payments, accounts, DateTime.now()) : const <PaymentWarning>[];
    final text = next.join('\n');
    if (text == _last && next.length == _set) return;
    final old = _set;
    _last = text;
    _set = next.length;
    for (var i = 0; i < math.max(old, next.length); i++) {
      await WidgetLaunchService.cancelScheduledNotification(_firstId + i);
    }
    for (final (i, warning) in next.indexed) {
      await WidgetLaunchService.scheduleAt(
        id: _firstId + i,
        at: warning.at,
        title: warning.title,
        body: warning.body,
        action: 'open_payments',
      );
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_countKey, next.length);
    } catch (e) {
      debugPrint('[PaymentWarnings] Count not saved: $e');
    }
  }
}
