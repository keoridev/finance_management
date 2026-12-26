import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/bank_statement.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/mbank_parser_service.dart';
import 'package:finance_management/services/phrase_parser.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a withdrawal is told from a payment', () {
    for (final text in [
      'Снятие наличных 5 000 сом. Карта *1234. Баланс 12 000 сом',
      'Банкомат Оптима 5000 KGS, карта *1234',
      'ATM 5000 KGS *1234',
      'Снято 3 000 сом в банкомате',
      'Выдача наличных: 5 000 сом. Комиссия 50 сом',
      'CASH WITHDRAWAL 5000 KGS',
      'Банкоматтан 5 000 сом алынды',
    ]) {
      final parsed = MBankParserService.parse(text);
      expect(parsed?.type, TransactionType.transfer, reason: text);
      expect(parsed!.amount, anyOf(5000, 3000), reason: text);
    }
    for (final text in [
      'Оплата в банкомате: Мегаком 200 сом',
      'Комиссия за снятие наличных 50 сом',
      'Пополнение карты через банкомат 5 000 сом',
      'Внесение наличных через банкомат. Внесено 5 000 сом',
      'Снято 500 сом за подписку',
      'Покупка ATMOSFERA 700 сом',
    ]) {
      expect(MBankParserService.parse(text)?.type, isNot(TransactionType.transfer), reason: text);
    }
  });

  test('cash from the ATM moves to cash and is not spent', () {
    final c = FinanceController();
    addTearDown(c.dispose);
    c.updateAccountBalance('acc_mbank', 20000);
    final event = {
      'eventId': 'e1',
      'source': 'push',
      'bank': 'MBank',
      'title': 'MBank',
      'body': 'Снятие наличных 5 000 сом. Баланс 15 000 сом',
      'amount': 5000.0,
      'balanceAfter': 15000.0,
      'isIncome': false,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
    expect(c.importBankEvent(event).outcome, BankEventOutcome.added);
    final cash = c.accounts.singleWhere((a) => a.type == AccountType.cash);
    expect(cash.balance, 5000);
    expect(c.getAccountById('acc_mbank')!.balance, 15000);
    expect(c.totalBalance, 20000);
    expect(c.periodExpense, 0);
    expect(c.importBankEvent(event).outcome, BankEventOutcome.duplicate);
    // The second one goes to the same cash.
    c.withdrawCash(amount: 1000, date: DateTime.now(), accountId: 'acc_mbank');
    expect(cash.balance, 6000);
    c.deleteTransaction(c.transactions.first.id);
    expect(cash.balance, 5000);
    expect(c.getAccountById('acc_mbank')!.balance, 15000);
  });

  test('an expense can be called a withdrawal, and back', () {
    final c = FinanceController();
    addTearDown(c.dispose);
    c.addTransaction(
      title: 'Платёж',
      amount: 700,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: 'cat_other_expense',
      accountId: 'acc_mbank',
    );
    final total = c.totalBalance;
    final expense = c.transactions.single;
    expect(c.turnIntoWithdrawal(expense.id), isTrue);
    expect(c.totalBalance, total + 700);
    expect(c.periodExpense, 0);
    c.undoWithdrawal(expense);
    expect(c.totalBalance, total);
    expect(c.periodExpense, 700);
  });

  test('withdrawals of a statement are transfers and move no balance', () {
    final c = FinanceController();
    addTearDown(c.dispose);
    final total = c.totalBalance;
    StatementRow row(String text) => StatementRow(
      date: DateTime.now(),
      amount: 4000,
      isIncome: false,
      isSignKnown: true,
      title: text,
      categoryId: 'cat_other_expense',
      text: text,
    );
    c.importStatement([row('Снятие наличных ATM 12'), row('Globus')], accountId: 'acc_mbank');
    expect(c.periodExpense, 4000);
    expect(c.totalBalance, total);
    expect(c.recordedRows([row('Снятие наличных ATM 12')], 'acc_mbank'), {0});
  });

  test('told in words', () {
    final accounts = [
      Account(id: 'cash', name: 'Наличные', balance: 0, type: AccountType.cash, color: Colors.green),
      Account(id: 'm', name: 'MBank', bankName: 'MBank', balance: 0, type: AccountType.card, color: Colors.green),
      Account(id: 'o', name: 'Optima', bankName: 'Optima', balance: 0, type: AccountType.card, color: Colors.green),
    ];
    PhraseEntry one(String text) => PhraseParser.parse(text, accounts: accounts, now: DateTime(2026, 5, 5)).single;
    for (final (text, account) in [
      ('снял 5000 в банкомате', 'm'),
      ('снял наличные 5000 с Оптимы', 'o'),
      ('сняла 5000', 'm'),
      ('банкоматтан 5000 алдым', 'm'),
    ]) {
      expect((one(text).isWithdrawal, one(text).accountId, one(text).amount), (true, account, 5000.0), reason: text);
    }
    for (final text in ['снял квартиру 15000', 'пополнил карту в банкомате 5000', 'кофе 150 наличными']) {
      expect(one(text).isWithdrawal, isFalse, reason: text);
    }
  });
}
