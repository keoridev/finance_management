import 'package:finance_management/models/bank_statement.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

StatementRow row(int day, double amount, {bool isIncome = false, String title = 'Глобус'}) => StatementRow(
  date: DateTime(2026, 12, day, 12),
  amount: amount,
  isIncome: isIncome,
  isSignKnown: true,
  title: title,
  categoryId: isIncome ? 'cat_salary' : 'cat_groceries',
  text: title,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FinanceController c;
  setUp(() {
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    c = FinanceController();
    c.updateAccountBalance('acc_mbank', 1000);
  });

  double balance() => c.getAccountById('acc_mbank')!.balance;
  void spend(double amount, int day, {String account = 'acc_mbank'}) => c.addTransaction(
    title: 'Магазин',
    amount: amount,
    date: DateTime(2026, 12, day, 18),
    type: TransactionType.expense,
    categoryId: 'cat_groceries',
    accountId: account,
  );

  test('операции из выписки не меняют баланс ни при записи, ни потом', () {
    final ids = c.importStatement([row(5, 45000, isIncome: true), row(3, 200)], accountId: 'acc_mbank');
    expect(ids.length, 2);
    expect(c.transactions.map((t) => t.amount), [45000, 200]);
    expect(c.transactions.last.note, 'Выписка банка: Глобус');
    expect(balance(), 1000);
    c.updateTransactionAmount(ids.first, 250);
    c.deleteTransaction(ids.first);
    expect(balance(), 1000);
    c.restoreTransaction(ids.first);
    expect(balance(), 1000);
  });

  test('остаток ставится, а отмена возвращает всё как было', () {
    final ids = c.importStatement([row(3, 200)], accountId: 'acc_mbank', balance: 43352.4);
    expect(balance(), 43352.4);
    c.undoStatement(ids, accountId: 'acc_mbank', balance: 1000);
    expect(balance(), 1000);
    expect(c.transactions, isEmpty);
  });

  test('уже записанное находится, каждая запись считается один раз', () {
    spend(200, 3);
    final rows = [row(4, 200), row(3, 200), row(3, 350), row(3, 200, isIncome: true)];
    expect(c.recordedRows(rows, 'acc_mbank'), {1});
    // Банк провёл покупку через два дня.
    expect(c.recordedRows([row(5, 200)], 'acc_mbank'), {0});
    expect(c.recordedRows([row(8, 200)], 'acc_mbank'), isEmpty);
    // Удалённое человеком само не возвращается.
    c.deleteTransaction(c.transactions.first.id);
    expect(c.recordedRows([row(3, 200)], 'acc_mbank'), {0});
  });

  test('ту же выписку можно прислать дважды', () {
    final rows = [row(5, 45000, isIncome: true), row(3, 200), row(3, 200)];
    c.importStatement(rows, accountId: 'acc_mbank');
    expect(c.recordedRows(rows, 'acc_mbank'), {0, 1, 2});
  });

  test('без курса валютная выписка не записывается', () {
    expect(c.rateOf('USD'), isNull);
    expect(c.importStatement([row(3, 200)], accountId: 'acc_mbank', currency: 'USD'), isEmpty);
  });
}
