import 'dart:convert';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/backup_service.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final service = BackupService.instance;
  late FinanceController c;
  final written = <Map>[];
  Object? answer = true;

  setUp(() async {
    sqfliteFfiInit();
    await initializeDateFormatting('ru_RU');
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({'arc_gemini_api_key': 'secret'});
    written.clear();
    answer = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.finance_management/widget'),
      (call) async {
        if (call.method == 'pickBackupFolder') return 'Диск';
        if (call.method == 'writeBackup') {
          written.add(call.arguments as Map);
          return answer;
        }
        return null;
      },
    );
    await service.load();
    c = FinanceController();
    await c.loadFromStorage();
    await c.resetAllData();
  });

  test('копия возвращает операции, долги и настройки, но не ключи', () async {
    c.addTransaction(
      title: 'Обед',
      amount: 350,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: 'cat_food',
      accountId: 'acc_mbank',
    );
    c.addDebt(person: 'Айбек', amount: 780, isMine: false);
    c.setPayDays({5, 20});
    final text = await service.export(c);
    expect(text, isNot(contains('secret')));

    await c.resetAllData();
    c.addDebt(person: 'Другой', amount: 1, isMine: true);
    expect((c.transactions.length, c.payDays.length), (0, 0));

    final copy = BackupSummary.of(text)!;
    expect((copy.accounts, copy.transactions), (c.accounts.length, 1));
    expect(await service.restore(copy, c), isTrue);
    expect(c.transactions.single.title, 'Обед');
    expect(c.debts.all.single.person, 'Айбек');
    expect(c.payDays, {5, 20});
  });

  test('чужой файл не принимается, повреждённый ничего не меняет', () async {
    expect(BackupSummary.of('{"a":1}'), isNull);
    expect(BackupSummary.of(''), isNull);
    c.setPayDays({5});
    final broken = jsonDecode(await service.export(c)) as Map<String, dynamic>;
    broken['transactions'] = [
      {'нет такого': 1},
    ];
    expect(await service.restore(BackupSummary.of(jsonEncode(broken))!, c), isFalse);
    expect(c.payDays, {5});
    expect(c.accounts, isNotEmpty);
  });

  test('копия по расписанию', () async {
    expect(await service.runIfDue(c), isFalse);
    expect(await service.chooseFolder(), isTrue);
    await service.setEvery(7);
    expect(await service.runIfDue(c), isTrue);
    expect(written.single['name'], matches(r'^arc-finance-\d{4}-\d\d-\d\d-\d{4}\.json$'));
    expect(written.single['keep'], 5);
    expect(BackupSummary.of(written.single['text'] as String), isNotNull);

    // Второй раз в тот же день не пишется.
    expect(await service.runIfDue(c), isFalse);
    final last = service.last!;
    expect(service.isDue(DateTime(last.year, last.month, last.day + 6, 23)), isFalse);
    expect(service.isDue(DateTime(last.year, last.month, last.day + 7, 1)), isTrue);

    // Папка пропала: дата прежняя, о неудаче известно.
    answer = false;
    expect(await service.runIfDue(c, isForced: true), isFalse);
    expect((service.hasFailed, service.last), (true, last));
  });
}
