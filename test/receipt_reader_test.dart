import 'dart:convert';
import 'dart:io';
import 'package:finance_management/services/merchant_memory_service.dart';
import 'package:finance_management/services/receipt_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    MerchantMemoryService.reset();
    await MerchantMemoryService.init();
  });

  String saved(String name) => File('test/fixtures/receipts/$name.txt').readAsStringSync();

  group('the QR code', () {
    const link =
        'https://tax.salyk.kg/tax-web-control/client/api/v1/ticket?date=20260917T175623&sum=91950'
        '&fn_number=000000000000002&regNumber=000000000000003&tin=00000000000001&type=3&operation_type=1&fd_number=172045&fm=4';

    test('gives the exact sum and time', () {
      final receipt = ReceiptReader.parseQr(link)!;
      expect(receipt.total, 919.5);
      expect(receipt.isTotalSure, isTrue);
      expect(receipt.date, DateTime(2026, 9, 17, 17, 56, 23));
      expect(receipt.link!.queryParameters['fd_number'], '172045');
    });

    test('of something else is not a receipt', () {
      expect(ReceiptReader.parseQr('https://example.com/ticket?sum=100'), isNull);
      expect(ReceiptReader.parseQr('https://tax.salyk.kg.example.com/ticket?sum=100'), isNull);
      expect(ReceiptReader.parseQr('WIFI:S:cafe;;'), isNull);
      expect(ReceiptReader.parseQr(''), isNull);
    });

    test('without a sum still leads to the receipt', () {
      final receipt = ReceiptReader.parseQr('https://tax.salyk.kg/tax-web-control/client/api/v1/ticket?type=3&fd_number=2')!;
      expect(receipt.total, 0);
      expect(receipt.link, isNotNull);
    });
  });

  test('the answer of the tax service', () {
    final receipt = ReceiptReader.parseTax(jsonDecode('''
      {"dateTime":"2023-04-09T10:59:42Z","crData":{"locationName":"Кондитерский дом Куликовский"},
       "ticketTotalSum":120000,"items":[
         {"goodPrice":85000,"goodQuantity":1,"goodCost":85000,"goodName":"Торт-сет \\"Ассорти\\" (0,750 кг)"},
         {"goodPrice":17500,"goodQuantity":2,"goodCost":35000,"goodName":"Эклер"}]}'''))!;
    expect(receipt.shop, 'Кондитерский дом Куликовский');
    expect(receipt.total, 1200);
    expect(receipt.lines.map((l) => (l.name, l.sum, l.quantity)), [('Торт-сет "Ассорти" (0,750 кг)', 850, 1), ('Эклер', 350, 2)]);
    expect(receipt.addsUp, isTrue);
    expect(ReceiptReader.categoryOf(receipt), 'cat_restaurants');
    expect(ReceiptReader.parseTax({'message': 'not found'}), isNull);
    expect(ReceiptReader.parseTax('oops'), isNull);
  });

  group('the letters of a photo', () {
    for (final name in ['supermarket', 'supermarket_shadow']) {
      test(name, () {
        final receipt = ReceiptReader.parseText(saved(name));
        expect(receipt.shop, 'Гипермаркет Фрунзе');
        expect(receipt.total, 719.5);
        expect(receipt.isTotalSure, isTrue);
        expect(receipt.date, DateTime(2026, 9, 17, 17, 56));
        expect(receipt.lines.map((l) => l.sum), [35, 179, 142.5, 351, 12]);
        expect(receipt.lines[1].name, 'Молоко Белая река 2.5% 1л');
        expect(receipt.lines[3].quantity, 0.45);
        expect(receipt.addsUp, isTrue);
        expect(ReceiptReader.categoryOf(receipt), 'cat_groceries');
      });
    }
    for (final name in ['cafe', 'cafe_shadow']) {
      test(name, () {
        final receipt = ReceiptReader.parseText(saved(name));
        expect(receipt.shop, 'Кафе Фаиза');
        expect(receipt.lines.take(4).map((l) => (l.name, l.sum, l.quantity)), [
          ('Лагман жареный', 640, 2), ('Лепешка', 35, 1), ('Чай зеленый', 70, 1), ('Манты с тыквой', 260, 1),
        ]);
        expect(receipt.total, name == 'cafe' ? 1195 : 1105);
        expect(ReceiptReader.categoryOf(receipt), 'cat_restaurants');
      });
    }
    test('pharmacy_shadow', () {
      final receipt = ReceiptReader.parseText(saved('pharmacy_shadow'));
      expect(receipt.shop, contains('НЕМАН'));
      expect(receipt.total, 135.5);
      expect(receipt.lines.map((l) => l.sum), [48, 25, 62.5]);
      expect(receipt.date, DateTime(2026, 11, 5, 19, 4));
      expect(ReceiptReader.categoryOf(receipt), 'cat_health');
    });
  });

  test('without «Итого» the sum comes from the money given and the change', () {
    final receipt = ReceiptReader.parseText('Магазин Айпери\nХлеб   35,00\nМолоко   90,00\nНаличные   200,00\nСдача   75,00');
    expect(receipt.total, 125);
    expect(receipt.isTotalSure, isTrue);
  });

  test('without any sum at the end the purchases are added up, and it is said', () {
    final receipt = ReceiptReader.parseText('Магазин Айпери\nХлеб   35,00\nМолоко   90,00');
    expect(receipt.total, 125);
    expect(receipt.isTotalSure, isFalse);
  });

  test('a picture of something else is empty', () {
    expect(ReceiptReader.parseText('').isEmpty, isTrue);
    expect(ReceiptReader.parseText('Привет\nкак дела').isEmpty, isTrue);
  });

  test('the QR code wins over misread letters', () {
    final qr = ReceiptReader.parseQr('https://tax.salyk.kg/x/ticket?date=20260917T175623&sum=71950')!;
    final both = qr.withMore(ReceiptReader.parseText(saved('supermarket').replaceAll('719.50', '119.50')));
    expect(both.total, 719.5);
    expect(both.shop, 'Гипермаркет Фрунзе');
    expect(both.lines, hasLength(5));
  });
}
