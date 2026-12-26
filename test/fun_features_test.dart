import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/daily_allowance.dart';
import 'package:finance_management/models/recurring_payment.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/utils/formatters.dart';
import 'package:finance_management/widgets/account_card.dart';
import 'package:finance_management/widgets/account_carousel.dart';
import 'package:finance_management/widgets/animated_currency_text.dart';
import 'package:finance_management/widgets/som_coin.dart';
import 'package:finance_management/widgets/spending_calendar.dart';
import 'package:finance_management/widgets/split_bill_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ru_RU'));

  RecurringPayment payment(double amount, RecurringFrequency frequency, DateTime due) =>
      RecurringPayment(
        id: '$amount',
        title: 'Платёж',
        amount: amount,
        frequency: frequency,
        categoryId: 'cat_other',
        accountId: 'acc_mbank',
        nextDueDate: due,
      );

  test('the allowance leaves money for the payments of this month', () {
    final now = DateTime(2026, 6, 21, 15);
    final allowance = DailyAllowance.of(
      balance: 10000,
      payments: [
        payment(1000, RecurringFrequency.monthly, DateTime(2026, 6, 25)),
        payment(500, RecurringFrequency.weekly, DateTime(2026, 6, 22)),
        payment(9000, RecurringFrequency.monthly, DateTime(2026, 7, 1)),
        payment(7000, RecurringFrequency.monthly, DateTime(2026, 6, 30))..isActive = false,
      ],
      now: now,
    );
    expect((allowance.upcoming, allowance.daysLeft, allowance.perDay), (2000, 10, 800));

    final short = DailyAllowance.of(
      balance: 100,
      payments: [payment(1000, RecurringFrequency.monthly, DateTime(2026, 6, 25))],
      now: now,
    );
    expect((short.free, short.perDay), (-900, 0));
  });

  test('with a pay day the money has to last until its eve', () {
    DailyAllowance on(DateTime now, Set<int> days) => DailyAllowance.of(
      balance: 1000,
      payments: [payment(100, RecurringFrequency.monthly, DateTime(2026, 7, 4))],
      now: now,
      payDays: days,
    );
    final june = on(DateTime(2026, 6, 26, 9), {5});
    expect((june.isToSalary, june.daysLeft, june.upcoming, june.perDay), (true, 9, 100, 100));
    expect((june.until, june.next), (DateTime(2026, 7, 4), DateTime(2026, 7, 5)));
    // The nearest of two; on the day itself the next one is counted.
    expect(on(DateTime(2026, 6, 10), {5, 20}).next, DateTime(2026, 6, 20));
    expect(on(DateTime(2026, 6, 20), {5, 20}).next, DateTime(2026, 7, 5));
    // The 31st in a short month and over the new year.
    expect(on(DateTime(2027, 2, 10), {31}).next, DateTime(2027, 2, 28));
    expect(on(DateTime(2026, 12, 31), {31}).next, DateTime(2027, 1, 31));
    expect(on(DateTime(2026, 12, 26), {5}).next, DateTime(2027, 1, 5));
    expect(on(DateTime(2026, 6, 26), {}).isToSalary, isFalse);
  });

  testWidgets('the coin replaces the word but is still read aloud', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: AnimatedCurrencyText(
            amount: 43315.99,
            isDisplay: true,
            sign: SomCoin(value: 43315.99),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('43\u00A0315,99'), findsOneWidget);
    expect(find.bySemanticsLabel('43\u00A0315,99\u00A0сом'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a balance below zero has a minus', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AnimatedCurrencyText(amount: -250)));
    await tester.pumpAndSettle();
    expect(find.text('- 250\u00A0сом'), findsOneWidget);
    expect(CurrencyFormatter.balance(-250), '- 250\u00A0сом');
    expect(CurrencyFormatter.balance(250), '250\u00A0сом');
  });

  test('friends never pay more than the bill', () {
    expect(SplitBillSheet.partOf(1000, 3), 333.33);
    expect(SplitBillSheet.partOf(2340.5, 2), 1170.25);
    expect(
      SplitBillSheet.message('Кофе', 1000, 4).replaceAll('\u00A0', ' '),
      'Кофе: 1 000 сом на 4 человека. С каждого по 250 сом.',
    );
  });

  test('hidden sums show no digits', () {
    CurrencyFormatter.isHidden = true;
    addTearDown(() => CurrencyFormatter.isHidden = false);
    expect(CurrencyFormatter.shown(820.5, showSign: true), '*** сом');
    expect(CurrencyFormatter.format(820), contains('820'));
  });

  testWidgets('the chosen card stands out', (tester) async {
    final controller = FinanceController()
      ..addAccount(
        name: 'Bakai',
        bankName: 'Bakai',
        initialBalance: 5,
        type: AccountType.card,
        color: Colors.teal,
      );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        // Large letters must fit too.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => SingleChildScrollView(
                child: AccountCarousel(controller: controller),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    List<AccountCard> cards() => tester.widgetList<AccountCard>(find.byType(AccountCard)).toList();
    expect(cards().any((c) => c.isSelected || c.isDimmed), isFalse);

    await tester.tap(find.byType(AccountCard).first);
    await tester.pumpAndSettle();
    expect((cards()[0].isSelected, cards()[1].isDimmed), (true, true));
  });

  testWidgets('a day of the calendar opens its transactions', (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final controller = FinanceController()
      ..addTransaction(
        title: 'Лагман',
        amount: 250,
        date: now,
        type: TransactionType.expense,
        categoryId: 'cat_restaurants',
        accountId: 'acc_mbank',
      );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SpendingCalendar(controller: controller))),
    );
    await tester.tap(find.text('${now.day}'));
    await tester.pumpAndSettle();
    expect(find.text('Лагман'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
