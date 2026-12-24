import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/bank.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/mbank_parser_service.dart';
import 'package:finance_management/services/merchant_memory_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FinanceController controller;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'arc_nbkr_rates_v1': '[]',
    });
    await StorageService.clearAll();
    MerchantMemoryService.reset();
    controller = FinanceController();
    await controller.loadFromStorage();
    controller.updateAccountBalance('acc_mbank', 10000);
  });

  tearDown(() async {
    await controller.saveToStorage();
    controller.dispose();
  });

  Account? card(String bank, String? digits) => controller.accounts
      .where((a) => a.bankName == bank && a.lastDigits == digits)
      .firstOrNull;

  var counter = 0;
  Map<String, dynamic> event(
    String? bank,
    double amount, {
    String? merchant,
    String? digits,
    double? balance,
    bool isIncome = false,
    String currency = 'KGS',
    String body = 'Операция',
  }) => {
    'eventId': 'e${counter++}',
    'status': 'CONFIRMED_UI',
    'source': 'screen',
    'bank': bank,
    'title': bank ?? '',
    'body': body,
    'amount': amount,
    'currency': currency,
    'merchant': merchant,
    'cardDigits': digits,
    'balanceAfter': balance,
    'isIncome': isIncome,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  };

  test('banks are recognised however they are written', () {
    expect(Bank.of('Бакай Банк')?.name, 'Bakai');
    expect(Bank.of('BakAi: Оплата 500 сом')?.name, 'Bakai');
    expect(Bank.of('SIMBANK')?.name, 'Simbank');
    expect(Bank.of('Дос-Кредобанк')?.name, 'Simbank');
    expect(Bank.of('Банк'), isNull);
    expect(Bank.of('Курская улица'), isNull);
  });

  group('Accounts', () {
    test('the screen of a bank fills every card separately', () {
      controller.updateScrapedBankBalance('Simbank', 1500, digits: '1111');
      controller.updateScrapedBankBalance('Simbank', 200, digits: '2222');
      controller.updateScrapedBankBalance('Bakai', 700, digits: '1111');

      expect(card('Simbank', '1111')!.balance, 1500);
      expect(card('Simbank', '2222')!.balance, 200);
      expect(card('Bakai', '1111')!.balance, 700);
      expect(controller.getAccountById('acc_mbank')!.balance, 10000);

      controller.updateScrapedBankBalance('Simbank', 0, digits: '1111');
      expect(card('Simbank', '1111')!.balance, 0);
      expect(controller.accounts, hasLength(4));
    });

    test('an existing account takes the card number', () {
      controller.updateScrapedBankBalance('MBank', 120, digits: '4820');

      final account = controller.accounts.single;
      expect(account.id, 'acc_mbank');
      expect(account.lastDigits, '4820');
      expect(account.balance, 120);
    });

    test('two cards of one account count once', () {
      controller.updateScrapedBankBalance('MBank', 9000, digits: '1111');
      controller.updateScrapedBankBalance('MBank', 9000, digits: '2222');

      expect(controller.totalBalance, 9000);
    });

    test('a payment goes to the card named in it', () {
      controller.updateScrapedBankBalance('Bakai', 1000, digits: '1111');
      controller.updateScrapedBankBalance('Bakai', 2000, digits: '2222');
      controller.importBankEvent(event('Bakai', 300, digits: '2222'));

      expect(card('Bakai', '1111')!.balance, 1000);
      expect(card('Bakai', '2222')!.balance, 1700);
    });

    test('a balance without a card is not guessed among several', () {
      controller.updateScrapedBankBalance('Bakai', 1000, digits: '1111');
      controller.updateScrapedBankBalance('Bakai', 2000, digits: '2222');

      expect(controller.updateScrapedBankBalance('Bakai', 5), isFalse);
      controller.importBankEvent(event('Bakai', 300, balance: 1700));
      expect(card('Bakai', '1111')!.balance, 700);
      expect(card('Bakai', '2222')!.balance, 2000);
    });

    test('the first payment of a new bank opens its account', () {
      controller.importBankEvent(event('Simbank', 300, balance: 4700));
      controller.importBankEvent(event('Bakai', 500));

      expect(card('Simbank', null)!.balance, 4700);
      expect(card('Bakai', null)!.balance, 0);
      expect(controller.getAccountById('acc_mbank')!.balance, 10000);
    });

    test('Google Wallet names only the card', () {
      controller.updateScrapedBankBalance('Simbank', 1500, digits: '1111');
      controller.importBankEvent(event(null, 100, digits: '1111', merchant: 'Globus'));

      expect(card('Simbank', '1111')!.balance, 1400);
      expect(controller.transactions.single.categoryId, 'cat_groceries');
    });

    test('a deleted account does not come back', () async {
      controller.updateScrapedBankBalance('Simbank', 1500, digits: '1111');
      expect(controller.deleteAccount(card('Simbank', '1111')!.id), isTrue);
      await controller.saveToStorage();
      controller.dispose();
      controller = FinanceController();
      await controller.loadFromStorage();

      expect(controller.updateScrapedBankBalance('Simbank', 1500, digits: '1111'), isFalse);
      expect(controller.importBankEvent(event('Simbank', 10)).outcome, BankEventOutcome.ignored);
      expect(controller.accounts, hasLength(1));
      expect(controller.deleteAccount('acc_mbank'), isFalse);
    });
  });

  test('a payment in dollars without a rate is not recorded as som', () {
    final result = controller.importBankEvent(event('MBank', 20, currency: 'USD'));

    expect(result.outcome, BankEventOutcome.unknownRate);
    expect(controller.transactions, isEmpty);
  });

  group('Categories', () {
    String? category(String text) => MBankParserService.parse(text)?.categoryId;

    test('a shop is not found inside another word', () {
      expect(category('Оплата 500 сом. Музыкальная школа'), 'cat_other_expense');
      expect(category('Оплата 500 сом. Бензинова Гульзат'), isNot('cat_shopping'));
      expect(category('Оплата 500 сом. Кузина мастерская'), 'cat_other_expense');
      expect(category('Перевод клиенту Азия К. 500 сом'), 'cat_other_expense');
    });

    test('the more exact name wins', () {
      expect(category('Оплата 500 сом. Яндекс Еда'), 'cat_restaurants');
      expect(category('Оплата 500 сом. Яндекс Go'), 'cat_transport');
      expect(category('Оплата 500 сом. Азия Молл'), 'cat_shopping');
      expect(category('Оплата 500 сом. Аптека в Азия Молл'), isNot('cat_groceries'));
      expect(category('Пополнение баланса MegaCom 200 сом'), 'cat_housing');
      expect(category('Пополнение номера О! 200 сом'), 'cat_housing');
    });

    test('the choice of the person wins and stays with this shop', () async {
      controller.importBankEvent(event('MBank', 100, merchant: 'Globus'));
      controller.updateTransactionCategory(controller.transactions.single.id, 'cat_restaurants');
      controller.importBankEvent(event('Bakai', 50, merchant: 'GLOBUS'));
      controller.importBankEvent(event('Bakai', 50, merchant: 'Фрунзе'));

      final byTitle = {for (final t in controller.transactions) t.title: t.categoryId};
      expect(byTitle['GLOBUS'], 'cat_restaurants');
      expect(byTitle['Фрунзе'], 'cat_groceries');
    });

    test('automatic payments teach nothing', () {
      controller.importBankEvent(event('MBank', 100, merchant: 'Айбек Б.'));
      expect(MerchantMemoryService.learnedCategory('Айбек'), isNull);
    });
  });

  group('Messages', () {
    test('sum, currency and shop', () {
      final parsed = MBankParserService.parse(
        'Bakai: Покупка 1\u00A0250,50 KGS в Globus. Карта *1234. Остаток 5 000 KGS',
      )!;
      expect(parsed.amount, 1250.5);
      expect(parsed.title, 'Globus');
      expect(parsed.cardLastDigits, '1234');
      expect(parsed.balanceAfter, 5000);
      expect(parsed.bank?.name, 'Bakai');
      expect(MBankParserService.parse('Покупка 20 USD. Steam')!.currency, 'USD');
    });

    test('fee and cashback are not the payment', () {
      final parsed = MBankParserService.parse(
        'Комиссия 5 сом. Перевод клиенту Айбек Б. 500 сом. Кэшбэк 3 сом',
      )!;
      expect(parsed.amount, 500);
      expect(parsed.title, 'Айбек Б.');
      expect(parsed.type, TransactionType.expense);
    });
  });

  test('the monthly limit does not depend on the chosen period', () {
    controller.addTransaction(
      title: 'Старое',
      amount: 900,
      date: DateTime(2020),
      type: TransactionType.expense,
      categoryId: 'cat_restaurants',
      accountId: 'acc_mbank',
    );
    expect(controller.budgets, isEmpty);
    controller.updateBudget('cat_restaurants', 500);
    expect(controller.getMonthSpending('cat_restaurants'), 0);
    controller.updateBudget('cat_restaurants', 0);
    expect(controller.budgets, isEmpty);
  });
}
