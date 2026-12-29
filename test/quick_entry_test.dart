import 'dart:convert';
import 'package:finance_management/l10n/tr.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/quick_entry.dart';
import 'package:finance_management/services/merchant_memory_service.dart';
import 'package:finance_management/services/quick_book.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('com.example.finance_management/phrase');

const _accounts =
    '[{"id":"a1","name":"Зарплатная","bankName":"MBank","balance":5000,"type":0,"color":4278190080},'
    '{"id":"a2","name":"Наличные","bankName":"Наличные","balance":100,"type":1,"color":4278190080}]';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('ru_RU'));
  setUp(() => SharedPreferences.setMockInitialValues({'arc_accounts_v1': _accounts, 'arc_language': 'ru'}));
  tearDown(() => AppLanguage.current = AppLanguage.ru);

  test('the closed app understands a phrase with the accounts of the person', () async {
    final answer = await QuickBook.answer('такси 200, обед 350 с зарплатной');
    final events = (jsonDecode(answer['events']!) as List).cast<Map<String, dynamic>>();
    expect(events.map((e) => (e['title'], e['amount'], e['categoryId'], e['accountId'])), [
      ('Такси', 200, 'cat_transport', null),
      ('Обед', 350, 'cat_restaurants', 'a1'),
    ]);
    expect(events.map((e) => e['eventId']).toSet(), hasLength(2));
    expect(answer['told'], 'Такси, 200\u00A0сом; Обед, 350\u00A0сом');
  });

  test('a phrase from the watch keeps the day it was said', () async {
    final said = DateTime(2026, 12, 20, 21, 5);
    final answer = await QuickBook.answer('такси 200', now: said);
    final event = (jsonDecode(answer['events']!) as List).single as Map<String, dynamic>;
    expect(DateTime.fromMillisecondsSinceEpoch(event['timestamp'] as int), said);
  });

  test('without a sum nothing is recorded and it is said why', () async {
    final answer = await QuickBook.answer('такси');
    expect(answer['events'], '[]');
    expect(answer['told'], startsWith('Не хватает суммы'));
  });

  test('hidden sums stay hidden in the shade', () async {
    SharedPreferences.setMockInitialValues({'arc_accounts_v1': _accounts, 'arc_sums_hidden': true, 'arc_language': 'ru'});
    expect((await QuickBook.answer('такси 200'))['told'], 'Такси, *** сом');
    SharedPreferences.setMockInitialValues({'arc_language': 'ru'});
    await QuickBook.answer('такси 200');
  });

  test('the app takes the record once, undoes it and does not bring it back', () async {
    MerchantMemoryService.reset();
    await MerchantMemoryService.init();
    final controller = FinanceController();
    addTearDown(controller.dispose);
    final book = QuickBook(accounts: controller.accounts, categories: controller.categories);
    final entries = book.read('чыгым 90');
    final event = QuickBook.events(entries, chosen: {entries.single.title: 'cat_shopping'}, said: 'чыгым 90').single;

    expect(controller.importBankEvent(event).outcome, BankEventOutcome.added);
    expect(controller.importBankEvent(event).outcome, BankEventOutcome.duplicate);
    final saved = controller.transactions.single;
    expect((saved.amount, saved.categoryId, saved.type), (90, 'cat_shopping', TransactionType.expense));
    expect(saved.note, contains('чыгым 90'));

    controller.importBankEvent({'source': 'undo', 'eventId': 'undo_1', 'target': event['eventId']});
    expect(controller.transactions, isEmpty);
    // The queue is read again when the app starts anew.
    controller.importBankEvent(event);
    expect(controller.transactions, isEmpty);
  });

  test('cash from a machine moves to the cash account', () async {
    final controller = FinanceController();
    addTearDown(controller.dispose);
    final book = QuickBook(accounts: controller.accounts, categories: controller.categories);
    final event = QuickBook.events(book.read('снял 5000 в банкомате')).single;
    controller.importBankEvent(event);
    expect(controller.transactions.single.type, TransactionType.transfer);
  });

  group('the window over other apps', () {
    late List<MethodCall> calls;

    Future<void> open(WidgetTester t, {required Future<String?> Function() heard}) async {
      calls = [];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        return call.method == 'heard' ? await heard() : null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, null));
      final book = (await t.runAsync(QuickBook.open))!;
      await t.pumpWidget(QuickEntryApp(book: book));
      await t.pumpAndSettle();
    }

    List<String> told() => [for (final c in calls) c.method];

    testWidgets('records at once and closes by itself', (t) async {
      await open(t, heard: () async => 'такси 200');
      expect(told(), ['heard', 'save']);
      expect(find.text('Такси'), findsOneWidget);
      expect(find.text('Транспорт, Зарплатная'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
      expect(told(), ['heard', 'save', 'close']);
    });

    testWidgets('is undone and corrected', (t) async {
      await open(t, heard: () async => 'такси 200');
      await t.tap(find.text('Исправить'));
      await t.pumpAndSettle();
      final id = (jsonDecode(calls[1].arguments as String) as List).single['eventId'];
      expect(calls.last.method, 'undo');
      expect(calls.last.arguments, [id]);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'такси 200');
      await t.enterText(find.byType(TextField), 'такси 250');
      await t.pump();
      await t.tap(find.text('Записать'));
      await t.pumpAndSettle();
      expect(jsonDecode(calls.last.arguments as String), [containsPair('amount', 250)]);
      await t.tap(find.text('Отменить'));
      await t.pumpAndSettle();
      expect(told(), ['heard', 'save', 'undo', 'save', 'undo', 'close']);
    });

    testWidgets('gives the keyboard when nothing was heard', (t) async {
      await open(t, heard: () async => throw PlatformException(code: 'no_speech'));
      expect(find.byType(TextField), findsOneWidget);
      await t.tapAt(const Offset(10, 10));
      expect(told().last, 'close');
    });
  });

  group('the category of a payment while the app is closed', () {
    Map<String, dynamic> paid(String? merchant, {bool isIncome = false, String body = 'Списание 500 KGS'}) => {
      'eventId': '1_1', 'source': 'notification', 'status': 'CONFIRMED_PUSH', 'bank': 'MBank', 'title': 'MBank',
      'merchant': merchant, 'amount': 500.0, 'currency': 'KGS', 'isIncome': isIncome, 'body': body,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    test('a known shop is told, an unknown one is asked about', () async {
      final known = (await QuickBook.categoryOf(paid('Globus')))!;
      expect((known['category'] as Map)['name'], 'Продукты');
      final asked = (await QuickBook.categoryOf(paid('Айбек Б.')))!;
      expect(asked['category'], isNull);
      expect(asked['shop'], 'Айбек Б.');
      final ids = [for (final c in asked['choices'] as List) (c as Map)['id']];
      expect(ids, hasLength(9));
      expect(ids.last, 'cat_other_expense');
      expect(ids, isNot(contains('cat_salary')));
      expect(await QuickBook.categoryOf(paid('Айбек Б.', isIncome: true)), isNull);
    });

    test('nothing to remember when the bank gave no name', () async {
      final asked = (await QuickBook.categoryOf(paid(null)))!;
      expect((asked['title'], asked['shop'], asked['category']), ('Платёж', '', null));
    });

    test('the likely category comes first', () async {
      await QuickBook.learn('Zubr Hall', 'cat_entertainment');
      final asked = (await QuickBook.categoryOf(paid('Нурлан К.')))!;
      expect(((asked['choices'] as List).first as Map)['id'], 'cat_entertainment');
    });

    test('a choice is remembered for the next payment, «other» too', () async {
      await QuickBook.learn('Айбек Б.', 'cat_housing');
      final next = (await QuickBook.categoryOf(paid('Айбек Б.')))!;
      expect((next['category'] as Map)['id'], 'cat_housing');
      await QuickBook.learn('Айбек Б.', 'cat_other_expense');
      final other = (await QuickBook.categoryOf(paid('Айбек Б.')))!;
      expect((other['category'] as Map)['id'], 'cat_other_expense');
    });

    test('the app takes the choice from the queue and learns it', () async {
      MerchantMemoryService.reset();
      await MerchantMemoryService.init();
      final controller = FinanceController();
      addTearDown(controller.dispose);
      controller.importBankEvent(paid('Айбек Б.'));
      final choice = {'eventId': 'category_1_1_5', 'source': 'category', 'target': '1_1', 'categoryId': 'cat_housing'};
      controller.importBankEvent(choice);
      expect(controller.transactions.first.categoryId, 'cat_housing');
      expect(MerchantMemoryService.learnedCategory('Айбек Б.'), 'cat_housing');
      // A category of income or one that is gone changes nothing.
      controller.importBankEvent({...choice, 'categoryId': 'cat_salary'});
      controller.importBankEvent({...choice, 'categoryId': 'nothing'});
      controller.importBankEvent({...choice, 'target': 'unknown'});
      expect(controller.transactions.first.categoryId, 'cat_housing');
      expect(controller.transactions, hasLength(1));
    });
  });
}
