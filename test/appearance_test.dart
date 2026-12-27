import 'package:finance_management/main.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/theme/app_colors.dart';
import 'package:finance_management/utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final settings = AppearanceSettings.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await settings.load();
  });
  tearDownAll(() async {
    SharedPreferences.setMockInitialValues({});
    await settings.load();
  });

  String sum(double value) => CurrencyFormatter.format(value).replaceAll('\u00A0', ' ');

  test('sums are exact and never rounded up', () {
    expect(sum(820.5), '820,50 сом');
    expect(sum(43315.99), '43 315,99 сом');
    expect(sum(820), '820 сом');
    expect(sum(819.9999999), '820 сом');

    settings.setShowTyiyn(false);
    expect(sum(820.99), '820 сом');
    expect(sum(-820.99), '820 сом');
    expect(sum(819.9999999), '820 сом');
  });

  test('the look survives a restart', () async {
    settings.setAccent(AppAccent.water);
    settings.setVisible(HomeBlock.goals, true);
    settings.move(0, 2);
    await pumpEventQueue();
    final order = settings.order;
    await settings.load();

    expect(AppColors.primary, AppAccent.water.color);
    expect(settings.isVisible(HomeBlock.goals), isTrue);
    expect(settings.isVisible(HomeBlock.limits), isFalse);
    expect(settings.order, order);
    expect(settings.order[2], HomeBlock.shortcuts);
  });

  test('the second colour follows the first until it is chosen', () async {
    for (final accent in AppAccent.values) {
      settings.setAccent(accent);
      expect(AppColors.second, accent.pair);
      expect(accent.pair, isNot(accent));
    }
    settings.setSecond(AppAccent.rose);
    settings.setAccent(AppAccent.honey);
    await pumpEventQueue();
    await settings.load();
    expect(AppColors.secondary, AppAccent.rose.color);
  });

  test('text is readable on both grounds', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final (ground, isVivid, isTinted, isBlack) in [
      for (final ground in [AppGround.light, AppGround.dark])
        for (final isVivid in [true, false])
          for (final isTinted in [true, false])
            for (final isBlack in [true, false]) (ground, isVivid, isTinted, isBlack),
    ]) {
      settings
        ..setGround(ground)
        ..setVivid(isVivid)
        ..setTinted(isTinted)
        ..setBlack(isBlack);
      for (final accent in AppAccent.values) {
        settings.setAccent(accent);
        expect(contrast(AppColors.accentText, AppColors.background), greaterThan(4.5));
        expect(contrast(AppColors.onHoney, AppColors.primary), greaterThan(4.5));
        settings.setSecond(accent);
        expect(contrast(AppColors.secondaryText, AppColors.secondarySoft), greaterThan(4.5));
        for (final color in [AppColors.textPrimary, AppColors.textSecondary, AppColors.textMuted, AppColors.expense]) {
          expect(contrast(color, AppColors.background), greaterThan(4.5), reason: '$accent $ground');
        }
      }
      for (final color in [
        AppColors.textPrimary, AppColors.textSecondary, AppColors.textMuted,
        AppColors.income, AppColors.expense, AppColors.iosBlue, AppColors.iosOrange,
        AppColors.iosYellow, AppColors.iosPurple, AppColors.iosIndigo,
      ]) {
        expect(contrast(color, AppColors.background), greaterThan(4.5));
      }
    }
  });

  testWidgets('the ground follows the phone', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    settings.setGround(AppGround.system);
    expect(AppColors.isDark, isTrue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    settings.phoneBrightnessChanged();
    expect(AppColors.isDark, isFalse);
    settings.setGround(AppGround.dark);
    settings.phoneBrightnessChanged();
    expect(AppColors.isDark, isTrue);
  });

  test('an account keeps what the person changed', () async {
    final controller = FinanceController();
    await controller.loadFromStorage();
    controller.editAccount('acc_mbank', name: 'Основная', lastDigits: '1234', color: Colors.teal, balance: 12.5);
    controller.updateScrapedBankBalance('MBank', 700.25, digits: '1234');

    final account = controller.accounts.single;
    expect((account.name, account.lastDigits, account.balance), ('Основная', '1234', 700.25));
    controller.dispose();
  });

  testWidgets('a new colour reaches open screens at once', (tester) async {
    final controller = FinanceController();
    await tester.pumpWidget(FinanceApp(controller: controller));
    Color? seen;
    tester.state<NavigatorState>(find.byType(Navigator).first).push(
      MaterialPageRoute<void>(
        builder: (_) => Builder(
          builder: (_) {
            seen = AppColors.primary;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    settings.setAccent(AppAccent.rose);
    await tester.pump();
    expect(seen, AppAccent.rose.color);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    controller.dispose();
  });
}
