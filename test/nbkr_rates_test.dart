import 'package:finance_management/services/nbkr_rates_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/currency_rates_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The shape of https://www.nbkr.kg/XML/daily.xml
const daily = '''
<?xml version="1.0" encoding="windows-1251" ?>
<CurrencyRates Name="Daily Exchange Rates" Date="25.12.2026">
<Currency ISOCode="USD">
<Nominal>1</Nominal>
<Value>87,4500</Value>
</Currency>
<Currency ISOCode="CNY">
<Nominal>10</Nominal>
<Value>130,9280</Value>
</Currency>
<Currency ISOCode="RUB">
<Nominal>1</Nominal>
<Value>1,0594</Value>
</Currency>
</CurrencyRates>
''';

void main() {
  setUp(() async {
    await initializeDateFormatting('ru_RU');
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => NbkrRatesService.fetchOverride = null);

  Future<String> online(Uri url) async => daily;
  Future<String> offline(Uri url) async => throw Exception('no network');

  test('Rates are read with the decimal comma, the nominal and the date', () {
    final rates = NbkrRatesService.parse(daily);
    expect(rates.map((r) => r.label), ['87,45 сом', '13,09 сом', '1,0594 сом']);
    expect(rates.first.date, DateTime(2026, 12, 25));
    expect(NbkrRatesService.parse('<html>Service unavailable</html>'), isEmpty);
  });

  test('Loaded rates survive a restart without network', () async {
    NbkrRatesService.fetchOverride = online;
    final first = FinanceController();
    await first.refreshCurrencyRates();
    expect(first.currencyRates.map((r) => r.code), ['USD', 'RUB', 'CNY']);

    NbkrRatesService.fetchOverride = offline;
    final second = FinanceController();
    await second.refreshCurrencyRates();
    expect(second.currencyRates.map((r) => r.officialRate).first, 87.45);
    expect(second.isLoadingRates, isFalse);
  });

  testWidgets('The card never shows made-up rates and can retry', (
    tester,
  ) async {
    NbkrRatesService.fetchOverride = offline;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CurrencyRatesCard(controller: FinanceController())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Не удалось загрузить'), findsOneWidget);
    expect(find.textContaining(' сом'), findsNothing);

    NbkrRatesService.fetchOverride = online;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(find.text('87,45 сом'), findsOneWidget);
    expect(find.text('На 25 декабря 2026'), findsOneWidget);

    await tester.tap(find.text('Конвертер'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'8\s745,00')), findsOneWidget);
  });
}
