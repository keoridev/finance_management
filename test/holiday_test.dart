import 'package:finance_management/models/holiday.dart';
import 'package:finance_management/screens/main_navigation_screen.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/theme/app_colors.dart';
import 'package:finance_management/utils/clock.dart';
import 'package:finance_management/widgets/capybara.dart';
import 'package:finance_management/widgets/dress_sheet.dart';
import 'package:finance_management/widgets/holiday_garland.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final settings = AppearanceSettings.instance;
  late DateTime today;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ru_RU');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    today = DateTime(2026, 6, 1, 12);
    Clock.forTests = () => today;
    await settings.load();
  });
  tearDown(() => Clock.forTests = null);

  test('праздники начинаются и кончаются вовремя', () {
    Holiday? on(int month, int day) => Holiday.on(DateTime(2027, month, day, 23, 59));
    expect([on(12, 19), on(12, 20), on(12, 31), on(1, 1), on(1, 8), on(1, 9)], [
      null,
      Holiday.newYear,
      Holiday.newYear,
      Holiday.newYear,
      Holiday.newYear,
      null,
    ]);
    expect([on(3, 13), on(3, 14), on(3, 24), on(3, 25)], [null, Holiday.nooruz, Holiday.nooruz, null]);
  });

  test('цвета приходят с праздником и уходят после него', () async {
    settings.setAccent(AppAccent.rose);
    today = DateTime(2026, 12, 25, 12);
    settings.dayChanged();
    expect(AppColors.accent, Holiday.newYear.accent);
    today = DateTime(2027, 1, 9, 12);
    settings.dayChanged();
    expect(AppColors.accent, AppAccent.rose);
  });

  test('свой цвет, выбранный в праздник, важнее и помнится до его конца', () async {
    today = DateTime(2026, 12, 30, 12);
    settings
      ..dayChanged()
      ..setAccent(AppAccent.honey);
    expect(AppColors.accent, AppAccent.honey);
    expect(settings.holiday, Holiday.newYear, reason: 'украшения остаются');
    await pumpEventQueue();
    today = DateTime(2027, 1, 3, 12);
    await settings.load();
    expect(AppColors.accent, AppAccent.honey);
    today = DateTime(2027, 3, 21, 12);
    settings.dayChanged();
    expect(AppColors.accent, Holiday.nooruz.accent);
    // The main colour stays as it is seen when only the second one is chosen.
    settings.setSecond(AppAccent.rose);
    expect((AppColors.accent, AppColors.second), (Holiday.nooruz.accent, AppAccent.rose));
  });

  test('праздничные темы выключаются', () async {
    today = DateTime(2026, 12, 25, 12);
    settings
      ..dayChanged()
      ..setHolidays(false);
    expect(settings.holiday, isNull);
    expect(AppColors.accent, AppAccent.honey);
    await pumpEventQueue();
    await settings.load();
    expect(settings.hasHolidays, isFalse);
  });

  group('наряды', () {
    test('тебетей даётся за 30 дней и остаётся после срыва', () async {
      expect(settings.reach(calmDays: 29, hasFullGoal: false), isEmpty);
      settings.toggleItem(CapybaraItem.tebetey);
      expect(settings.clothes, {CapybaraItem.mandarin}, reason: 'ещё не заработан');
      expect(settings.reach(calmDays: 30, hasFullGoal: false), [CapybaraItem.tebetey]);
      expect(settings.reach(calmDays: 31, hasFullGoal: false), isEmpty, reason: 'дарится один раз');
      settings.toggleItem(CapybaraItem.tebetey);
      expect(settings.clothes, {CapybaraItem.tebetey}, reason: 'на голове одно место');
      await pumpEventQueue();
      await settings.load();
      settings.reach(calmDays: 0, hasFullGoal: false);
      expect(settings.isOpen(CapybaraItem.tebetey), isTrue);
      expect(settings.clothes, {CapybaraItem.tebetey});
    });

    testWidgets('в окне видно, сколько осталось', (t) async {
      t.view
        ..physicalSize = const Size(390, 1200)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      settings.reach(calmDays: 12, hasFullGoal: true);
      await t.pumpWidget(
        const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: DressSheet()))),
      );
      expect(find.textContaining('Сейчас дней: 12'), findsOneWidget);
      expect(find.textContaining('Чапан появится'), findsNothing);
      expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
      await t.tap(find.text('Тебетей'), warnIfMissed: false);
      await t.tap(find.text('Чапан'));
      await t.pump();
      expect(settings.clothes, {CapybaraItem.mandarin, CapybaraItem.chapan});
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  });

  testWidgets('собранная копилка дарит чапан, а на главной висит гирлянда', (t) async {
    today = DateTime(2026, 12, 31, 12);
    settings.dayChanged();
    final c = FinanceController();
    await t.runAsync(() async {
      await StorageService.clearAll();
      await c.loadFromStorage();
    });
    await t.pumpWidget(MaterialApp(home: MainNavigationScreen(controller: c)));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(HolidayGarland), findsOneWidget);
    expect(find.text('С Новым годом!'), findsOneWidget);

    c.addSavingsGoal(title: 'Чайник', targetAmount: 100, icon: Icons.flag, color: Colors.teal);
    c.updateAccountBalance('acc_mbank', 5000);
    c.depositToGoal(goalId: c.savingsGoals.last.id, amount: 100, fromAccountId: 'acc_mbank');
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.textContaining('теперь есть чапан'), findsOneWidget);
    await t.tap(find.text('Надеть'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(settings.clothes, contains(CapybaraItem.chapan));
    await t.pumpWidget(const SizedBox());
    c.dispose();
    await t.pump(const Duration(seconds: 10));
  });
}
