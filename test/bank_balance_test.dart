import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The bank knows its balance better than the sum of what the app has recorded.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FinanceController controller;
  var number = 0;

  setUp(() async {
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    await StorageService.clearAll();
    controller = FinanceController();
    await controller.loadFromStorage();
  });
  tearDown(() => controller.dispose());

  double mbank() => controller.accounts.firstWhere((a) => a.bankName == 'MBank').balance;

  Map<String, dynamic> payment(double amount, {DateTime? at, bool isIncome = false, String source = 'notification'}) => {
    'eventId': '1700000000000_${number++}',
    'status': 'CONFIRMED_PUSH',
    'bank': 'MBank',
    'amount': amount,
    'currency': 'KGS',
    'isIncome': isIncome,
    'title': 'MBank',
    'merchant': 'Globus',
    'body': isIncome ? 'Поступление $amount сом' : 'Оплата $amount сом',
    'timestamp': (at ?? DateTime.now()).millisecondsSinceEpoch,
    'source': source,
  };

  test('payments never take a card below zero while its balance is unknown', () {
    for (final sum in [300.0, 250.0, 90.0]) {
      controller.importBankEvent(payment(sum));
    }
    expect(mbank(), 0);
    expect(controller.transactions.length, 3);
  });

  test('a push that comes after the balance is not taken away twice', () {
    controller.updateScrapedBankBalance('MBank', 1000);
    controller.updateScrapedBankBalance('MBank', 400);
    controller.importBankEvent(payment(600));
    expect(mbank(), 400);
    // The next one is new.
    controller.importBankEvent(payment(100));
    expect(mbank(), 300);
  });

  test('a payment made before the balance was read is in it already', () {
    controller.updateScrapedBankBalance('MBank', 400);
    controller.importBankEvent(payment(600, at: DateTime.now().subtract(const Duration(hours: 1))));
    expect(mbank(), 400);
  });

  test('deleting an old record does not change what the bank has said', () {
    controller.importBankEvent(payment(5000, isIncome: true, at: DateTime.now().subtract(const Duration(hours: 1))));
    controller.updateScrapedBankBalance('MBank', 700);
    controller.deleteTransaction(controller.transactions.single.id);
    expect(mbank(), 700);
  });

  test('undoing a payment brings back exactly what was there', () {
    controller.updateScrapedBankBalance('MBank', 100, at: DateTime.now().subtract(const Duration(minutes: 1)));
    controller.importBankEvent(payment(250));
    expect((mbank(), controller.isBalanceUnsure('acc_mbank')), (0, true));
    controller.deleteTransaction(controller.transactions.single.id);
    expect((mbank(), controller.isBalanceUnsure('acc_mbank')), (100, false));
  });

  test('a balance read before a payment does not lose the payment', () {
    final now = DateTime.now();
    controller.importBankEvent(payment(200, at: now));
    controller.updateScrapedBankBalance('MBank', 1000, at: now.subtract(const Duration(minutes: 5)));
    expect(mbank(), 800);
    controller.updateScrapedBankBalance('MBank', 5000, at: now.subtract(const Duration(hours: 1)));
    expect(mbank(), 800, reason: 'older than what is known');
  });

  test('a card that is below zero from before is put right at the start', () async {
    controller.importBankEvent(payment(300));
    controller.accounts.first.balance = -300;
    await controller.saveToStorage();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('arc_overspent');
    await prefs.remove('arc_bank_balance_at');
    final next = FinanceController();
    addTearDown(next.dispose);
    await next.loadFromStorage();
    expect((next.accounts.first.balance, next.isBalanceUnsure('acc_mbank')), (0, true));
    next.updateScrapedBankBalance('MBank', 1200);
    expect((next.accounts.first.balance, next.isBalanceUnsure('acc_mbank')), (1200, false));
  });

  test('what the person writes by hand may still go below zero', () {
    controller.addTransaction(
      title: 'Обед', amount: 90, date: DateTime.now(), type: controller.categories.first.type,
      categoryId: controller.categories.first.id, accountId: 'acc_mbank',
    );
    expect(mbank(), -90);
  });
}
