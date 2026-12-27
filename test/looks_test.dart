import 'dart:math' as math;
import 'package:finance_management/models/app_look.dart';
import 'package:finance_management/models/card_background.dart';
import 'package:finance_management/models/scene_moment.dart';
import 'package:finance_management/models/transaction_category.dart';
import 'package:finance_management/screens/appearance_screen.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/theme/app_colors.dart';
import 'package:finance_management/utils/clock.dart';
import 'package:finance_management/widgets/balance_card.dart';
import 'package:finance_management/widgets/capybara.dart';
import 'package:finance_management/widgets/home_header.dart';
import 'package:finance_management/widgets/felt_ornament.dart';
import 'package:finance_management/widgets/profile_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final settings = AppearanceSettings.instance;
  late DateTime now;

  setUpAll(() => initializeDateFormatting('ru_RU'));
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 6, 1, 12);
    Clock.forTests = () => now;
    await settings.load();
  });
  tearDown(() => Clock.forTests = null);

  test('солнце встаёт и садится по времени Бишкека', () {
    void check(DateTime day, double rise, double set) {
      final hours = SceneMoment.sunHours(day);
      expect(hours.rise, closeTo(rise, 0.15), reason: '$day');
      expect(hours.set, closeTo(set, 0.15), reason: '$day');
    }

    // The day is 9 h 02 min long in December, 15 h 20 min in June, and the
    // middle of it is at about one o'clock.
    check(DateTime(2026, 12, 21), 8.47, 17.52);
    check(DateTime(2026, 6, 21), 5.37, 20.73);
    check(DateTime(2026, 3, 21), 7.07, 19.23);
  });

  test('свет меняется по часам, снег идёт зимой', () {
    DayLight at(int month, int hour, [int minute = 0]) => SceneMoment.at(DateTime(2027, month, 15, hour, minute)).light;
    expect([at(7, 3), at(7, 6), at(7, 13), at(7, 20), at(7, 22)], [
      DayLight.night,
      DayLight.dawn,
      DayLight.day,
      DayLight.dusk,
      DayLight.night,
    ]);
    expect(at(1, 18, 30), DayLight.night, reason: 'в январе темнеет рано');
    expect(at(7, 18, 30), DayLight.day);
    expect([for (final m in [11, 12, 1, 2, 3]) SceneMoment.at(DateTime(2027, m, 5)).isWinter], [
      false,
      true,
      true,
      true,
      false,
    ]);
    // The sun goes from left to right, and the moon too, over midnight.
    double way(int hour) => SceneMoment.at(DateTime(2027, 7, 15, hour)).way;
    expect(way(7) < way(13) && way(13) < way(19), isTrue);
    expect(way(22) < way(0) && way(0) < way(4), isTrue);
  });

  test('живой вид можно выключить, ночью капибара всё равно спит в темноте', () {
    now = DateTime(2026, 6, 1, 20);
    expect(settings.sceneMoment.light, DayLight.dusk);
    settings.setSceneLive(false);
    expect(settings.sceneMoment, SceneMoment.still);
    now = DateTime(2026, 6, 1, 23, 30);
    expect(settings.sceneMoment.light, DayLight.night);
  });

  test('тема меняет цвета, узор и вид и переживает перезапуск', () async {
    expect(settings.look, AppLook.usual);
    settings
      ..setAccent(AppAccent.rose)
      ..setScene(Scenery.pasture);
    expect(settings.look, isNull);

    final undo = settings.undoLook;
    settings.setLook(AppLook.issykKul);
    expect((AppColors.accent, AppColors.second), (AppAccent.water, AppAccent.honey));
    expect((settings.scene, FeltPattern.current), (Scenery.lake, FeltPattern.waves));
    await Future<void>.delayed(Duration.zero);
    await settings.load();
    expect(settings.look, AppLook.issykKul);

    undo();
    expect((settings.accent, settings.second, settings.scene), (AppAccent.rose, AppAccent.water, Scenery.pasture));
    expect(settings.pattern, FeltPattern.horns);
    await Future<void>.delayed(Duration.zero);
    await settings.load();
    expect(settings.second, AppAccent.water, reason: 'второй цвет снова сам');
  });

  test('в праздник выбранная тема видна сразу', () {
    now = DateTime(2026, 12, 27, 12);
    expect(settings.accent, AppAccent.sky);
    settings.setLook(AppLook.alaArcha);
    expect((settings.accent, settings.look), (AppAccent.felt, AppLook.alaArcha));
  });

  test('карта без своего фона берёт узор темы', () {
    // So it was written by the versions with the horns only.
    expect(CardBackground.of('horns'), CardBackground.theme);
    expect(CardBackground.of(null), CardBackground.theme);
    for (final b in CardBackground.values) {
      expect(CardBackground.of(b.stored), b);
    }
  });

  test('сочные цвета меняют только показ, записан прежний цвет', () {
    final food = TransactionCategory.defaultCategories.first;
    expect(food.color, isNot(food.storedColor));
    settings.setVivid(false);
    expect(food.color, food.storedColor);
    expect(AppColors.shown(const Color(0xFF123456)), const Color(0xFF123456));
  });

  test('шапка, окрас и фон переживают перезапуск, перемешанное можно вернуть', () async {
    settings
      ..setHeader(HomeHeader.rug)
      ..setFur(CapybaraFur.pink)
      ..setTinted(true)
      ..setBlack(true)
      ..setVivid(false);
    await pumpEventQueue();
    await settings.load();
    expect((settings.header, settings.fur), (HomeHeader.rug, CapybaraFur.pink));
    expect((settings.isTinted, settings.isBlack, settings.isVivid), (true, true, false));

    (Object, Object, Object, Object, Object, Object) all() =>
        (settings.accent, settings.second, settings.scene, settings.pattern, settings.header, settings.fur);
    final before = all();
    for (var seed = 0; seed < 30; seed++) {
      final undo = settings.undoLook;
      settings.shuffle(math.Random(seed));
      expect(settings.accent, isNot(before.$1));
      expect(settings.accent, isNot(settings.second));
      expect(settings.header, isNot(HomeHeader.plain));
      undo();
      expect(all(), before);
    }
  });

  testWidgets('каждая шапка помещается на узком экране и крупным шрифтом', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final header in HomeHeader.values) {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.4), disableAnimations: true),
            child: Scaffold(
              body: ListView(
                children: [
                  HomeHeaderView(
                    style: header,
                    title: 'Декабрь 2026',
                    balance: const BalanceCard(
                      totalBalance: 1234567.89,
                      periodIncome: 5000,
                      periodExpense: 820,
                      periodLabel: 'Этот месяц',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 2));
      expect(t.takeException(), isNull, reason: header.name);
      expect(find.text('Доходы'), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('облака плывут, а с выключенными анимациями стоят', (t) async {
    Widget scene({required bool isStill}) => MediaQuery(
      data: MediaQueryData(disableAnimations: isStill),
      child: const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(width: 300, height: 200, child: SceneryView(scene: Scenery.lake, isMoving: true)),
      ),
    );
    await t.pumpWidget(scene(isStill: false));
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pumpWidget(scene(isStill: true));
    await t.pump(const Duration(seconds: 1));
    expect(t.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('свои цвета можно вернуть после выбора темы', (t) async {
    settings.setAccent(AppAccent.lavender);
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: AppearanceScreen()));
    await t.tap(find.bySemanticsLabel('Сон-Куль'));
    await t.pumpAndSettle();
    expect(settings.look, AppLook.sonKul);
    await t.tap(find.text('Вернуть мои цвета'));
    await t.pumpAndSettle();
    expect(settings.accent, AppAccent.lavender);

    // Between the ready ones there is nothing to lose.
    settings.setLook(AppLook.usual);
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Ала-Арча'));
    await t.pumpAndSettle();
    expect(find.text('Вернуть мои цвета'), findsNothing);
  });
}
