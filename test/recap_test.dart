import 'package:finance_management/models/period_report.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/screens/analytics_screen.dart';
import 'package:finance_management/screens/profile_screen.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/theme/app_colors.dart';
import 'package:finance_management/theme/app_theme.dart';
import 'package:finance_management/utils/formatters.dart';
import 'package:finance_management/widgets/capybara.dart';
import 'package:finance_management/widgets/export_sheet.dart';
import 'package:finance_management/widgets/profile_scene.dart';
import 'package:finance_management/widgets/recap_sheet.dart';
import 'package:finance_management/widgets/tunduk_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  sqfliteFfiInit();
  DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
  const channel = MethodChannel('com.example.finance_management/widget');
  late FinanceController c;
  final sent = <MethodCall>[];

  setUp(() async {
    await initializeDateFormatting('ru_RU');
    SharedPreferences.setMockInitialValues({});
    sent.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'shareFile' || call.method == 'saveFile') sent.add(call);
      return true;
    });
    c = FinanceController();
    final now = DateTime.now();
    for (var i = 0; i < 40; i++) {
      c.addTransaction(
        title: 'Кофе $i',
        amount: 1234,
        date: now.subtract(Duration(days: i, minutes: 1)),
        type: TransactionType.expense,
        categoryId: i.isEven ? 'cat_restaurants' : 'cat_transport',
        accountId: 'acc_mbank',
      );
    }
    c.updateAccountBalance('acc_mbank', 987654);
  });
  tearDown(() => CurrencyFormatter.isHidden = false);

  Future<void> open(WidgetTester t, Widget screen, {double width = 390, double scale = 1}) async {
    t.view.physicalSize = Size(width, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.current,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: scale,
          maxScaleFactor: scale,
          child: Scaffold(body: SingleChildScrollView(child: SizedBox(height: 3000, child: screen))),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 2));
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    c.dispose();
    await t.pump(const Duration(seconds: 5));
  }

  String texts(WidgetTester t, Finder of) => t
      .widgetList<Text>(find.descendant(of: of, matching: find.byType(Text)))
      .map((x) => x.data ?? '')
      .join('\n');

  testWidgets('аналитика и профиль помещаются на узкий экран с крупным текстом', (t) async {
    await open(t, AnalyticsScreen(controller: c), width: 320, scale: 1.4);
    expect(t.takeException(), isNull);
    await open(t, ProfileScreen(controller: c), width: 320, scale: 1.4);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('луч показывает свой день, центр снимает выбор', (t) async {
    await open(t, AnalyticsScreen(controller: c));
    expect(find.text('Потрачено'), findsOneWidget);
    final chart = t.getRect(
      find.descendant(of: find.byType(TundukChart), matching: find.byType(GestureDetector)),
    );
    // The first of the month looks straight up.
    await t.tapAt(chart.topCenter + const Offset(0, 40));
    await t.pump();
    expect(find.text('Операции этого дня'), findsOneWidget);
    expect(find.text(AppDateFormatter.formatDayMonth(DateTime(DateTime.now().year, DateTime.now().month))), findsOneWidget);
    await t.tapAt(chart.center);
    await t.pump();
    expect(find.text('Операции этого дня'), findsNothing);

    await t.tap(find.text('Год'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('${DateTime.now().year}'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('на картинке нет сумм, пока их не попросят', (t) async {
    final now = DateTime.now();
    final report = PeriodReport.of(c.transactions, month: now, isYear: false, now: now);
    await open(t, RecapSheet(controller: c, report: report));
    final poster = find.byType(RecapPoster);
    expect(texts(t, poster), isNot(contains('сом')));
    expect(texts(t, poster), contains('${report.count}'));
    await t.tap(find.byType(Switch));
    await t.pump();
    expect(texts(t, poster), contains(CurrencyFormatter.format(report.spent, withDecimals: false)));

    await t.runAsync(() async {
      await t.tap(find.text('Поделиться'));
      await Future<void>.delayed(const Duration(milliseconds: 900));
    });
    await t.pump();
    final bytes = sent.single.arguments['bytes'] as Uint8List;
    expect((sent.single.method, sent.single.arguments['type']), ('shareFile', 'image/png'));
    expect(bytes.sublist(1, 4), 'PNG'.codeUnits);
    final size = ByteData.sublistView(bytes);
    expect((size.getUint32(16), size.getUint32(20)), (1080, 1920));
    await close(t);
  });

  testWidgets('таблица уходит файлом .xlsx', (t) async {
    await open(t, ExportSheet(controller: c, month: DateTime.now()));
    await t.tap(find.text('За всё время'));
    await t.pump();
    expect(find.text('Операций: 40'), findsOneWidget);
    await t.tap(find.text('Сохранить на телефон'));
    await t.pump();
    expect(sent.single.method, 'saveFile');
    expect(sent.single.arguments['name'], 'arc-finance.xlsx');
    expect((sent.single.arguments['bytes'] as Uint8List).sublist(0, 2), 'PK'.codeUnits);
    expect(find.text('Сохранено: arc-finance.xlsx'), findsOneWidget);
    await close(t);
  });

  test('наряд и вид запоминаются, на голове одна вещь', () async {
    final a = AppearanceSettings.instance;
    await a.load();
    expect(a.clothes, {CapybaraItem.mandarin});
    a
      ..toggleItem(CapybaraItem.scarf)
      ..toggleItem(CapybaraItem.kalpak)
      ..setScene(Scenery.night)
      ..setName('  Айбек ');
    expect(a.clothes, {CapybaraItem.scarf, CapybaraItem.kalpak});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await a.load();
    expect((a.clothes.length, a.scene, a.name), (2, Scenery.night, 'Айбек'));
    a
      ..toggleItem(CapybaraItem.scarf)
      ..toggleItem(CapybaraItem.kalpak);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await a.load();
    expect(a.clothes, isEmpty);
    expect({for (final x in AppAccent.values) x.pair}.contains(null), isFalse);
    c.dispose();
  });
}
