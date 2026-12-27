import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/add_transaction_modal.dart';
import 'package:finance_management/widgets/amount_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late FinanceController controller;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ru_RU');
    controller = FinanceController();
  });

  test('the sum is typed by digits', () {
    final amount = TypedAmount();
    void type(String keys) => keys.split('').forEach(amount.add);
    expect((amount.shown, amount.amount), ('0', 0));
    type('0012500,509');
    expect((amount.shown, amount.amount), ('12\u00A0500,50', 12500.5));
    amount
      ..erase()
      ..erase()
      ..erase();
    expect(amount.amount, 12500);
    amount.value = '';
    type(',5');
    expect((amount.shown, amount.amount), ('0,5', 0.5));
    amount.value = '';
    type('1234567890123');
    expect(amount.amount, 123456789);
    expect(TypedAmount(99.9).value, '99,90');
    amount.dispose();
  });

  Future<void> open(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => AddTransactionModal.show(context, controller),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets('a payment of yesterday gets its category from the name', (tester) async {
    await open(tester);
    ElevatedButton save() => tester.widget(find.widgetWithText(ElevatedButton, 'Записать расход'));
    expect(save().onPressed, isNull);

    for (final digit in '250'.split('')) {
      await tester.tap(find.text(digit));
    }
    await tester.enterText(find.byType(TextField), 'Такси');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сегодня'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вчера'));
    await tester.pumpAndSettle();
    expect(find.text('7'), findsOneWidget, reason: 'the digits are back');
    await tester.tap(find.text('Записать расход'));
    await tester.pump();

    final t = controller.transactions.firstWhere((t) => t.title == 'Такси');
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    expect((t.amount, t.type, t.categoryId), (250, TransactionType.expense, 'cat_transport'));
    expect(t.date.day, yesterday.day);
    await close(tester);
  });

  testWidgets('without a name and a category it is not put into the first one', (tester) async {
    await open(tester);
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('Записать расход'));
    await tester.pump();
    expect(controller.transactions.first.categoryId, 'cat_other_expense');
    await close(tester);
  });

  testWidgets('it fits a small phone with large letters and the keyboard', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await open(tester, size: const Size(320, 568));
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Записать расход').hitTestable(), findsOneWidget);
    await close(tester);
  });
}
