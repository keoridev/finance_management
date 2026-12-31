import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/mbank_parser_service.dart';
import 'package:finance_management/services/merchant_memory_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/bank_reading_check.dart';
import 'package:finance_management/widgets/missed_notes_card.dart';
import 'package:finance_management/widgets/receipt_detail_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// The person pays by touch, and the wallet tells about it instead of the bank.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FinanceController controller;

  Future<void> open() async {
    controller = FinanceController();
    await controller.loadFromStorage();
  }

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'arc_nbkr_rates_v1': '[]'});
    await initializeDateFormatting('ru_RU');
    await StorageService.clearAll();
    await DatabaseService.instance.clearAll();
    MerchantMemoryService.reset();
    await open();
    controller.updateAccountBalance('acc_mbank', 1000);
  });

  tearDown(() async {
    await controller.saveToStorage();
    controller.dispose();
  });

  var counter = 0;
  Map<String, dynamic> event(String? bank, double amount, String body, {String? merchant, String? digits, bool isIncome = false}) => {
    'eventId': 'w${counter++}',
    'status': 'CONFIRMED_PUSH',
    'source': 'notification',
    'bank': bank,
    'title': bank ?? '',
    'body': body,
    'amount': amount,
    'currency': 'KGS',
    'merchant': merchant,
    'cardDigits': digits,
    'isIncome': isIncome,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  };
  Account account(String bank) => controller.accounts.firstWhere((a) => a.bankName == bank);

  test('a payment by touch goes to the bank of the card', () {
    controller.updateScrapedBankBalance('Simbank', 500);
    controller.importBankEvent(
      event('Simbank', 159.98, '159,98 KGS с карты Simbank ••3570', merchant: 'ASIA 45-2', digits: '3570'),
    );
    expect(controller.transactions.single.accountId, account('Simbank').id);
    expect(account('Simbank').balance, closeTo(340.02, 0.001));
    expect(account('MBank').balance, 1000);
  });

  test('money that came to Simbank is named after the sender', () {
    controller.importBankEvent(event('Simbank', 5, '🤑 5 с\u0332. Мамбеткулов О.А.\nELQR', isIncome: true));
    final tx = controller.transactions.single;
    expect(tx.type, TransactionType.income);
    expect(tx.title, 'Перевод: Мамбеткулов О.А.');

    final pasted = MBankParserService.parse('🤑 5 с\u0332\nМамбеткулов О.А.\nELQR')!;
    expect(pasted.type, TransactionType.income);
    expect(pasted.amount, 5);
  });

  test('from MBank to Simbank by QR is one transfer', () {
    controller.importBankEvent(event('MBank', 5, 'Покупка: 5 KGS\nПеревод по QR'));
    controller.importBankEvent(event('Simbank', 5, '🤑 5 с. Мамбеткулов О.А.\nELQR', isIncome: true));
    final [a, b] = controller.transactions.toList();
    expect(controller.counterpartOf(a)?.id, b.id);
  });

  test('a card of an unknown bank stays where the person has put it', () async {
    controller.updateScrapedBankBalance('Bakai', 500);
    for (final shop in ['Globus', 'Фрунзе']) {
      controller.importBankEvent(event(null, 100, '100 KGS с карты Visa ••1234', merchant: shop, digits: '1234'));
    }
    expect(account('MBank').balance, 800);

    final first = controller.transactions.first;
    expect(controller.moveToAccount(first.id, account('Bakai').id), 1);
    expect(controller.transactions.every((t) => t.accountId == account('Bakai').id), isTrue);
    expect(account('MBank').balance, 1000);
    expect(account('Bakai').balance, 300);

    await controller.saveToStorage();
    controller.dispose();
    await open();
    controller.importBankEvent(event(null, 50, '50 KGS с карты Visa ••1234', merchant: 'Globus', digits: '1234'));
    expect(account('Bakai').balance, 250);
  });

  test('payments put on a wrong bank before are moved once', () async {
    controller.updateScrapedBankBalance('Simbank', 500);
    // As an earlier version recorded it: without the bank.
    controller.importBankEvent(event(null, 100, 'ASIA. 100 KGS с карты Simbank ••3570', merchant: 'ASIA', digits: '3570'));
    expect(controller.transactions.single.accountId, 'acc_mbank');
    await controller.saveToStorage();
    controller.dispose();
    await (await SharedPreferences.getInstance()).remove('arc_wallet_payments_repaired');

    await open();
    expect(controller.transactions.single.accountId, account('Simbank').id);
    expect(account('MBank').balance, 1000);
    expect(account('Simbank').balance, 400);

    // What the person changes after that is left alone.
    controller.moveToAccount(controller.transactions.single.id, 'acc_mbank');
    await controller.saveToStorage();
    controller.dispose();
    await open();
    expect(controller.transactions.single.accountId, 'acc_mbank');
  });

  testWidgets('the account is changed in the details of a payment', (tester) async {
    Account bank(String name) => Account(id: name, name: name, bankName: name, balance: 0, type: AccountType.card, color: Colors.teal);
    String? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReceiptDetailModal(
            transaction: Transaction(
              id: 't', title: 'Globus', amount: 100, date: DateTime.now(), type: TransactionType.expense,
              categoryId: 'cat_groceries', accountId: 'MBank',
            ),
            account: bank('MBank'),
            accounts: [bank('MBank'), bank('Simbank')],
            onAccountChanged: (id) {
              chosen = id;
              return 2;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Изменить'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Simbank'));
    await tester.pumpAndSettle();
    expect(chosen, 'Simbank');
    expect(find.byType(ActionChip), findsNothing);
    expect(find.text('Simbank'), findsOneWidget);
    expect(find.textContaining('по этой карте: 2'), findsOneWidget);
  });

  testWidgets('the person tells what the bank did not', (tester) async {
    final note = event('Bakai', 500, '500 сом. Айбек Б.')..remove('isIncome');
    final answers = <bool?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MissedNotesCard(notes: [note], onAnswer: (n, isIncome) => answers.add(isIncome)),
          ),
        ),
      ),
    );
    for (final label in ['Пришли', 'Ушли', 'Не записывать']) {
      await tester.tap(find.text(label));
    }
    expect(answers, [true, false, null]);
    // It goes to the report without digits.
    expect(BankReadingCheck.report('on', const [], [note]), contains('| 000 сом. Айбек Б.'));
  });

  test('the answer is recorded', () {
    for (final isIncome in [true, false]) {
      controller.importBankEvent({...event('Bakai', 500, '500 сом. Айбек Б.'), 'isIncome': isIncome});
    }
    expect(controller.transactions.map((t) => t.type).toSet(), {TransactionType.income, TransactionType.expense});
  });
}
