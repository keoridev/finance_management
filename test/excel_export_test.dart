import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/excel_export.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// The files of a zip by the list at its end.
Map<String, String> unzip(Uint8List zip) {
  final data = ByteData.sublistView(zip);
  final end = zip.length - 22;
  expect(data.getUint32(end, Endian.little), 0x06054B50);
  var at = data.getUint32(end + 16, Endian.little);
  final files = <String, String>{};
  for (var i = 0; i < data.getUint16(end + 10, Endian.little); i++) {
    expect(data.getUint32(at, Endian.little), 0x02014B50);
    final size = data.getUint32(at + 20, Endian.little);
    final length = data.getUint16(at + 28, Endian.little);
    final start = data.getUint32(at + 42, Endian.little) + 30 + length;
    files[utf8.decode(zip.sublist(at + 46, at + 46 + length))] = utf8.decode(
      ZLibCodec(raw: true).decode(zip.sublist(start, start + size)),
    );
    at += 46 + length;
  }
  return files;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  DatabaseService.mockDatabaseFactory = databaseFactoryFfi;

  test('a workbook with operations, months, categories and accounts', () {
    SharedPreferences.setMockInitialValues({});
    final c = FinanceController();
    addTearDown(c.dispose);
    void add(String title, double amount, DateTime date, TransactionType type, String category) => c.addTransaction(
      title: title,
      amount: amount,
      date: date,
      type: type,
      categoryId: category,
      accountId: 'acc_mbank',
    );
    add('Кафе «Фаиза» & <друзья>\u0001', 650.5, DateTime(2026, 5, 10, 13, 30), TransactionType.expense, 'cat_restaurants');
    add('Зарплата', 45000, DateTime(2026, 5, 1), TransactionType.income, 'cat_salary');
    add('Старое', 77, DateTime(2026, 4, 30), TransactionType.expense, 'cat_restaurants');
    c.withdrawCash(amount: 3000, date: DateTime(2026, 5, 12), accountId: 'acc_mbank');

    final bytes = ExcelExport.build(c, from: DateTime(2026, 5), end: DateTime(2026, 6));
    if (Platform.environment['XLSX_OUT'] case final path?) File(path).writeAsBytesSync(bytes);
    final files = unzip(bytes);
    final operations = files['xl/worksheets/sheet1.xml']!;
    expect(operations, contains('Кафе «Фаиза» &amp; &lt;друзья&gt;</t>'));
    expect(operations, contains('<v>-650.5</v>'));
    expect(operations, contains('<v>46152.5625</v>'));
    expect(operations, isNot(contains('Старое')));
    // A transfer is neither an income nor an expense.
    expect(files['xl/worksheets/sheet2.xml'], contains('<v>44349.5</v>'));
    expect(files['xl/worksheets/sheet3.xml'], isNot(contains('3000')));
    expect(files['xl/worksheets/sheet4.xml'], contains('Наличные'));
    expect(unzip(ExcelExport.build(c))['xl/worksheets/sheet1.xml'], contains('Старое'));
    expect(ExcelExport.nameFor(DateTime(2026, 5), DateTime(2026, 6)), 'arc-finance-2026-05.xlsx');
    expect(ExcelExport.nameFor(DateTime(2026), DateTime(2027)), 'arc-finance-2026-01_2026-12.xlsx');
  });
}
