import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/add_transaction_modal.dart';
import 'package:finance_management/widgets/transaction_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ru_RU'));

  late FinanceController controller;
  var counter = 0;

  String bakai() => controller.accounts.firstWhere((a) => a.bankName == 'Bakai').id;
  double balance(String id) => controller.getAccountById(id)!.balance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'arc_nbkr_rates_v1': '[]'});
    await StorageService.clearAll();
    controller = FinanceController();
    await controller.loadFromStorage();
    controller.updateAccountBalance('acc_mbank', 10000);
    controller.updateScrapedBankBalance('Bakai', 500, digits: '2222');
  });

  tearDown(() => controller.dispose());

  Map<String, dynamic> event(String bank, double amount, {bool isIncome = false, int ago = 0}) => {
    'eventId': 'transfer${counter++}',
    'status': 'CONFIRMED_UI',
    'source': 'screen',
    'bank': bank,
    'title': bank,
    'body': 'Перевод',
    'amount': amount,
    'currency': 'KGS',
    'isIncome': isIncome,
    'timestamp': DateTime.now().subtract(Duration(minutes: ago)).millisecondsSinceEpoch,
  };

  testWidgets('a transfer moves money and is neither spending nor income', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final spent = controller.periodExpense, earned = controller.periodIncome;

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: AddTransactionModal(controller: controller))),
    );
    await tester.tap(find.text('Перевод'));
    await tester.pump();
    expect(find.text('Категория'), findsNothing);
    for (final digit in '2000'.split('')) {
      await tester.tap(find.text(digit));
    }
    await tester.pump();
    await tester.tap(find.text('Записать перевод'));
    await tester.pump();

    final tx = controller.transactions.first;
    expect((tx.type, tx.toAccountId), (TransactionType.transfer, bakai()));
    expect((balance('acc_mbank'), balance(bakai())), (8000, 2500));
    expect((controller.periodExpense, controller.periodIncome), (spent, earned));

    controller.deleteTransaction(tx.id);
    expect((balance('acc_mbank'), balance(bakai())), (10000, 500));
    controller.restoreTransaction(tx.id);
    expect((balance('acc_mbank'), balance(bakai())), (8000, 2500));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('two halves read from banks become one transfer, and back', (tester) async {
    final income = event('Bakai', 3000, isIncome: true);
    controller.importBankEvent(event('MBank', 3000, ago: 1));
    controller.importBankEvent(income);
    final before = (balance('acc_mbank'), balance(bakai()));
    final count = controller.transactions.length;

    Widget list() => MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: controller,
          builder: (_, _) => TransactionGroup(
            controller: controller,
            transactions: controller.transactions.take(2).toList(),
          ),
        ),
      ),
    );
    await tester.pumpWidget(list());
    await tester.tap(find.text('Это перевод между своими счетами?').first);
    await tester.pump();

    expect(controller.transactions.length, count - 1);
    final Transaction joined = controller.transactions.first;
    expect((joined.type, joined.title), (TransactionType.transfer, 'Перевод на Bakai'));
    expect((balance('acc_mbank'), balance(bakai())), before);

    // The bank shows the same receipt again.
    controller.importBankEvent(income);
    expect(controller.transactions.length, count - 1);

    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Вернуть'));
    await tester.pump();
    expect(controller.transactions.length, count);
    expect((balance('acc_mbank'), balance(bakai())), before);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  test('different sums, accounts and times are not one transfer', () {
    controller.importBankEvent(event('MBank', 700, ago: 30));
    controller.importBankEvent(event('Bakai', 700, isIncome: true));
    controller.importBankEvent(event('MBank', 701, ago: 1));
    controller.importBankEvent(event('MBank', 700, isIncome: true, ago: 29));
    for (final tx in controller.transactions) {
      expect(controller.counterpartOf(tx), isNull, reason: '${tx.title} ${tx.amount}');
    }
  });
}
