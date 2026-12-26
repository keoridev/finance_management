import 'package:finance_management/models/account.dart';
import 'package:finance_management/services/phrase_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 26, 14, 30);
  Account account(String id, String name, String bank, AccountType type) => Account(
    id: id, name: name, bankName: bank, balance: 0, currency: 'сом', type: type, color: Colors.black,
  );
  final accounts = [
    account('m', 'MBank', 'MBank', AccountType.card),
    account('o', 'Зарплатная', 'Optima Bank', AccountType.card),
    account('c', 'Кошелёк', 'Наличные', AccountType.cash),
  ];
  String read(String text) => PhraseParser.parse(text, accounts: accounts, now: now)
      .map((e) => [
            e.title,
            '${e.isIncome ? '+' : ''}${e.amount == e.amount.roundToDouble() ? e.amount.toInt() : e.amount}',
            e.categoryId.replaceFirst('cat_', ''),
            if (e.accountId != null) e.accountId!,
            if (e.date.day != 26) '${e.date.day}',
          ].join('|'))
      .join(' / ');

  const phrases = {
    'такси 200': 'Такси|200|transport',
    '200 такси': 'Такси|200|transport',
    'кофе 150 сом': 'Кофе|150|restaurants',
    'потратил 1 250,50 сом на продукты': 'Продукты|1250.5|groceries',
    'вчера обед 350 с оптимы': 'Обед|350|restaurants|o|25',
    'бензин 1500 с зарплатной карты': 'Бензин|1500|transport|o',
    'купила хлеб за 35 наличными': 'Хлеб|35|groceries|c',
    'аренда 25к': 'Аренда|25000|housing',
    'аренда 2 тысячи 300': 'Аренда|2300|housing',
    'аренда 25 тыс.': 'Аренда|25000|housing',
    'зарплата 45 000': 'Зарплата|+45000|salary',
    '+5000 от мамы': 'От мамы|+5000|other_income',
    'получил 500 от Айбека': 'От Айбека|+500|other_income',
    'такси 200, хлеб 35': 'Такси|200|transport / Хлеб|35|groceries',
    'такси 200 обед 350': 'Такси|200|transport / Обед|350|restaurants',
    'обед, кофе 350': 'Обед, кофе|350|restaurants',
    'кофе 2 шт 300': 'Кофе 2 шт|300|restaurants',
    '3 кофе 450': '3 кофе|450|restaurants',
    'такси двести пятьдесят': 'Такси|250|transport',
    'продукты полторы тысячи': 'Продукты|1500|groceries',
    'продукты тысяча двести': 'Продукты|1200|groceries',
    'что-то непонятное 70': 'Что-то непонятное|70|other_expense',
    '200': 'Расход|200|other_expense',
    'mbank 200': 'Расход|200|other_expense|m',
    'такси в 15:30 180': 'Такси в 15:30|180|transport',
    'такси': '',
    '': '',
    // По-кыргызски.
    'кечээ нан 40 сом': 'Нан|40|groceries|25',
    'айлык 45 миң': 'Айлык|+45000|salary',
    'такси эки жүз элүү сом': 'Такси|250|transport',
  };
  for (final MapEntry(key: phrase, value: expected) in phrases.entries) {
    test('«$phrase»', () => expect(read(phrase), expected));
  }
}
