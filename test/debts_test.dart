import 'package:finance_management/models/debt.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/screens/main_navigation_screen.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/debt_book.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/history_header.dart';
import 'package:finance_management/widgets/debt_sheets.dart';
import 'package:finance_management/widgets/transaction_group.dart';
import 'package:finance_management/widgets/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FinanceController c;
  final calls = <MethodCall>[];

  setUp(() async {
    sqfliteFfiInit();
    await initializeDateFormatting('ru_RU');
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.finance_management/widget'),
      (call) async {
        calls.add(call);
        return null;
      },
    );
    c = FinanceController();
    c.updateAccountBalance('acc_mbank', 1000);
  });

  var event = 0;
  BankEventResult transfer(String? from, double amount, {bool isIncome = true}) => c.importBankEvent({
    'eventId': 'e${event++}',
    'source': 'push',
    'bank': 'MBank',
    'body': isIncome ? 'Перевод' : 'Перевод отправлен',
    'amount': amount,
    'isIncome': isIncome,
    'merchant': ?from,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  });

  test('перевод от должника закрывает долг', () {
    c.addDebt(person: 'Айбек', amount: 780, isMine: false);
    final result = transfer('Айбек Б.', 780);
    expect(result.debt?.person, 'Айбек');
    expect(result.debt?.isOpen, isFalse);
    expect(c.debts.total(isMine: false), 0);
    // Удалили операцию, значит долг снова не закрыт.
    c.deleteTransaction(c.transactions.first.id);
    expect(c.debts.total(isMine: false), 780);
  });

  test('часть суммы уменьшает долг, чужой и лишний перевод его не трогает', () {
    c.addDebt(person: 'Айбек', amount: 780, isMine: false);
    expect(transfer('Гульнара К.', 780).debt, isNull);
    expect(transfer('Айбек Б.', 5000).debt, isNull);
    expect(transfer('Айбек Б.', 300).debt?.left, 480);
  });

  test('перевод без имени закрывает долг только при точной и единственной сумме', () {
    c.addDebt(person: 'Айбек', amount: 780, isMine: false);
    c.addDebt(person: 'Гульнара', amount: 780, isMine: false);
    expect(transfer(null, 780).debt, isNull);
    c.debts.remove(c.debts.all.first.id);
    expect(transfer(null, 700).debt, isNull);
    expect(transfer(null, 780).debt?.person, 'Айбек');
  });

  test('свой долг закрывает исходящий перевод', () {
    c.addDebt(person: 'Гульнара', amount: 500, isMine: true);
    expect(transfer('Гульнара К.', 500).debt, isNull);
    expect(transfer('Гульнара К.', 500, isIncome: false).debt?.isOpen, isFalse);
  });

  test('имена в переводах', () {
    expect(DebtBook.isNamed('Айбек', 'Перевод Айбеку'), isTrue);
    expect(DebtBook.isNamed('Гульнара', 'Перевод: Гульнаре К.'), isTrue);
    expect(DebtBook.isNamed('Айбек Токтогулов', 'Перевод: Айбек Т.'), isTrue);
    expect(DebtBook.isNamed('Айбек Токтогулов', 'Перевод: Айбек С.'), isFalse);
    expect(DebtBook.isNamed('Айбек', 'Кафе Фаиза'), isFalse);
    expect(DebtBook.isNamed('Друг 1', 'Перевод: Айбек Б.'), isFalse);
  });

  test('деньги записываются на счёт, только если его выбрали', () {
    final debt = c.addDebt(person: 'Айбек', amount: 200, isMine: false);
    expect(c.transactions, isEmpty);
    c.payDebt(debt, 50, accountId: 'acc_mbank');
    expect(c.getAccountById('acc_mbank')!.balance, 1050);
    expect(c.transactions.single.type, TransactionType.income);
    expect(c.debts.byId(debt.id)!.left, 150);
    c.addDebt(person: 'Нурлан', amount: 300, isMine: true, accountId: 'acc_mbank');
    expect(c.getAccountById('acc_mbank')!.balance, 1350);
  });

  test('напоминание ставится на утро дня возврата и снимается с долгом', () {
    final now = DateTime.now();
    final due = DateTime(now.year, now.month, now.day + 7);
    final debt = c.addDebt(person: 'Айбек', amount: 200, isMine: false, due: due, note: 'обед');
    final set = calls.lastWhere((m) => m.method == 'scheduleAt').arguments as Map;
    expect(set['id'], debt.id);
    expect(DateTime.fromMillisecondsSinceEpoch(set['at'] as int), due.add(const Duration(hours: 10)));
    expect(DebtSheet.reminder(debt), matches(RegExp(r'200\sсом \(обед\), договаривались до \d+ [а-я]+\.$')));
    calls.clear();
    c.debts.pay(debt.id, 200);
    expect(calls.any((m) => m.method == 'cancelScheduledNotification'), isTrue);
    expect(calls.any((m) => m.method == 'scheduleAt'), isFalse);
  });

  test('долги остаются после перезапуска', () async {
    c.addDebt(person: 'Айбек', amount: 100 / 3, isMine: false, due: DateTime(2030, 1, 5));
    c.debts.pay(c.debts.all.first.id, 10);
    await Future<void>.delayed(Duration.zero);
    final next = DebtBook();
    await next.load();
    expect(next.all.single.person, 'Айбек');
    expect(next.all.single.left, 23.33);
    expect(next.all.single.due, DateTime(2030, 1, 5));
  });

  test('конец месяца, а в последний день уже следующего', () {
    expect(DebtBook.endOfMonth(DateTime(2026, 12, 26)), DateTime(2026, 12, 31));
    expect(DebtBook.endOfMonth(DateTime(2026, 12, 31)), DateTime(2027, 1, 31));
    expect(DebtBook.endOfMonth(DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
  });

  for (final isIncome in [false, true]) {
    testWidgets('из операции получается долг, ${isIncome ? 'мой' : 'мне'}', (t) async {
      t.view.physicalSize = const Size(390, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      c.addTransaction(
        title: 'Перевод: Айбек Б.',
        amount: 780,
        date: DateTime.now(),
        type: isIncome ? TransactionType.income : TransactionType.expense,
        categoryId: isIncome ? 'cat_other_income' : 'cat_other_expense',
        accountId: 'acc_mbank',
      );
      final balance = c.getAccountById('acc_mbank')!.balance;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: c,
              builder: (_, _) => TransactionGroup(controller: c, transactions: c.transactions.toList()),
            ),
          ),
        ),
      );
      await t.tap(find.text('Перевод: Айбек Б.'));
      await t.pumpAndSettle();
      await t.tap(find.text(isIncome ? 'Это долг, мне возвращать' : 'Это долг, мне вернут'));
      await t.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Айбек Б.'), findsOneWidget);
      calls.clear();
      await t.tap(find.text('Записать'));
      await t.pumpAndSettle();

      final debt = c.debts.all.single;
      expect((debt.person, debt.amount, debt.isMine), ('Айбек Б.', 780, isIncome));
      expect(debt.due, DebtBook.endOfMonth(DateTime.now()));
      // Нового движения денег нет, есть напоминание и пометка на операции.
      expect((c.transactions.length, c.getAccountById('acc_mbank')!.balance), (1, balance));
      final reminder = calls.singleWhere((x) => x.method == 'scheduleAt').arguments as Map;
      expect(DateTime.fromMillisecondsSinceEpoch(reminder['at'] as int), DebtBook.reminderAt(debt.due!));
      expect(calls.any((x) => x.method == 'requestNotificationPermission'), isTrue);
      expect(find.text('Долг: Айбек Б.'), findsOneWidget);
      expect(Debt.fromMap(debt.toMap()).transactionId, c.transactions.single.id);

      // Второй раз та же операция открывает этот долг.
      await t.tap(find.text('Перевод: Айбек Б.'));
      await t.pumpAndSettle();
      expect(find.textContaining('Это долг'), findsNothing);
      await t.tap(find.widgetWithText(TextButton, 'Долг: Айбек Б.'));
      await t.pumpAndSettle();
      expect(find.text(isIncome ? 'Деньги возвращены' : 'Деньги вернули'), findsOneWidget);
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();

      // Деньги вернулись переводом, долг закрылся сам.
      transfer('Айбек Б.', 780, isIncome: !isIncome);
      await t.pumpAndSettle();
      expect(c.debts.all.single.isOpen, isFalse);
      expect(find.text('Долг закрыт: Айбек Б.'), findsNWidgets(2));
      await t.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('пометка видна на главной и в истории сразу', (t) async {
    t.view.physicalSize = const Size(400, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.finance_management/widget'),
      (call) async => call.method.startsWith('has') || call.method.startsWith('is') ? true : null,
    );
    await t.runAsync(c.loadFromStorage);
    c.addTransaction(
      title: 'Перевод: Айбек Б.',
      amount: 780,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: 'cat_other_expense',
      accountId: c.accounts.first.id,
    );
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    await t.pumpWidget(MaterialApp(home: MainNavigationScreen(controller: c)));
    await settle();
    await t.tap(find.widgetWithText(TransactionTile, 'Перевод: Айбек Б.'));
    await settle();
    await t.tap(find.text('Это долг, мне вернут'));
    await settle();
    await t.tap(find.text('Записать').last);
    await settle();
    expect(find.text('Долг: Айбек Б.'), findsOneWidget);

    // Плашка уходит сама и освобождает меню.
    expect(find.byType(SnackBar), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await settle();
    }
    expect(find.byType(SnackBar), findsNothing);
    await t.tap(find.text('Операции').last);
    await settle();
    expect(find.byType(HistoryTopBar).hitTestable(), findsOneWidget);
    expect(find.text('Долг: Айбек Б.').hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });
}
