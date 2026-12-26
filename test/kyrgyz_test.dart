import 'dart:io';

import 'package:finance_management/l10n/ky.dart';
import 'package:finance_management/l10n/tr.dart';
import 'package:finance_management/models/capybara_tips.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every phrase written straight inside tr().
Set<String> phrases() {
  final call = RegExp(r"""\btr\(\s*((?:(?:'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")\s*)+)""");
  final part = RegExp(r'''"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)' ?''');
  return {
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart') && !file.path.contains('l10n'))
        for (final m in call.allMatches(file.readAsStringSync()))
          part.allMatches(m[1]!).map((p) => p[1] ?? p[2]!).join().replaceAll(r'\n', '\n'),
  };
}

List<String> slots(String text) => [for (final m in RegExp(r'\{\d\}').allMatches(text)) m[0]!]..sort();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppLanguage.current = AppLanguage.ru);

  test('у каждой фразы экрана есть перевод', () {
    final all = phrases();
    expect(all.length, greaterThan(700));
    expect([for (final p in all) if (!kyrgyz.containsKey(p)) p], isEmpty);
  });

  test('перевод сохраняет все подстановки', () {
    expect([
      for (final MapEntry(:key, :value) in kyrgyz.entries)
        if ('${slots(key)}' != '${slots(value)}') key,
    ], isEmpty);
  });

  test('переведены названия, которые хранятся в данных', () {
    final c = FinanceController();
    expect([
      for (final name in [for (final x in c.categories) x.storedName, ...capybaraTips])
        if (!kyrgyz.containsKey(name)) name,
    ], isEmpty);
  });

  test('подстановки могут стоять в другом порядке', () {
    AppLanguage.current = AppLanguage.ky;
    expect(tr('{0} из {1}', ['100', '500']), '500 ичинен 100');
    expect(tr('Neman'), 'Neman');
  });

  test('категория хранится по-русски, а показывается на выбранном языке', () {
    final groceries = FinanceController().categories.firstWhere((c) => c.id == 'cat_groceries');
    AppLanguage.current = AppLanguage.ky;
    expect(groceries.name, 'Азык-түлүк');
    expect(groceries.storedName, 'Продукты');
  });

  test('даты на кыргызском', () async {
    await initializeDateFormatting('ky');
    await initializeDateFormatting('ru_RU');
    AppLanguage.current = AppLanguage.ky;
    expect(AppDateFormatter.formatDayMonth(DateTime(2020, 12, 5)), '5-декабрь');
  });

  test('язык запоминается', () async {
    await AppearanceSettings.instance.setLanguage(AppLanguage.ky);
    await AppearanceSettings.instance.load();
    expect(AppLanguage.current, AppLanguage.ky);
    expect((await SharedPreferences.getInstance()).getString('arc_language'), 'ky');
    await AppearanceSettings.instance.setLanguage(AppLanguage.ru);
  });

  testWidgets('смена языка меняет открытый экран', (tester) async {
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: AppearanceSettings.instance,
        builder: (_, _) => MaterialApp(home: Text(tr('Настройки'))),
      ),
    );
    expect(find.text('Настройки'), findsOneWidget);
    await AppearanceSettings.instance.setLanguage(AppLanguage.ky);
    await tester.pump();
    expect(find.text('Жөндөөлөр'), findsOneWidget);
    await AppearanceSettings.instance.setLanguage(AppLanguage.ru);
  });
}
