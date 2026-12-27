import 'package:finance_management/models/envelope.dart';
import 'package:finance_management/models/recurring_payment.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/envelopes_section.dart';
import 'package:finance_management/widgets/split_salary_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ru_RU');
  });

  late FinanceController c;
  final now = DateTime.now();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppearanceSettings.instance.load();
    await StorageService.clearAll();
    c = FinanceController();
    await c.loadFromStorage();
    await c.resetAllData();
  });
  tearDown(() => c.dispose());

  void add(double amount, String category, {int daysAgo = 0, String? id, TransactionType? type}) => c.addTransaction(
    id: id,
    title: category,
    amount: amount,
    date: now.subtract(Duration(days: daysAgo, minutes: 5)),
    type: type ?? (category == 'cat_salary' ? TransactionType.income : TransactionType.expense),
    categoryId: category,
    accountId: c.accounts.first.id,
  );

  EnvelopeState state(String id) => c.envelopeStates.firstWhere((e) => e.id == id);

  test('новая зарплата предлагается один раз', () {
    expect(c.newSalary, isNull);
    add(3000, 'cat_freelance', type: TransactionType.income);
    add(40000, 'cat_salary', daysAgo: 9);
    expect(c.newSalary, isNull, reason: 'не зарплата или давно');

    add(50000, 'cat_salary', id: 's1');
    expect(c.newSalary!.amount, 50000);
    c.envelopes.decline(c.newSalary!);
    expect(c.newSalary, isNull);

    add(20000, 'cat_salary', id: 's2');
    expect(c.newSalary!.ids, {'s2'});
    c.deleteTransaction('s2');
    expect(c.newSalary, isNull, reason: 'записана по ошибке и удалена');
  });

  test('конверты пустеют от трат после зарплаты', () async {
    add(999, 'cat_groceries', daysAgo: 1);
    add(50000, 'cat_salary');
    final salary = c.newSalary!;
    c.envelopes.divide(
      total: salary.amount,
      from: salary.date,
      amounts: {Envelope.rentId: 18000, Envelope.foodId: 12000, Envelope.savingsId: 5000, 'cat_transport': 0},
      salaries: salary.ids,
    );
    expect(c.newSalary, isNull);
    expect([for (final e in c.envelopeStates) (e.id, e.left)], [
      (Envelope.rentId, 18000),
      (Envelope.foodId, 12000),
      (Envelope.savingsId, 5000),
      (Envelope.restId, 15000),
    ], reason: 'пустой конверт не нужен, старая трата не считается');

    add(3000, 'cat_groceries');
    add(500, 'cat_restaurants');
    add(700.5, 'cat_transport');
    add(19000, 'cat_housing');
    expect(state(Envelope.foodId).left, 8500);
    expect(state(Envelope.foodId).share, closeTo(8500 / 12000, 0.001));
    expect(state(Envelope.restId).left, 14299.5);
    expect((state(Envelope.rentId).left, state(Envelope.rentId).share), (-1000, 0));

    // They are the same after a restart.
    await c.saveToStorage();
    final again = FinanceController();
    await again.loadFromStorage();
    expect(again.envelopeStates.map((e) => e.left), c.envelopeStates.map((e) => e.left));
    expect(again.newSalary, isNull);
    again.dispose();
  });

  test('вторая часть зарплаты кладётся в те же конверты', () {
    add(20000, 'cat_salary', daysAgo: 4);
    final advance = c.newSalary!;
    expect(c.envelopes.isMore(advance.date), isFalse);
    c.envelopes.divide(
      total: 20000,
      from: advance.date,
      amounts: {Envelope.foodId: 8000},
      salaries: advance.ids,
    );
    add(30000, 'cat_salary');
    final second = c.newSalary!;
    expect(second.amount, 30000);
    expect(c.envelopes.isMore(second.date), isTrue);
    expect(c.envelopes.isMore(advance.date.add(const Duration(days: 28))), isFalse, reason: 'через месяц всё заново');
    c.envelopes.add(total: 30000, amounts: {Envelope.foodId: 2000, Envelope.rentId: 15000}, salaries: second.ids);
    expect(c.envelopes.plan!.total, 50000);
    expect([state(Envelope.foodId).left, state(Envelope.rentId).left, state(Envelope.restId).left], [10000, 15000, 25000]);
  });

  test('отложенное не входит в «Можно тратить в день» и не вычитается дважды', () {
    c.updateAccountBalance(c.accounts.first.id, 0);
    add(50000, 'cat_salary');
    final before = c.widgetAllowance;
    c.envelopes.divide(
      total: 50000,
      from: c.newSalary!.date,
      amounts: {Envelope.rentId: 18000, Envelope.savingsId: 5000, Envelope.foodId: 9000},
    );
    expect(c.widgetAllowance.free, before.free - 23000, reason: 'еда тратится каждый день');

    // Due today, so it is always before the end of the month.
    c.addRecurringPayment(
      title: 'Аренда',
      amount: 15000,
      frequency: RecurringFrequency.yearly,
      categoryId: 'cat_housing',
      accountId: c.accounts.first.id,
      nextDueDate: DateTime(now.year, now.month, now.day),
    );
    expect(c.widgetAllowance.upcoming, 15000);
    expect(c.widgetAllowance.free, before.free - 23000);

    c.addSavingsGoal(title: 'Отпуск', targetAmount: 90000, color: Colors.teal, icon: Icons.flight);
    c.depositToGoal(goalId: c.savingsGoals.first.id, amount: 5000, fromAccountId: c.accounts.first.id);
    expect(state(Envelope.savingsId).left, 0);
    expect(c.widgetAllowance.free, before.free - 23000, reason: 'деньги ушли в копилку, а не потрачены');
  });

  test('обычная сумма берётся из платежей и истории', () {
    expect(c.usualFor(Envelope.foodId), isNull);
    for (var d = 1; d <= 60; d++) {
      add(200, d.isEven ? 'cat_groceries' : 'cat_restaurants', daysAgo: d);
    }
    expect(c.usualFor(Envelope.foodId), 6000);
    expect(c.usualFor(Envelope.rentId), isNull);
    c.addRecurringPayment(
      title: 'Аренда',
      amount: 18000,
      frequency: RecurringFrequency.monthly,
      categoryId: 'cat_housing',
      accountId: c.accounts.first.id,
      nextDueDate: now,
    );
    expect(c.usualFor(Envelope.rentId), 18000);
  });

  testWidgets('зарплату можно разложить с главного экрана', (t) async {
    t.view.physicalSize = const Size(400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    add(50000, 'cat_salary');
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => Column(
              children: [
                if (c.newSalary case final salary?) NewSalaryRow(controller: c, salary: salary),
                if (c.envelopes.plan != null) EnvelopesSection(controller: c),
              ],
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Разложить по конвертам'));
    await t.pumpAndSettle();
    Finder field(int i) => find.descendant(of: find.byType(SplitSalarySheet), matching: find.byType(TextField)).at(i);
    String text(int i) => t.widget<TextField>(field(i)).controller!.text;
    expect([text(0), text(1), text(2)], ['', '', '5000'], reason: 'без истории ничего не придумано');

    await t.enterText(field(0), '40000');
    await t.enterText(field(1), '12000');
    await t.pump();
    final button = find.widgetWithText(ElevatedButton, 'Разложить');
    expect(t.widget<ElevatedButton>(button).onPressed, isNull, reason: 'больше, чем пришло');
    expect(find.textContaining('больше, чем есть'), findsOneWidget);

    await t.enterText(field(0), '20000');
    await t.pump();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.byType(NewSalaryRow), findsNothing);
    expect(state(Envelope.restId).left, 13000);
    expect(find.text('Аренда'), findsOneWidget);

    await t.tap(find.text('Изменить'));
    await t.pumpAndSettle();
    await t.enterText(field(1), '10000');
    await t.pump();
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    expect(state(Envelope.restId).left, 15000);

    await t.tap(find.text('Изменить'));
    await t.pumpAndSettle();
    await t.tap(find.text('Убрать конверты'));
    await t.pumpAndSettle();
    expect(find.byType(EnvelopesSection), findsNothing);
    await t.tap(find.text('Вернуть'));
    await t.pumpAndSettle();
    expect(state(Envelope.foodId).left, 10000);
    await t.pump(const Duration(seconds: 1));
  });

  test('новый блок встаёт на своё место в сохранённом порядке', () async {
    SharedPreferences.setMockInitialValues({
      'arc_home_order': ['recent', 'accounts', 'shortcuts', 'debts', 'limits', 'goals', 'subscriptions'],
    });
    await AppearanceSettings.instance.load();
    expect(AppearanceSettings.instance.order.take(4), [
      HomeBlock.recent,
      HomeBlock.accounts,
      HomeBlock.envelopes,
      HomeBlock.shortcuts,
    ]);
  });
}
