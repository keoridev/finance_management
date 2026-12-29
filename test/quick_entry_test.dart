import 'dart:convert';
import 'package:finance_management/l10n/tr.dart';
import 'package:finance_management/models/money_left.dart';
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

  group('a debt and a bill of friends from the island', () {
    final at = DateTime(2026, 12, 10, 14);
    Map<String, dynamic> paid(String id, String? merchant, double amount, {String body = 'Списание', String source = 'notification'}) => {
      'eventId': id, 'source': source, 'bank': 'MBank', 'title': 'MBank', 'merchant': merchant, 'amount': amount,
      'currency': 'KGS', 'isIncome': false, 'body': body, 'timestamp': at.millisecondsSinceEpoch,
    };
    late FinanceController c;

    setUp(() async {
      MerchantMemoryService.reset();
      await MerchantMemoryService.init();
      c = FinanceController();
    });
    tearDown(() => c.dispose());

    test('a transfer to a person can be a debt, a shop cannot', () async {
      final debt = (await QuickBook.categoryOf(paid('1', 'Айбек Б.', 500)))!['debt'] as Map;
      expect((debt['told'], debt['detail']), ('Айбек Б. вернёт 500\u00A0сом', 'В долгах до 31 декабря'));
      expect((await QuickBook.categoryOf(paid('1', 'Globus', 500)))!.containsKey('debt'), isFalse);
      final nameless = (await QuickBook.categoryOf(paid('1', null, 500, body: 'Перевод 500 сом')))!['debt'] as Map;
      expect(nameless['told'], 'Вам вернут 500\u00A0сом');
    });

    test('a bill of a cafe is offered in parts', () async {
      final answer = (await QuickBook.categoryOf(paid('1', 'Кафе Фаиза', 1250)))!;
      expect((answer['category'] as Map)['isShared'], isTrue);
      final three = (answer['splits'] as List)[1] as Map;
      expect((three['name'], three['part'], three['told']),
          ('На троих', 'по 416,66\u00A0сом', 'Друзья вернут 833,32\u00A0сом'));
    });

    test('the app writes them down, changes them and takes them back', () async {
      c.importBankEvent(paid('1', 'Айбек Б.', 500));
      Map<String, dynamic> settle(Map<String, dynamic> more) => {'source': 'debt', 'target': '1', ...more};
      c.importBankEvent(settle({'people': 0}));
      final debt = c.debts.all.single;
      expect((debt.person, debt.amount, debt.isMine, debt.due), ('Айбек Б.', 500, false, DateTime(2026, 12, 31)));
      // The money itself is not touched.
      expect(c.transactions.single.amount, 500);

      c.importBankEvent(settle({'people': 3}));
      expect(c.debts.all.map((d) => (d.person, d.amount)).toSet(), {('Друг 1', 166.66), ('Друг 2', 166.66)});
      c.importBankEvent(settle({'isUndone': true}));
      expect(c.debts.all, isEmpty);

      c.importBankEvent(settle({'people': 0}));
      c.importBankEvent({'source': 'undo', 'target': '1'});
      expect((c.debts.all.length, c.transactions.length), (0, 0));
      c.importBankEvent(settle({'people': 0}));
      expect(c.debts.all, isEmpty);
    });

    test('on the iPhone a payment told twice is recorded once and keeps the answer', () {
      c.importBankEvent(paid('a', 'Coffee Zubr', 180, source: 'iphone'));
      final again = c.importBankEvent(paid('b', 'Coffee Zubr', 180, source: 'iphone'));
      expect(again.outcome, BankEventOutcome.duplicate);
      c.importBankEvent({'source': 'category', 'target': 'b', 'categoryId': 'cat_groceries'});
      expect(c.transactions.single.categoryId, 'cat_groceries');
      // Taking the second back must not take the first.
      c.importBankEvent({'source': 'undo', 'target': 'b'});
      expect(c.transactions, hasLength(1));
    });
  });

  group('what is left after a payment', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    MoneyLeft saved({double free = 5000, double spent = 360, int days = 5, Map<String, String> seen = const {}}) => MoneyLeft(
      day: now, free: free, until: today.add(Duration(days: days - 1)), isToSalary: true, spentToday: spent, seen: seen,
      limits: {'cat_restaurants': (limit: 8000, spent: 6800)}, planned: {'Аренда': 25000}, aside: {'cat_savings'},
    );
    Map<String, dynamic> paid(String id, String merchant, double amount) => {
      'eventId': id, 'source': 'notification', 'title': 'MBank', 'merchant': merchant, 'amount': amount,
      'currency': 'KGS', 'isIncome': false, 'body': 'Списание', 'timestamp': now.millisecondsSinceEpoch,
    };
    Future<Map<String, dynamic>> ask(MoneyLeft left, List<Map<String, dynamic>> queue, {bool isHidden = false}) async {
      SharedPreferences.setMockInitialValues({
        'arc_language': 'ru', 'arc_sums_hidden': isHidden,
        MoneyLeft.storageKey: left.encode(), 'arc_pending_bank_notifications': jsonEncode(queue),
      });
      return (await QuickBook.categoryOf(queue.last))!;
    }

    test('the payments that wait are counted once each', () async {
      final a = paid('1', 'Globus', 200), b = paid('2', 'Айбек Б.', 160);
      // (5000 + 360) / 5 = 1072 for the day, 360 + 360 are gone.
      expect((await ask(saved(), [a, b]))['hint'], 'Сегодня можно ещё 352\u00A0сом');
      expect((await ask(saved(free: 4640, spent: 720, seen: {'bank_1': 'x', 'bank_2': 'x'}), [a, b]))['hint'],
          'Сегодня можно ещё 352\u00A0сом');
      expect((await ask(saved(), [a, {'source': 'undo', 'target': '1'}, b]))['hint'], 'Сегодня можно ещё 552\u00A0сом');
    });

    test('the rent was counted beforehand', () async {
      expect((await ask(saved(), [paid('1', 'Аренда', 25000)]))['hint'], 'Сегодня можно ещё 712\u00A0сом');
    });

    test('when the day is spent it says what is next', () async {
      expect((await ask(saved(), [paid('1', 'Globus', 1000)]))['hint'], 'На сегодня всё, дальше по 1\u00A0000\u00A0сом в день');
      expect((await ask(saved(), [paid('1', 'Globus', 6000)]))['hint'], 'Свободных денег до зарплаты нет');
    });

    test('old days and hidden sums say nothing', () async {
      expect((await ask(saved(days: 0), [paid('1', 'Globus', 100)])).containsKey('hint'), isFalse);
      expect((await ask(saved(), [paid('1', 'Кафе Фаиза', 900)], isHidden: true)).containsKey('hint'), isFalse);
      SharedPreferences.setMockInitialValues({'arc_language': 'ru'});
      await QuickBook.categoryOf(paid('1', 'Globus', 100));
    });

    test('a limit that is nearly gone is said with its category', () async {
      String? limit(Map<String, dynamic> answer) => (answer['category'] as Map)['limit'] as String?;
      expect(limit(await ask(saved(), [paid('1', 'Кафе Фаиза', 560)])), 'По лимиту осталось 640\u00A0сом');
      expect(limit(await ask(saved(), [paid('1', 'Кафе Фаиза', 1500)])), 'Лимит превышен на 300\u00A0сом');
      expect(limit(await ask(saved(), [paid('1', 'Globus', 100)])), isNull);
      // The app has it in the limit already.
      expect(limit(await ask(saved(seen: {'bank_1': 'cat_restaurants'}), [paid('1', 'Кафе Фаиза', 560)])),
          'По лимиту осталось 1\u00A0200\u00A0сом');
    });

    test('the app writes down what the island needs', () {
      final c = FinanceController();
      addTearDown(c.dispose);
      c.updateBudget('cat_groceries', 3000);
      c.importBankEvent(paid('7', 'Globus', 400));
      final left = MoneyLeft.decode(c.moneyLeft.encode())!;
      expect(left.limits['cat_groceries'], (limit: 3000.0, spent: 400.0));
      expect((left.spentToday, left.seen['bank_7']), (400, 'cat_groceries'));
      expect(left.free, c.widgetAllowance.free);
      expect(left.daysLeft, c.widgetAllowance.daysLeft);
      expect(MoneyLeft.decode('{"day":1}'), isNull);
    });
  });
}
