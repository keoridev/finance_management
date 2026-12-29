import 'package:finance_management/models/history.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/screens/transactions_screen.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/history_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  final now = DateTime(2026, 12, 29, 15);
  var number = 0;
  Transaction tx(
    String title,
    double amount,
    DateTime date, {
    TransactionType type = TransactionType.expense,
    String category = 'food',
    String account = 'a',
    String? comment,
  }) => Transaction(
    id: '${number++}', title: title, amount: amount, date: date, type: type,
    categoryId: category, accountId: account, comment: comment,
  );

  final all = [
    tx('Кофе', 90, DateTime(2026, 12, 29, 9)),
    tx('Такси', 280, DateTime(2026, 12, 28, 23, 59), category: 'taxi', account: 'b'),
    tx('Зарплата', 68000, DateTime(2026, 12, 28), type: TransactionType.income, category: 'pay'),
    tx('Аренда', 22000, DateTime(2026, 12, 1), category: 'home'),
    tx('Такси', 350.5, DateTime(2026, 11, 30, 23), category: 'taxi', comment: 'в аэропорт за Алёной'),
    tx('Globus', 2340, DateTime(2025, 12, 31)),
  ];
  History read(HistoryQuery query, {String? account}) => History.of(all, query, now: now, accountId: account);
  final december = HistoryQuery(period: HistoryPeriod.month(now));
  Iterable<String> titles(History h) => h.days.expand((d) => d).map((t) => t.title);

  test('a month holds its own days, sums and bars', () {
    final h = read(december);
    expect((h.spent, h.income, h.count), (22370, 68000, 4));
    expect(h.days.map((d) => d.length), [1, 2, 1]);
    expect(h.bars.length, 31);
    expect((h.bars[0], h.bars[27], h.bars[28]), (22000, 280, 90));
    expect(h.categories.keys, ['pay', 'home', 'taxi', 'food']);
  });

  test('the months and the weeks follow each other over a new year', () {
    expect(HistoryPeriod.month(now).shifted(1), HistoryPeriod.month(DateTime(2027, 1, 20)));
    final week = HistoryPeriod.week(now);
    expect((week.from, week.end), (DateTime(2026, 12, 28), DateTime(2027, 1, 4)));
    expect(read(december.withPeriod(week)).count, 3);
    expect(read(december.withPeriod(week)).bars.take(2), [280, 90]);
  });

  test('the type, the day, the category and the account narrow the list', () {
    expect(titles(read(december.withType(TransactionType.income))), ['Зарплата']);
    // The sums stay, so that one can switch between them.
    expect(read(december.withType(TransactionType.income)).spent, 22370);
    expect(read(december.withType(TransactionType.income)).bars[27], 68000);
    final day = (from: DateTime(2026, 12, 28), end: DateTime(2026, 12, 29));
    final picked = read(december.withPicked(day));
    expect((picked.spent, picked.income, picked.count, picked.bars[0]), (280, 68000, 2, 22000));
    expect(titles(read(december.withCategories({'taxi', 'home'}))), ['Такси', 'Аренда']);
    expect(titles(read(december, account: 'b')), ['Такси']);
  });

  test('the search looks through all the months', () {
    final h = read(december.withWords('такси'));
    expect((h.count, h.spent), (2, 630.5));
    // From December 2025 to December 2026.
    expect(h.bars.length, 13);
    expect((h.bars[11], h.bars[12]), (350.5, 280));
    expect(titles(read(december.withWords('ален'))), ['Такси']);
    expect(read(december.withWords('такси аэропорт')).count, 1);
    expect(read(december.withWords('такси кофе')).count, 0);
    expect(titles(read(december.withWords('2 340'))), ['Globus']);
    expect(titles(read(december.withWords('350,5'))), ['Такси']);
    expect(read(december.withWords('')).count, all.length);
  });

  test('a picked day is dropped with its period, the filters stay', () {
    final day = (from: DateTime(2026, 12, 28), end: DateTime(2026, 12, 29));
    final query = december.withCategories({'taxi'}).withPicked(day);
    expect(query.withPeriod(query.period.shifted(-1)).picked, isNull);
    expect(query.withPeriod(query.period.shifted(-1)).categoryIds, {'taxi'});
    expect(query.withWords('').picked, isNull);
    expect(query.withWords('').withPicked(day).withWords('т').picked, day);
  });

  test('one rent does not flatten the other days', () {
    final heights = History.heightsOf([22000, 500, 0, 1000, 600]);
    expect(heights.map((h) => h.isCut), [true, false, false, false, false]);
    expect((heights[2].height, heights[3].height > 0.3), (0, true));
    expect(History.heightsOf([300, 100]).map((h) => h.height), [1, closeTo(0.33, 0.01)]);
    expect(History.heightsOf([0, 0]).map((h) => h.height), [0, 0]);
    expect(History.of(const [], december.withWords(''), now: now).bars, isEmpty);
  });

  testWidgets('the screen: a filter does not change the main screen', (t) async {
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ru_RU');
    final c = FinanceController();
    final today = DateTime.now();
    void add(String title, double amount, String category, DateTime date, TransactionType type) => c.addTransaction(
      title: title, amount: amount, date: date, type: type, categoryId: category, accountId: 'acc_mbank',
    );
    add('Зарплата', 5000, 'cat_salary', today, TransactionType.income);
    add('Кофе', 90, 'cat_restaurants', today, TransactionType.expense);
    add('Старая куртка', 700, 'cat_shopping', DateTime(today.year, today.month - 1, 10), TransactionType.expense);
    final before = (c.periodIncome, c.periodExpense);
    expect(before, (5000, 90));

    // A narrow phone with large letters.
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: ListenableBuilder(
          listenable: c,
          builder: (context, _) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: TransactionsScreen(controller: c),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(HistoryTopBar), findsOneWidget);
    expect(find.text('Кофе'), findsOneWidget);
    expect(find.text('Старая куртка'), findsNothing);

    await t.tap(find.text('Расходы'));
    await t.pumpAndSettle();
    expect(find.text('Зарплата'), findsNothing);
    expect((c.periodIncome, c.periodExpense), before);
    await t.tap(find.text('Расходы'));
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Раньше'));
    await t.pumpAndSettle();
    expect(find.text('Старая куртка'), findsOneWidget);
    expect(find.text('Кофе'), findsNothing);

    await t.tap(find.byTooltip('Поиск'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'коф');
    await t.pumpAndSettle();
    expect(find.text('Кофе'), findsOneWidget);
    expect((c.periodIncome, c.periodExpense), before);

    // Back closes the search first, and the month is the one left before it.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Старая куртка'), findsOneWidget);

    await t.tap(find.byTooltip('Фильтр'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilterChip, 'Покупки и одежда'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Показать 1'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Позже'));
    await t.pumpAndSettle();
    expect(find.text('Ничего не нашлось'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Убрать фильтр'), 100, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Убрать фильтр'));
    await t.pumpAndSettle();
    await t.tap(find.text('Убрать фильтр'));
    await t.pumpAndSettle();
    expect(find.text('Кофе'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    c.dispose();
  });
}
