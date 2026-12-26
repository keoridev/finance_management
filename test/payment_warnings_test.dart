import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/recurring_payment.dart';
import 'package:finance_management/services/payment_warnings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <MethodCall>[];

  /// With ordinary spaces in the sums.
  String plain(String text) => text.replaceAll('\u00a0', ' ').replaceAll('\u202f', ' ');
  final today = DateTime.now();
  DateTime inDays(int days) => DateTime(today.year, today.month, today.day + days);

  RecurringPayment payment(String title, double amount, int days, {bool isActive = true, String account = 'a'}) =>
      RecurringPayment(
        id: title,
        title: title,
        amount: amount,
        frequency: RecurringFrequency.monthly,
        categoryId: 'cat_entertainment',
        accountId: account,
        nextDueDate: inDays(days),
        isActive: isActive,
      );
  Account card(double balance) =>
      Account(id: 'a', name: 'MBank', balance: balance, type: AccountType.card, color: Colors.teal);

  setUp(() {
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    CurrencyFormatter.isHidden = false;
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.finance_management/widget'),
      (call) async {
        calls.add(call);
        return null;
      },
    );
  });

  test('comes three days before, at ten, and says that money is short', () {
    final plan = PaymentWarnings.plan([payment('Netflix', 500, 10)], [card(320)], today);
    expect(plan.length, 2, reason: 'и ещё раз накануне');
    final due = inDays(10);
    expect(plan.first.at, DateTime(due.year, due.month, due.day - 3, 10));
    expect(plain(plan.first.title), 'Через 3 дня спишется Netflix: 500 сом');
    expect(plain(plan.first.body), 'На карте по последним данным 320 сом. Не хватает 180 сом.');
    expect(plan.last.at, DateTime(due.year, due.month, due.day - 1, 10));
    expect(plain(plan.last.title), 'Завтра спишется Netflix: 500 сом');
  });

  test('with enough money it is said once', () {
    final plan = PaymentWarnings.plan([payment('Netflix', 500, 10)], [card(4000)], today);
    expect(plain(plan.single.body), 'На карте по последним данным 4 000 сом. Этого хватит.');
  });

  test('what other payments take before is counted', () {
    final rent = payment('Интернет', 900, 8);
    final film = payment('Netflix', 500, 10);
    final plan = PaymentWarnings.plan([film, rent], [card(1000)], today);
    expect(plan.map((w) => plain(w.title)), contains('Завтра спишется Netflix: 500 сом'));
    expect(
      plain(plan.last.body),
      'На карте по последним данным 1 000 сом. До этого спишут ещё 900 сом. Не хватает 400 сом.',
    );
    expect(ChargeOutlook.of(rent, [film, rent], [card(1000)]).isShort, isFalse);
  });

  test('nothing is said about the past, a switched off one and an everyday one', () {
    expect(PaymentWarnings.plan([payment('a', 5, 0)], [card(0)], today), isEmpty);
    expect(PaymentWarnings.plan([payment('a', 5, 10, isActive: false)], [card(0)], today), isEmpty);
    final daily = payment('a', 5, 10);
    expect(
      PaymentWarnings.plan([
        RecurringPayment(
          id: 'd',
          title: 'd',
          amount: 5,
          frequency: RecurringFrequency.daily,
          categoryId: daily.categoryId,
          accountId: 'a',
          nextDueDate: daily.nextDueDate,
        ),
      ], [card(0)], today),
      isEmpty,
    );
  });

  test('hidden sums are not in the notification', () {
    CurrencyFormatter.isHidden = true;
    addTearDown(() => CurrencyFormatter.isHidden = false);
    final plan = PaymentWarnings.plan([payment('Netflix', 500, 10)], [card(320)], today);
    expect('$plan', isNot(contains('500')));
    expect('$plan', isNot(contains('320')));
  });

  test('is set again when the balance changes, and taken off when switched off', () async {
    final c = FinanceController();
    addTearDown(c.dispose);
    await c.loadFromStorage();
    c.updateAccountBalance('acc_mbank', 320);
    c.addRecurringPayment(
      title: 'Netflix',
      amount: 500,
      frequency: RecurringFrequency.monthly,
      categoryId: 'cat_entertainment',
      accountId: 'acc_mbank',
      nextDueDate: inDays(10),
    );
    await c.saveToStorage();
    await pumpEventQueue();
    List<String> set() => [
      for (final call in calls)
        if (call.method == 'scheduleAt') plain('${(call.arguments as Map)['body']}'),
    ];
    expect(set(), hasLength(2));
    expect(set().first, contains('Не хватает 180'));

    calls.clear();
    await c.saveToStorage();
    await pumpEventQueue();
    expect(set(), isEmpty, reason: 'ничего не изменилось');

    c.updateAccountBalance('acc_mbank', 9000);
    await c.saveToStorage();
    await pumpEventQueue();
    expect(set().single, contains('Этого хватит'));
    expect(calls.where((call) => call.method == 'cancelScheduledNotification').length, greaterThanOrEqualTo(2));

    calls.clear();
    await c.warnAboutPayments(false);
    expect(set(), isEmpty);
    expect(calls.where((call) => call.method == 'cancelScheduledNotification').length, 1);
    expect(c.paymentWarnings.isOn, isFalse);
  });
}
