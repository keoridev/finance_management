import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/bank_reading_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?>? taught;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> screen(String result) => {
    'bank': 'Simbank',
    'package': 'com.doscredo.simbank',
    'result': result,
    'texts': ['Баланс', '00 000 с'],
    'timestamp': 0,
  };

  test('every reason has its own explanation', () {
    expect(BankReadingCheck.explainState('on'), isNull);
    final all = {
      BankReadingCheck.explainState('off'),
      BankReadingCheck.explainState('stuck'),
      BankReadingCheck.explainBank([]),
      for (final r in ['balance', 'receipt', 'hidden', 'empty', 'no_balance', 'other'])
        BankReadingCheck.explainBank([screen(r)]),
    };
    expect(all, hasLength(9));
    expect(BankReadingCheck.explainBank([screen('other'), screen('balance')]), 'Баланс прочитан.');
    expect(BankReadingCheck.report('on', [screen('no_balance')]), contains('| 00 000 с'));
  });

  test('sums of a screen are offered with their neighbours', () {
    final places = BankReadingCheck.placesOf({
      'texts': ['Привет', '00 000,00', 'Пополнить', 'Visa', '•• 0000', 'Бонусы 00 с', '00.00.0000'],
    });
    expect(places.first, ('Привет', '00 000,00', 'Пополнить'));
    expect(places.map((p) => p.$2), isNot(contains('•• 0000')));
  });

  testWidgets('a bank that is not read is not hidden by one that is', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.finance_management/widget'),
      (call) async {
        if (call.method == 'teachBalance') taught = Map.from(call.arguments as Map);
        return true;
      },
    );
    await initializeDateFormatting('ru_RU');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankReadingCheck(
              state: 'on',
              ownBanks: const {'MBank', 'Bakai'},
              log: [
                screen('balance'),
                {...screen('no_balance'), 'bank': 'MBank', 'texts': ['Айбек', '00 000,00 с', 'QR']},
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Баланс прочитан.'), findsOneWidget);
    expect(find.textContaining('Экран ещё не видели'), findsOneWidget);

    await tester.tap(find.text('Показать, где баланс'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('00 000,00 с'));
    await tester.pumpAndSettle();
    expect(taught, {'bank': 'MBank', 'above': 'Айбек', 'below': 'QR'});
  });

  test('a refused drop can be confirmed by the person', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = FinanceController();
    await controller.loadFromStorage();
    controller.updateScrapedBankBalance('MBank', 50000);

    expect(controller.updateScrapedBankBalance('MBank', 300), isFalse);
    expect(controller.isRefusedAsDrop(300), isTrue);
    expect(controller.updateScrapedBankBalance('MBank', 300, isTrusted: true), isTrue);
    expect(controller.accounts.first.balance, 300);
    expect(controller.isRefusedAsDrop(300), isFalse);
    controller.dispose();
  });
}
