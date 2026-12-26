import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/debt_book.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/debt_sheets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FinanceController c;
  final calls = <MethodCall>[];

  setUp(() async {
    sqfliteFfiInit();
    await initializeDateFormatting('ru_RU');
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.example.finance_management/widget'),
      (call) async {
        calls.add(call);
        return null;
      },
    );
    c = FinanceController();
    c.updateAccountBalance('acc_mbank', 1000);
  });

  var event = 0;
  BankEventResult transfer(String? from, double amount, {bool isIncome = true}) => c.importBankEvent({
    'eventId': 'e${event++}',
    'source': 'push',
    'bank': 'MBank',
    'body': isIncome ? 'Перевод' : 'Перевод отправлен',
    'amount': amount,
    'isIncome': isIncome,
    'merchant': ?from,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  });

  test('перевод от должника закрывает долг', () {
    c.addDebt(person: 'Айбек', amount: 780, isMine: false);
    final result = transfer('Айбек Б.', 780);
    expect(result.debt?.person, 'Айбек');
    expect(result.debt?.isOpen, isFalse);
    expect(c.debts.total(isMine: false), 0);
    // Удалили операцию, значит долг снова не закрыт.
    c.deleteTransaction(c.transactions.first.id);
    expect(c.debts.total(isMine: false), 780);
  });

  test('часть суммы уменьшает долг, чужой и лишний перевод его не трогает', () {
    c.addDebt(person: 'Айбек', amount: 780, isMine: false);
    expect(transfer('Гульнара К.', 780).debt, isNull);
    expect(transfer('Айбек Б.', 5000).debt, isNull);
    expect(transfer('Айбек Б.', 300).debt?.left, 480);
  });

  test('перевод без имени закрывает долг только при точной и единственной сумме', () {
    c.addDebt(person: 'Айбек', amount: 780, isMine: false);
    c.addDebt(person: 'Гульнара', amount: 780, isMine: false);
    expect(transfer(null, 780).debt, isNull);
    c.debts.remove(c.debts.all.first.id);
    expect(transfer(null, 700).debt, isNull);
    expect(transfer(null, 780).debt?.person, 'Айбек');
  });

  test('свой долг закрывает исходящий перевод', () {
    c.addDebt(person: 'Гульнара', amount: 500, isMine: true);
    expect(transfer('Гульнара К.', 500).debt, isNull);
    expect(transfer('Гульнара К.', 500, isIncome: false).debt?.isOpen, isFalse);
  });

  test('имена в переводах', () {
    expect(DebtBook.isNamed('Айбек', 'Перевод Айбеку'), isTrue);
    expect(DebtBook.isNamed('Гульнара', 'Перевод: Гульнаре К.'), isTrue);
    expect(DebtBook.isNamed('Айбек Токтогулов', 'Перевод: Айбек Т.'), isTrue);
    expect(DebtBook.isNamed('Айбек Токтогулов', 'Перевод: Айбек С.'), isFalse);
    expect(DebtBook.isNamed('Айбек', 'Кафе Фаиза'), isFalse);
    expect(DebtBook.isNamed('Друг 1', 'Перевод: Айбек Б.'), isFalse);
  });

  test('деньги записываются на счёт, только если его выбрали', () {
    final debt = c.addDebt(person: 'Айбек', amount: 200, isMine: false);
    expect(c.transactions, isEmpty);
    c.payDebt(debt, 50, accountId: 'acc_mbank');
    expect(c.getAccountById('acc_mbank')!.balance, 1050);
    expect(c.transactions.single.type, TransactionType.income);
    expect(c.debts.byId(debt.id)!.left, 150);
    c.addDebt(person: 'Нурлан', amount: 300, isMine: true, accountId: 'acc_mbank');
    expect(c.getAccountById('acc_mbank')!.balance, 1350);
  });

  test('напоминание ставится на утро дня возврата и снимается с долгом', () {
    final now = DateTime.now();
    final due = DateTime(now.year, now.month, now.day + 7);
    final debt = c.addDebt(person: 'Айбек', amount: 200, isMine: false, due: due, note: 'обед');
    final set = calls.lastWhere((m) => m.method == 'scheduleAt').arguments as Map;
    expect(set['id'], debt.id);
    expect(DateTime.fromMillisecondsSinceEpoch(set['at'] as int), due.add(const Duration(hours: 10)));
    expect(DebtSheet.reminder(debt), matches(RegExp(r'200\sсом \(обед\), договаривались до \d+ [а-я]+\.$')));
    calls.clear();
    c.debts.pay(debt.id, 200);
    expect(calls.any((m) => m.method == 'cancelScheduledNotification'), isTrue);
    expect(calls.any((m) => m.method == 'scheduleAt'), isFalse);
  });

  test('долги остаются после перезапуска', () async {
    c.addDebt(person: 'Айбек', amount: 100 / 3, isMine: false, due: DateTime(2030, 1, 5));
    c.debts.pay(c.debts.all.first.id, 10);
    await Future<void>.delayed(Duration.zero);
    final next = DebtBook();
    await next.load();
    expect(next.all.single.person, 'Айбек');
    expect(next.all.single.left, 23.33);
    expect(next.all.single.due, DateTime(2030, 1, 5));
  });
}
