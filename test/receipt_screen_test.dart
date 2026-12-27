import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/screens/receipt_scanner_screen.dart';
import 'package:finance_management/services/merchant_memory_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';

const _channel = MethodChannel('com.example.finance_management/widget');
const _picker = MethodChannel('plugins.flutter.io/image_picker');

String _qr(DateTime at, int tyiyn) {
  String two(int v) => '$v'.padLeft(2, '0');
  final date = '${at.year}${two(at.month)}${two(at.day)}T${two(at.hour)}${two(at.minute)}00';
  return 'https://tax.salyk.kg/tax-web-control/client/api/v1/ticket?date=$date&sum=$tyiyn&fd_number=1';
}

void main() {
  setUpAll(() => initializeDateFormatting('ru_RU'));

  Future<FinanceController> open(WidgetTester t, {String? qr, String text = ''}) async {
    SharedPreferences.setMockInitialValues({});
    MerchantMemoryService.reset();
    await t.runAsync(MerchantMemoryService.init);
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_picker, (_) async => 'web/icons/Icon-192.png');
    messenger.setMockMethodCallHandler(_channel, (call) async => switch (call.method) {
      'readReceiptQr' => qr,
      'readReceiptText' => text,
      _ => null,
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(_picker, null);
      messenger.setMockMethodCallHandler(_channel, null);
    });
    final controller = FinanceController();
    addTearDown(controller.dispose);
    return controller;
  }

  Future<void> take(WidgetTester t, FinanceController controller) async {
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.current,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => ReceiptScannerScreen(controller: controller)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.runAsync(() async {
      await t.tap(find.text('Снять чек'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await t.pumpAndSettle();
  }

  final letters = File('test/fixtures/receipts/supermarket.txt').readAsStringSync();

  testWidgets('a receipt becomes a record with its shop, sum and time', (t) async {
    final at = DateTime.now().subtract(const Duration(hours: 5));
    final controller = await open(t, qr: _qr(at, 71950), text: letters);
    await take(t, controller);

    expect(find.text('Гипермаркет Фрунзе'), findsOneWidget);
    expect(find.text('Сахар песок 1кг\u00A0×\u00A01,5'), findsOneWidget);
    expect(find.text('Продукты'), findsOneWidget);
    // The purchases add up, so there is nothing to ask the tax service for.
    expect(find.text('Взять точный список покупок'), findsNothing);

    await t.tap(find.text('Записать расход'));
    await t.pumpAndSettle();
    final saved = controller.transactions.single;
    expect((saved.title, saved.amount, saved.categoryId), ('Гипермаркет Фрунзе', 719.5, 'cat_groceries'));
    expect(saved.date.difference(at).inMinutes.abs(), lessThan(2));
    expect(saved.note, contains('Молоко Белая река'));
  });

  testWidgets('a payment the bank has told about is not recorded twice', (t) async {
    final controller = await open(t, qr: _qr(DateTime.now(), 71950), text: letters);
    controller.addTransaction(
      id: 'bank', title: 'Globus', amount: 719.5, date: DateTime.now(), type: TransactionType.expense,
      categoryId: 'cat_groceries', accountId: controller.accounts.first.id,
    );
    await take(t, controller);
    await t.tap(find.text('Приложить чек'));
    await t.pumpAndSettle();
    expect(controller.transactions, hasLength(1));
    expect(controller.transactions.single.comment, contains('Хлеб'));
  });

  testWidgets('with unreadable letters the QR code is enough, the list can be asked for', (t) async {
    final controller = await open(t, qr: _qr(DateTime.now(), 50000));
    await take(t, controller);
    expect(find.text('Взять точный список покупок'), findsOneWidget);
    await t.tap(find.text('Записать расход'));
    await t.pumpAndSettle();
    expect((controller.transactions.single.title, controller.transactions.single.amount), ('Покупка', 500));
  });

  testWidgets('the sum can be put right', (t) async {
    final controller = await open(t, text: 'Магазин Айпери\nХлеб   35,00\nМолоко   90,00');
    await take(t, controller);
    expect(find.textContaining('Итога на снимке не видно'), findsOneWidget);
    await t.tap(find.text('Итого'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '130,50');
    await t.tap(find.text('Готово'));
    await t.pumpAndSettle();
    expect(find.textContaining('Итога на снимке не видно'), findsNothing);
    await t.tap(find.text('Записать расход'));
    await t.pumpAndSettle();
    expect(controller.transactions.single.amount, 130.5);
  });
}
