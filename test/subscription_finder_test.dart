import 'package:finance_management/models/recurring_payment.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/subscription_finder.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 6, 20);
  var id = 0;
  Transaction pay(String title, double amount, DateTime date) => Transaction(
    id: 't${id++}',
    title: title,
    amount: amount,
    date: date,
    type: TransactionType.expense,
    categoryId: 'cat_x',
    accountId: 'a',
  );
  List<FoundSubscription> find(List<Transaction> all, {List<RecurringPayment> known = const [], Set<String> ignored = const {}}) =>
      SubscriptionFinder.find(all, known: known, now: now, ignored: ignored);
  RecurringPayment recurring(String title) => RecurringPayment(
    id: 'r',
    title: title,
    amount: 990,
    frequency: RecurringFrequency.monthly,
    categoryId: 'c',
    accountId: 'a',
    nextDueDate: DateTime(2026, 7, 12),
  );

  final netflix = [
    pay('NETFLIX.COM 8665', 990, DateTime(2026, 6, 12)),
    pay('NETFLIX.COM 8664', 1003, DateTime(2026, 5, 12)),
    pay('Netflix.com', 985.4, DateTime(2026, 4, 13)),
  ];

  test('одна сумма три месяца подряд', () {
    final found = find(netflix).single;
    expect((found.amount, found.charges.length, found.nextDate), (990, 3, DateTime(2026, 7, 12)));
    expect(find(netflix.take(2).toList()), isEmpty);
    expect(find(netflix, ignored: {found.key}), isEmpty);
    expect(find(netflix, known: [recurring('Netflix')]), isEmpty);
  });

  test('обычные покупки и старые списания не подписка', () {
    // Каждый день одно и то же.
    expect(find([for (var d = 0; d < 90; d++) pay('Маршрутка', 20, now.subtract(Duration(days: d)))]), isEmpty);
    // Разные суммы.
    expect(find([for (var m = 1; m <= 6; m++) pay('Globus', 700.0 * m, DateTime(2026, m, 10))]), isEmpty);
    // Три раза та же сумма, но среди частых покупок.
    expect(
      find([
        for (var m = 4; m <= 6; m++) pay('Globus', 500, DateTime(2026, m, 10)),
        for (var d = 1; d < 20; d++) pay('Globus', 900.0 + d * 100, now.subtract(Duration(days: d * 3))),
      ]),
      isEmpty,
    );
    // Давно отменили.
    expect(find([for (var m = 1; m <= 4; m++) pay('Spotify', 300, DateTime(2026, m, 10))]), isEmpty);
  });

  test('списание банка отмечает подписку оплаченной', () {
    SharedPreferences.setMockInitialValues({});
    final c = FinanceController();
    final today = DateTime.now();
    final due = DateTime(today.year, today.month, today.day + 1);
    c.addRecurringPayment(
      title: 'Netflix',
      amount: 990,
      frequency: RecurringFrequency.monthly,
      categoryId: 'cat_x',
      accountId: 'acc_mbank',
      nextDueDate: due,
    );
    c.noteImported(pay('Netflix.com', 300, today));
    expect(c.recurringPayments.last.nextDueDate, due);
    c.noteImported(pay('Netflix.com', 1003, today));
    expect(c.recurringPayments.last.nextDueDate, RecurringFrequency.monthly.computeNextDate(due));
    // Второй раз за тот же месяц ничего не сдвигает.
    c.noteImported(pay('Netflix.com', 1003, today));
    expect(c.recurringPayments.last.nextDueDate, RecurringFrequency.monthly.computeNextDate(due));
  });
}
