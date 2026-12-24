import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/recurring_payment.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/mbank_parser_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/state/notification_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
  });

  late FinanceController controller;

  Future<FinanceController> load() async {
    final result = FinanceController();
    await result.loadFromStorage();
    return result;
  }

  /// Saves the state and opens the app again.
  Future<void> restart() async {
    await controller.saveToStorage();
    controller.dispose();
    controller = await load();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.clearAll();
    controller = await load();
    controller.updateAccountBalance('acc_mbank', 10000);
  });

  tearDown(() async {
    await controller.saveToStorage();
    controller.dispose();
  });

  double balance() => controller.getAccountById('acc_mbank')!.balance;

  Account accountOf(String bank) =>
      controller.accounts.singleWhere((a) => a.bankName == bank);

  Map<String, dynamic> push(
    String id,
    String body, {
    String title = 'MBank',
    String status = 'CONFIRMED_PUSH',
    DateTime? at,
  }) => {
    'eventId': id,
    'title': title,
    'body': body,
    'status': status,
    'timestamp': (at ?? DateTime.now()).millisecondsSinceEpoch,
  };

  group('Bank import', () {
    test('two equal payments with different ids are both recorded', () {
      final first = controller.importBankEvent(
        push('1', 'Оплата 25 сом. Маршрутка'),
      );
      final second = controller.importBankEvent(
        push('2', 'Оплата 25 сом. Маршрутка'),
      );

      expect(first.outcome, BankEventOutcome.added);
      expect(second.outcome, BankEventOutcome.added);
      expect(balance(), 9950);
    });

    test('the same event is recorded once, even after a restart', () async {
      final event = push('1', 'Оплата 25 сом. Маршрутка');
      controller.importBankEvent(event);
      await restart();

      expect(
        controller.importBankEvent(event).outcome,
        BankEventOutcome.duplicate,
      );
      expect(controller.transactions, hasLength(1));
    });

    test('a deleted transaction does not come back from the queue', () {
      final event = push('1', 'Оплата 25 сом. Маршрутка');
      controller.importBankEvent(event);
      controller.deleteTransaction(controller.transactions.first.id);

      expect(
        controller.importBankEvent(event).outcome,
        BankEventOutcome.duplicate,
      );
      expect(controller.transactions, isEmpty);
    });

    test('a push-verified payment is recorded if the app was closed', () {
      final result = controller.importBankEvent(
        push('1', 'Оплата 700 сом. Globus', status: 'VERIFIED_BY_PUSH'),
      );

      expect(result.outcome, BankEventOutcome.added);
      expect(controller.transactions.single.amount, 700);
    });

    test('a push confirming a known payment only updates the balance', () {
      controller.importBankEvent(push('1', 'Оплата 700 сом. Globus'));
      final result = controller.importBankEvent(
        push(
          '1',
          'Оплата 700 сом. Globus. Баланс: 5000 сом',
          status: 'VERIFIED_BY_PUSH',
        ),
      );

      expect(result.outcome, BankEventOutcome.verified);
      expect(controller.transactions, hasLength(1));
      expect(balance(), 5000);
    });

    test('480 and 350000 som are ordinary amounts', () {
      controller.importBankEvent(push('1', 'Оплата 480 сом. Cafe'));
      controller.importBankEvent(push('2', 'Пополнение 350000 сом'));

      expect(controller.transactions.map((t) => t.amount), {480, 350000});
    });

    test('an incoming transfer with a balance is a transaction', () {
      final result = controller.importBankEvent(
        push('1', 'Вам перевели 1500 сом от Айбек. Баланс: 3000 сом'),
      );

      expect(result.outcome, BankEventOutcome.added);
      final tx = controller.transactions.single;
      expect(tx.amount, 1500);
      expect(tx.type, TransactionType.income);
      expect(tx.title, 'Перевод: Айбек');
      expect(balance(), 3000);
    });

    test('a phone number does not turn an expense into income', () {
      final parsed = MBankParserService.parse(
        'Перевод клиенту +996 700 123456 на 500 сом',
      );

      expect(parsed!.type, TransactionType.expense);
      expect(parsed.amount, 500);
    });

    test('a queued payment keeps its own date', () {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      controller.importBankEvent(
        push('1', 'Оплата 100 сом. Globus', at: yesterday),
      );

      expect(controller.transactions.single.date.day, yesterday.day);
    });

    test('another bank has its own account and balance', () {
      controller.importBankEvent(
        push('1', 'Оплата 100 сом. Баланс: 77 сом', title: 'Optima'),
      );

      expect(balance(), 10000);
      expect(accountOf('Optima').balance, 77);
      expect(controller.updateScrapedBankBalance('Optima', 60), isTrue);
      expect(accountOf('Optima').balance, 60);
      expect(balance(), 10000);
    });

    test('quick sheet keeps the typed amount and category', () {
      controller.importBankEvent({
        ...push(
          's1',
          '−25 сом • Записано через шторку',
          title: 'Расход: Такси',
        ),
        'source': 'quick_sheet',
        'amount': 25.5,
        'categoryId': 'cat_transport',
      });

      expect(controller.transactions.single.amount, 25.5);
      expect(controller.transactions.single.categoryId, 'cat_transport');
    });
  });

  group('Persistence', () {
    test('deleted items stay deleted after a restart', () async {
      controller.deleteRecurringPayment('rec_yandex');
      for (final s in controller.quickShortcuts) {
        controller.deleteQuickShortcut(s.id);
      }
      await restart();

      expect(controller.recurringPayments, isEmpty);
      expect(controller.quickShortcuts, isEmpty);
    });

    test('custom icons survive a restart', () async {
      controller.addCategory(
        name: 'Питомцы',
        icon: Icons.pets_rounded,
        color: Colors.red,
        type: TransactionType.expense,
      );
      controller.addRecurringPayment(
        title: 'Корм',
        amount: 100,
        frequency: RecurringFrequency.monthly,
        categoryId: 'cat_health',
        accountId: 'acc_mbank',
        nextDueDate: DateTime(2027, 1, 31),
        icon: Icons.pets_rounded,
      );
      await restart();

      final category = controller.categories.firstWhere(
        (c) => c.name == 'Питомцы',
      );
      final payment = controller.recurringPayments.last;
      expect(category.icon, Icons.pets_rounded);
      expect(payment.customIcon, Icons.pets_rounded);
      expect(payment.anchorDay, 31);
    });

    test('workout penalty and discipline steps survive a restart', () async {
      controller.completeNextDisciplineStep();
      controller.updateBudget('cat_entertainment', 100);
      controller.addTransaction(
        title: 'Клуб',
        amount: 500,
        date: DateTime.now(),
        type: TransactionType.expense,
        categoryId: 'cat_entertainment',
        accountId: 'acc_mbank',
      );
      await restart();

      expect(controller.dailyDisciplineSteps, 1);
      expect(controller.activeWorkoutPenalty, isNotNull);

      controller.completeWorkoutPenalty();
      await restart();
      expect(controller.activeWorkoutPenalty, isNull);
    });

    test('a reset winter streak is not checked in after a restart', () async {
      controller.checkInWinterDay();
      await restart();
      controller.resetWinterStreak();
      await restart();

      expect(controller.isWinterCheckedToday, isFalse);
    });

    test('a version 1 database is upgraded without losing data', () async {
      final path = '${await databaseFactoryFfi.getDatabasesPath()}/v1_test.db';
      await databaseFactoryFfi.deleteDatabase(path);
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE recurring_payments (id TEXT PRIMARY KEY, title TEXT)',
            );
            await db.insert('recurring_payments', {'id': 'r1', 'title': 'A'});
          },
        ),
      );
      await old.close();

      final upgraded = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: DatabaseService.dbVersion,
          onUpgrade: DatabaseService.onUpgrade,
        ),
      );
      final row = (await upgraded.query('recurring_payments')).single;
      expect(row['title'], 'A');
      expect(row.containsKey('icon'), isTrue);
      expect(row.containsKey('anchor_day'), isTrue);
      await upgraded.close();
      await databaseFactoryFfi.deleteDatabase(path);
    });

    test('reminder switches are remembered', () async {
      final calls = <MethodCall>[];
      const channel = MethodChannel('com.example.finance_management/widget');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final before = NotificationController()..toggleHourlyReminder(false);
      await pumpEventQueue();
      before.dispose();
      calls.clear();

      final after = NotificationController();
      await pumpEventQueue();
      expect(after.hourlyReminderEnabled, isFalse);
      expect(
        calls
            .where((c) => c.method == 'scheduleRepeatingReminder')
            .map((c) => (c.arguments as Map)['id']),
        [202, 203],
      );
      after.dispose();
    });
  });

  group('Money rules', () {
    void spend(double amount) => controller.addTransaction(
      title: 'Аптека',
      amount: amount,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: 'cat_health',
      accountId: 'acc_mbank',
    );

    test('smart round-up moves the change to the first goal', () {
      controller.toggleSmartRoundUp(true);
      spend(130);

      expect(balance(), 9800);
      expect(controller.savingsGoals.first.currentAmount, 70);
      expect(controller.lastRoundUpAmount, 70);

      spend(200);
      expect(controller.savingsGoals.first.currentAmount, 70);
      expect(controller.lastRoundUpAmount, isNull);
    });

    test('deposits belong to the savings category', () {
      controller.depositToDreamGoal(100);
      controller.depositToGoal(
        goalId: 'goal_dream',
        amount: 100,
        fromAccountId: 'acc_mbank',
      );

      for (final tx in controller.transactions) {
        expect(controller.getCategoryById(tx.categoryId)?.id, 'cat_savings');
      }
    });

    test('deleting and restoring a deposit moves the goal progress', () {
      controller.depositToDreamGoal(100);
      final id = controller.transactions.first.id;

      controller.deleteTransaction(id);
      expect(controller.savingsGoals.first.currentAmount, 0);
      expect(balance(), 10000);

      controller.restoreTransaction(id);
      expect(controller.savingsGoals.first.currentAmount, 100);
      expect(balance(), 9900);
    });

    test('correcting an amount moves the balance and survives a restart', () async {
      spend(130);
      final id = controller.transactions.first.id;

      expect(controller.updateTransactionAmount(id, 200.5), isTrue);
      expect(balance(), 9799.5);
      await restart();
      expect(controller.transactions.first.amount, 200.5);
      expect(balance(), 9799.5);

      expect(controller.updateTransactionAmount(id, 0), isFalse);
      expect(controller.updateTransactionAmount(id, double.nan), isFalse);
      expect(controller.updateTransactionAmount('missing', 5), isFalse);
      expect(balance(), 9799.5);
    });

    test('correcting an income changes the balance the other way', () {
      controller.addTransaction(
        title: 'Зарплата',
        amount: 1000,
        date: DateTime.now(),
        type: TransactionType.income,
        categoryId: 'cat_salary',
        accountId: 'acc_mbank',
      );
      controller.updateTransactionAmount(controller.transactions.first.id, 700);

      expect(balance(), 10700);
    });

    test('correcting a deposit moves the goal progress', () {
      controller.depositToDreamGoal(100);
      controller.updateTransactionAmount(controller.transactions.first.id, 250);

      expect(controller.savingsGoals.first.currentAmount, 250);
      expect(balance(), 9750);
    });

    test('an unknown category falls back to «other»', () {
      controller.addTransaction(
        title: 'X',
        amount: 10,
        date: DateTime.now(),
        type: TransactionType.expense,
        categoryId: 'cat_missing',
        accountId: 'acc_mbank',
      );

      expect(controller.transactions.first.categoryId, 'cat_other_expense');
    });

    test('a monthly payment on the 31st does not drift', () {
      const monthly = RecurringFrequency.monthly;
      final february = monthly.computeNextDate(
        DateTime(2027, 1, 31),
        anchorDay: 31,
      );
      final march = monthly.computeNextDate(february, anchorDay: 31);

      expect(february, DateTime(2027, 2, 28));
      expect(march, DateTime(2027, 3, 31));
      expect(
        RecurringFrequency.yearly.computeNextDate(DateTime(2028, 2, 29)),
        DateTime(2029, 2, 28),
      );
    });
  });
}
