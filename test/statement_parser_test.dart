import 'dart:convert';
import 'dart:io';
import 'package:finance_management/models/bank_statement.dart';
import 'package:finance_management/services/statement_parser.dart';
import 'package:flutter_test/flutter_test.dart';

/// Made-up statements in the layouts banks use. The words were taken out of
/// real PDF files by the same code that runs on the phone.
List<StatementWord> wordsOf(String name) => StatementWord.fromNative(
  jsonDecode(File('test/statements/$name.json').readAsStringSync()) as Map<String, dynamic>,
);

/// Day, sum and title of the twelve operations, oldest first.
const _expected = [
  (1, 45000.0, 'Зарплата'),
  (1, -2340.5, 'GLOBUS HYPERMARKET'),
  (2, -187.0, 'YANDEX.GO'),
  (2, -1500.0, 'Айбек Б.'),
  (3, -200.0, 'Пополнение баланса MegaCom'),
  (5, -650.0, 'KAFE FAIZA'),
  (5, 325.0, 'Перевод: Гульнара К.'),
  (9, -1284.35, 'NARODNYI 24'),
  (12, -5000.0, 'Снятие наличных'),
  (15, -890.0, 'NETFLIX.COM'),
  (20, 1200.0, 'WILDBERRIES'),
  (28, -1120.75, 'Северэлектро'),
];

void main() {
  final now = DateTime(2026, 12, 28, 20);

  void check(String name, {bool withTime = true, bool isFirstKnown = true}) {
    final statement = StatementParser.parse(wordsOf(name), now: now)!;
    final rows = statement.rows.reversed.toList();
    expect(rows.length, _expected.length, reason: rows.map((r) => '${r.date} ${r.amount} ${r.title}').join('\n'));
    for (final (i, (day, amount, title)) in _expected.indexed) {
      final row = rows[i];
      expect((row.date.day, row.isIncome ? row.amount : -row.amount), (day, amount), reason: row.text);
      expect(row.date.month, 12);
      expect(row.isSignKnown, i > 0 || isFirstKnown);
      expect(row.title, contains(title), reason: row.text);
    }
    if (withTime) expect((rows.first.date.hour, rows.first.date.minute), (9, 12));
    expect(statement.income, closeTo(46525, 0.001));
    expect(statement.expense, closeTo(13172.6, 0.001));
  }

  test('расход, приход и остаток в своих столбцах', () {
    check('columns');
    final statement = StatementParser.parse(wordsOf('columns'), now: now)!;
    expect(statement.bank?.name, 'MBank');
    expect(statement.cardDigits, '3456');
    expect((statement.opening, statement.closing), (10000.0, 43352.4));
    expect(statement.addsUp, isTrue);
    expect(statement.until, DateTime(2026, 12, 28));
  });

  test('одна сумма со знаком, новые сверху, дата по середине строки', () {
    check('signed', withTime: false);
    final statement = StatementParser.parse(wordsOf('signed'), now: now)!;
    expect(statement.bank?.name, 'Bakai');
    expect(statement.cardDigits, '4821');
    expect(statement.addsUp, isNull);
  });

  test('история: день в заголовке, под ним операции', () => check('history'));

  test('без заголовков и знаков: знак виден по остатку', () {
    // Nothing to compare the first balance with, so the words decide.
    check('bare', isFirstKnown: false);
  });

  test('дебет и кредит на двух страницах, числа через запятую', () {
    final statement = StatementParser.parse(wordsOf('debit'), now: now)!;
    expect(statement.rows.length, 48);
    expect(statement.bank?.name, 'Optima');
    expect(statement.rows.where((r) => r.isIncome).length, 12);
    expect(statement.income, closeTo(46525 * 4 + 6 * 3, 0.001));
    expect(statement.expense, closeTo(13172.6 * 4 - 6 * 9, 0.001));
    expect(statement.rows.every((r) => !r.text.contains('7001')), isTrue);
  });

  test('категории по описанию', () {
    final rows = StatementParser.parse(wordsOf('columns'), now: now)!.rows.reversed.toList();
    expect(rows[0].categoryId, 'cat_salary');
    expect(rows[1].categoryId, 'cat_groceries');
    expect(rows[2].categoryId, 'cat_transport');
    expect(rows[5].categoryId, 'cat_restaurants');
  });

  test('чек это не выписка', () {
    expect(StatementParser.parse(wordsOf('receipt'), now: now)?.rows.length ?? 0, lessThan(2));
    expect(StatementParser.parse(const []), isNull);
  });
}
