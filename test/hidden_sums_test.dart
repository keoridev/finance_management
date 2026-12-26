import 'package:finance_management/main.dart';
import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// «12 345», «150,50», but not «30 дней» or «4820».
final _money = RegExp(r'\d[\d\s,]*\s*сом');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  DatabaseService.mockDatabaseFactory = databaseFactoryFfi;

  testWidgets('hidden sums are not on any tab nor on the widgets', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.finance_management/widget'),
      (call) async {
        if (call.method == 'syncWidgetData') sent.add(call.arguments as Map<Object?, Object?>);
        if (call.method.startsWith('has') || call.method.startsWith('is')) return true;
        return null;
      },
    );

    final controller = FinanceController();
    addTearDown(controller.dispose);
    await tester.runAsync(controller.loadFromStorage);
    controller
      ..addAccount(name: 'Bakai', bankName: 'Bakai', initialBalance: 12345, type: AccountType.card, color: Colors.teal)
      ..addTransaction(
        title: 'Обед',
        amount: 678,
        date: DateTime.now(),
        type: TransactionType.expense,
        categoryId: 'cat_food',
        accountId: controller.accounts.last.id,
      )
      ..addSavingsGoal(title: 'Велосипед', targetAmount: 40000, icon: Icons.star, color: Colors.teal);

    AppearanceSettings.instance.toggleSums();
    addTearDown(() {
      if (CurrencyFormatter.isHidden) AppearanceSettings.instance.toggleSums();
    });
    await tester.pumpWidget(FinanceApp(controller: controller));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    for (final tab in ['Операции', 'Аналитика', 'Профиль', 'Главная']) {
      await tester.tap(find.text(tab).last);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      final seen = [
        for (final text in tester.widgetList<RichText>(find.byType(RichText))) text.text.toPlainText(),
      ].where((t) => t != 'Отложить 100 сом' && _money.hasMatch(t.replaceAll('***', ''))).toList();
      expect(seen, isEmpty, reason: tab);
    }

    sent.clear();
    AppearanceSettings.instance.toggleSums();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent.last['isHidden'], isFalse);
    expect(sent.last['balance'], matches(_money));
    AppearanceSettings.instance.toggleSums();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent.last['isHidden'], isTrue);
    expect(sent.last['balance'], '*** сом');
    expect(sent.last['todaySpent'], isNot(matches(_money)));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 30));
  });

  test('only what has changed is written, and nothing is lost', () async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.instance.clearAll();
    final day = DateTime(2026, 5, 10, 12);
    Transaction tx(String id, int minute, [double amount = 10]) => Transaction(
      id: id,
      title: id,
      amount: amount,
      date: day.add(Duration(minutes: minute)),
      type: TransactionType.expense,
      categoryId: 'cat_food',
      accountId: 'a',
    );
    Future<List<String>> after(List<Transaction> now) async {
      await DatabaseService.instance.saveFullState(
        accounts: [],
        transactions: now,
        categories: [],
        budgets: [],
        savingsGoals: [],
        recurringPayments: [],
        shortcuts: [],
        noSpendStreak: 0,
        lastWinterCheckInDate: null,
        winterShields: 0,
      );
      final state = await DatabaseService.instance.loadFullState();
      return [for (final t in state!['transactions'] as List<Transaction>) '${t.id} ${t.amount.round()}'];
    }

    final (a, b, c) = (tx('a', 3), tx('b', 2), tx('c', 1));
    expect(await after([a, b, c]), ['a 10', 'b 10', 'c 10']);
    // One is changed, one removed, one added.
    expect(await after([tx('d', 4), a, tx('b', 2, 25)]), ['d 10', 'a 10', 'b 25']);
    // Of the same moment: the order stays.
    expect(await after([tx('f', 5), tx('e', 5), a]), ['f 10', 'e 10', 'a 10']);
    expect(await after([tx('g', 5), tx('f', 5), tx('e', 5), a]), ['g 10', 'f 10', 'e 10', 'a 10']);
    await DatabaseService.instance.clearAll();
    expect(await after([a]), ['a 10']);
  });
}
