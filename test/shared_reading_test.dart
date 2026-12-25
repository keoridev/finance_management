import 'package:finance_management/screens/mbank_sync_screen.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/shared_reading_sheet.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    FinanceController controller,
    Map<String, dynamic> reading,
  ) async {
    tester.view.physicalSize = const Size(360, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => SharedReadingSheet.show(context, controller, reading),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  testWidgets('a shared receipt is written down only after a tap', (tester) async {
    final controller = FinanceController();
    addTearDown(controller.dispose);
    final before = controller.transactions.length;
    await open(tester, controller, {
      'text': 'MBank\nОплата прошла\nGlobus\n650,00 сом',
      'amount': 650.0,
      'currency': 'KGS',
      'merchant': 'Globus',
      'isBalance': false,
    });
    expect(controller.transactions.length, before);

    await tester.tap(find.text('Записать расход'));
    await tester.pump(const Duration(seconds: 1));
    expect(controller.transactions.length, before + 1);
    expect(
      (controller.transactions.first.title, controller.transactions.first.amount),
      ('Globus', 650),
    );
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('an unsure sum is chosen by the person', (tester) async {
    final controller = FinanceController();
    addTearDown(controller.dispose);
    await open(tester, controller, {
      'text': 'Квитанция\n120,00\n4 500,00',
      'candidates': [120.0, 4500.0],
    });
    ElevatedButton button() => tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button().onPressed, isNull);
    await tester.tap(find.text('4500'));
    await tester.pump();
    expect(button().onPressed, isNotNull);
  });

  testWidgets('a shared balance updates the account', (tester) async {
    final controller = FinanceController();
    addTearDown(controller.dispose);
    await open(tester, controller, {
      'text': 'MBank\nГлавная\n5 000 сом',
      'isBalance': true,
      'balances': [
        {'digits': null, 'balance': 5000.0},
      ],
    });
    await tester.tap(find.text('Обновить баланс'));
    await tester.pumpAndSettle();
    expect(controller.accounts.first.balance, 5000);
  });

  test('a payment queued by the iPhone shortcuts is imported once', () {
    final controller = FinanceController();
    addTearDown(controller.dispose);
    final event = {
      'id': 'x',
      'source': 'iphone',
      'amount': 1250.5,
      'currency': 'KGS',
      'isIncome': false,
      'merchant': 'Народный',
      'bank': 'MBank',
      'body': 'Apple Pay\nНародный\n1 250,50 сом',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
    expect(controller.importBankEvent(event).outcome, BankEventOutcome.added);
    // The same receipt read by a tap on the back right after.
    expect(controller.importBankEvent(event).outcome, BankEventOutcome.duplicate);
    expect(controller.transactions.first.title, 'Народный');
  });

  testWidgets('an iPhone gets its own instructions', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = FinanceController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: MBankSyncScreen(controller: controller)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Касание задней панели'), findsOneWidget);
    await tester.tap(find.text('Apple Pay'));
    await tester.pump();
    expect(find.textContaining('Записать оплату Apple Pay'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
