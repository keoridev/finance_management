import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/widgets/receipt_detail_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ru_RU'));

  Future<List<double>> open(WidgetTester tester, {Size? size}) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    final saved = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReceiptDetailModal(
            transaction: Transaction(
              id: '1',
              title: 'Globus',
              amount: 340.5,
              date: DateTime(2026, 12, 1),
              type: TransactionType.expense,
              categoryId: 'cat_groceries',
              accountId: 'acc_mbank',
            ),
            onAmountChanged: (amount) {
              saved.add(amount);
              return true;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Изменить сумму'));
    await tester.pumpAndSettle();
    return saved;
  }

  testWidgets('saves an amount typed with a comma', (tester) async {
    final saved = await open(tester);
    expect(find.text('340,50'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '99,9');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();

    expect(saved, [99.9]);
    expect(find.textContaining('99,90'), findsOneWidget);
  });

  testWidgets('rejects an empty or zero amount', (tester) async {
    final saved = await open(tester);
    for (final text in ['', '0']) {
      await tester.enterText(find.byType(TextField), text);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(find.text('Введите сумму больше нуля'), findsOneWidget);
    }
    expect(saved, isEmpty);
  });

  testWidgets('cancel keeps the amount, also on a small screen', (tester) async {
    final saved = await open(tester, size: const Size(320, 568));
    await tester.enterText(find.byType(TextField), '5');
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();

    expect(saved, isEmpty);
    expect(find.textContaining('340,50'), findsOneWidget);
  });
}
