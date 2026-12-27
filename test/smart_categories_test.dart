import 'dart:convert';
import 'dart:io';
import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/mbank_parser_service.dart';
import 'package:finance_management/services/merchant_memory_service.dart';
import 'package:finance_management/services/phrase_parser.dart';
import 'package:finance_management/services/smart_categories.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MerchantMemoryService.reset();
    await MerchantMemoryService.init();
  });

  test('counts the same as the training script', () async {
    final model = SmartCategories.read(await rootBundle.load(SmartCategories.asset));
    final samples = jsonDecode(File('test/fixtures/categories.json').readAsStringSync()) as List;
    expect(samples, isNotEmpty);
    for (final [name as String, first as List, chances as List] in samples.cast<List>()) {
      final pieces = SmartCategories.features(name);
      expect(pieces.take(first.length), first, reason: name);
      final own = model.chancesOf(pieces);
      for (var i = 0; i < 8; i++) {
        expect(own[i], closeTo((chances[i] as num).toDouble(), 0.002), reason: name);
      }
    }
  });

  test('knows new shops in Russian, in Kyrgyz and in Latin letters', () {
    expect(SmartCategories.guess('Мясная лавка Бука'), 'cat_groceries');
    expect(SmartCategories.guess('PRODUKTY U ALINY'), 'cat_groceries');
    expect(SmartCategories.guess('Ашкана Дасторкон'), 'cat_restaurants');
    expect(SmartCategories.guess('Стоматология Жемчуг'), 'cat_health');
    expect(SmartCategories.guess('Шиномонтаж 24'), 'cat_transport');
    expect(SmartCategories.guess('Салон красоты Богиня'), 'cat_shopping');
  });

  test('is silent about people and companies', () {
    for (final name in ['Асанов Бекзат', 'Гульнара Т.', 'ОсОО Глобал Инвест', 'Терминал 004512', '', '777']) {
      expect(SmartCategories.guess(name), isNull, reason: name);
    }
  });

  test('a correction works for the same kind of names and leaves the others alone', () async {
    expect(SmartCategories.guess('Салон красоты Богиня'), 'cat_shopping');
    await MerchantMemoryService.learnMerchant('Салон красоты Богиня', 'cat_custom_beauty');
    expect(SmartCategories.guess('Салон красоты Амина'), 'cat_custom_beauty');
    expect(SmartCategories.guess('Мясная лавка Бука'), 'cat_groceries');
    expect(SmartCategories.guess('Стоматология Жемчуг'), 'cat_health');

    // It is remembered, and forgotten on request.
    MerchantMemoryService.reset();
    await MerchantMemoryService.init();
    expect(SmartCategories.guess('Салон красоты Амина'), 'cat_custom_beauty');
    await MerchantMemoryService.forgetAll();
    expect(SmartCategories.guess('Салон красоты Амина'), 'cat_shopping');
  });

  test('helps where the list of shops is silent, and can be switched off', () async {
    Map<String, dynamic> event(String shop, String text) =>
        {'source': 'screen', 'amount': 500.0, 'merchant': shop, 'body': text};
    expect(MBankParserService.fromEvent(event('Шиномонтаж 24', 'Оплата'))!.categoryId, 'cat_transport');
    // A transfer to somebody is not a purchase.
    expect(MBankParserService.fromEvent(event('Шиномонтаж 24', 'Перевод'))!.categoryId, 'cat_other_expense');

    final card = Account(id: 'a', name: 'Карта', bankName: 'MBank', balance: 0, type: AccountType.card, color: const Color(0xFF000000));
    String phrase() =>
        PhraseParser.parse('стрижка 700', accounts: [card], now: DateTime(2026)).single.categoryId;
    expect(phrase(), 'cat_shopping');
    await MerchantMemoryService.setSmart(false);
    expect(phrase(), 'cat_other_expense');
    await MerchantMemoryService.setSmart(true);
  });

  test('moves the past payments of the shop after a correction', () {
    final controller = FinanceController();
    addTearDown(controller.dispose);
    void pay(String id, String title) => controller.addTransaction(
      id: id, title: title, amount: 100, date: DateTime.now(), type: TransactionType.expense,
      categoryId: 'cat_other_expense', accountId: controller.accounts.first.id,
    );
    pay('1', 'Нур Сервис');
    pay('2', 'Нур Сервис');
    pay('3', 'Другое место');
    expect(controller.updateTransactionCategory('1', 'cat_transport'), isTrue);
    expect(controller.strayPayments('1', 'cat_transport').map((t) => t.id), ['2']);
    expect(controller.moveStrayPayments('1', 'cat_transport'), 1);
    String of(String id) => controller.transactions.firstWhere((t) => t.id == id).categoryId;
    expect([of('2'), of('3')], ['cat_transport', 'cat_other_expense']);
  });
}
