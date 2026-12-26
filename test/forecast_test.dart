import 'package:finance_management/models/money_forecast.dart';
import 'package:finance_management/models/period_report.dart';
import 'package:finance_management/models/recurring_payment.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction _spent(DateTime date, double amount, {String title = 'Кофе', String category = 'cat_food'}) => Transaction(
  id: '$date $amount $title',
  title: title,
  amount: amount,
  date: date,
  type: TransactionType.expense,
  categoryId: category,
  accountId: 'a',
);

void main() {
  final now = DateTime(2026, 6, 21, 12);

  /// 1000 a day for the last [days], the newest first.
  List<Transaction> everyDay(int days) => [
    for (var i = 1; i <= days; i++) _spent(DateTime(2026, 6, 21 - i, 15), 1000),
  ];

  MoneyForecast? of(List<Transaction> list, double balance, [List<RecurringPayment> payments = const []]) =>
      MoneyForecast.of(transactions: list, balance: balance, payments: payments, now: now);

  test('the money lasts, or runs out on a certain day', () {
    final enough = of(everyDay(40), 15000)!;
    expect((enough.perDay, enough.days, enough.daysLeft), (1000, 30, 10));
    expect((enough.isEnough, enough.left), (true, 5000));
    expect(enough.until, DateTime(2026, 6, 30));

    final short = of(everyDay(40), 4500)!;
    expect(short.emptyOn, DateTime(2026, 6, 25));
    expect(short.left, -5500);
    expect(short.affordable, 450);
  });

  test('payments due this month are taken away on their day', () {
    RecurringPayment rent(DateTime due) => RecurringPayment(
      id: 'r',
      title: 'Аренда',
      amount: 6000,
      frequency: RecurringFrequency.monthly,
      categoryId: 'cat_housing',
      accountId: 'a',
      nextDueDate: due,
    );
    final f = of(everyDay(40), 15000, [rent(DateTime(2026, 6, 28))])!;
    expect((f.upcoming, f.left, f.emptyOn), (6000, -1000, DateTime(2026, 6, 30)));
    expect(of(everyDay(40), 15000, [rent(DateTime(2026, 7, 1))])!.upcoming, 0);
    // The rent paid before is not everyday spending.
    final paid = [...everyDay(5), _spent(DateTime(2026, 6, 15), 6000, title: 'Аренда'), ...everyDay(30).skip(5)];
    expect(of(paid, 15000, [rent(DateTime(2026, 7, 1))])!.perDay, 1000);
  });

  test('one large purchase does not become a habit', () {
    final list = [...everyDay(10), _spent(DateTime(2026, 6, 10), 90000, title: 'Ноутбук'), ...everyDay(30).skip(10)];
    final f = of(list, 15000)!;
    expect(f.perDay, 1000);
    expect(f.oneOffs.single.title, 'Ноутбук');
  });

  test('what is spent today is not counted twice', () {
    final f = of([_spent(DateTime(2026, 6, 21, 9), 700), ...everyDay(40)], 15000)!;
    expect(f.left, 15000 - 300 - 9000);
  });

  test('a few days say nothing', () {
    expect(of(everyDay(5), 15000), isNull);
    expect(of([_spent(DateTime(2026, 6, 1), 100)], 15000), isNull);
    expect(of(const [], 15000), isNull);
  });

  test('half a month is compared with half a month', () {
    final list = [
      _spent(DateTime(2026, 6, 20), 3000),
      _spent(DateTime(2026, 6, 2), 1000, category: 'cat_home'),
      _spent(DateTime(2026, 5, 25), 9000),
      _spent(DateTime(2026, 5, 5), 2000),
    ];
    final june = PeriodReport.of(list, month: now, isYear: false, now: now);
    expect((june.spent, june.before, june.change), (4000, 2000, 1.0));
    expect((june.parts.length, june.begun, june.free, june.peak), (30, 21, 19, 19));
    expect(june.byCategory.keys, ['cat_food', 'cat_home']);
    expect(june.beforeByCategory, {'cat_food': 2000});

    final may = PeriodReport.of(list, month: DateTime(2026, 5), isYear: false, now: now);
    expect((may.spent, may.before, may.begun), (11000, 0, 31));
    final year = PeriodReport.of(list, month: now, isYear: true, now: now);
    expect((year.spent, year.parts[4], year.begun), (15000, 11000, 6));
  });

  test('the 31st is compared with the whole of a shorter month', () {
    final list = [_spent(DateTime(2026, 6, 30, 23), 500)];
    final july = PeriodReport.of(list, month: DateTime(2026, 7), isYear: false, now: DateTime(2026, 7, 31, 23, 30));
    expect(july.before, 500);
  });
}
