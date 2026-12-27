import 'package:finance_management/l10n/tr.dart';
import 'package:finance_management/main.dart';
import 'package:finance_management/models/help_topic.dart';
import 'package:finance_management/screens/security_screen.dart';
import 'package:finance_management/screens/settings_screen.dart';
import 'package:finance_management/services/phone_lock.dart';
import 'package:finance_management/state/app_lock.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/utils/clock.dart';
import 'package:finance_management/widgets/lock_gate.dart';
import 'package:finance_management/widgets/surface_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Phone extends PhoneLock {
  Biometrics has = Biometrics.ready;
  bool isOwner = true;
  bool isSecure = true;
  int asked = 0;
  bool isHidden = false;

  @override
  Future<Biometrics> biometrics() async => has;

  @override
  Future<bool> askBiometrics() async {
    asked++;
    return isOwner;
  }

  @override
  Future<bool> hasScreenLock() async => isSecure;

  @override
  Future<bool> askScreenLock() async => isOwner;

  @override
  Future<void> hideInRecents(bool isHidden) async => this.isHidden = isHidden;
}

void main() {
  late _Phone phone;
  late AppLock lock;
  var now = DateTime(2026, 5, 10, 12);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    phone = _Phone();
    lock = AppLock.instance = AppLock(phone: phone);
    now = DateTime(2026, 5, 10, 12);
    Clock.forTests = () => now;
  });
  tearDown(() {
    Clock.forTests = null;
    AppLock.instance = AppLock();
  });

  void leave(Duration time) {
    lock.didChangeAppLifecycleState(AppLifecycleState.hidden);
    lock.didChangeAppLifecycleState(AppLifecycleState.paused);
    now = now.add(time);
    lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
  }

  Future<void> type(WidgetTester t, String code) async {
    for (final digit in code.split('')) {
      await t.tap(find.text(digit));
      await t.pump();
    }
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 80));
    }
  }

  test('без кода приложение не закрывается', () async {
    await lock.load();
    leave(const Duration(days: 1));
    expect((lock.isOn, lock.isLocked), (false, false));
  });

  test('код спрашивается после запуска и подходит только верный', () async {
    await lock.setCode('2580');
    expect(lock.isLocked, isFalse);
    expect(phone.isHidden, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().map((k) => '${prefs.get(k)}').any((v) => v.contains('2580')), isFalse);

    lock = AppLock(phone: phone);
    await lock.load();
    expect(lock.isLocked, isTrue);
    expect(lock.unlock('2581'), isFalse);
    expect(lock.isLocked, isTrue);
    expect(lock.unlock('2580'), isTrue);
    expect(lock.isLocked, isFalse);
  });

  test('после ухода код спрашивается через выбранное время', () async {
    await lock.setCode('2580');
    leave(const Duration(seconds: 59));
    expect(lock.isLocked, isFalse);
    leave(const Duration(minutes: 1));
    expect(lock.isLocked, isTrue);
    lock.unlock('2580');

    lock.setDelay(LockDelay.none);
    leave(Duration.zero);
    expect(lock.isLocked, isTrue);
    lock.unlock('2580');

    lock.setDelay(LockDelay.five);
    leave(const Duration(minutes: 4));
    expect(lock.isLocked, isFalse);
    // Перевод часов назад не помогает.
    leave(const Duration(hours: -1));
    expect(lock.isLocked, isTrue);
  });

  test('после пяти ошибок пауза, она растёт и переживает перезапуск', () async {
    await lock.setCode('2580');
    lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    for (var i = 0; i < 4; i++) {
      lock.check('0000');
      expect(lock.pause, Duration.zero);
    }
    lock.check('0000');
    expect(lock.pause, const Duration(seconds: 30));
    expect(lock.check('2580'), isFalse, reason: 'во время паузы не принимается и верный');
    await pumpEventQueue();

    lock = AppLock(phone: phone);
    await lock.load();
    expect(lock.pause, const Duration(seconds: 30));
    now = now.add(const Duration(seconds: 30));
    lock.check('0000');
    expect(lock.pause, const Duration(minutes: 1));
    now = now.add(const Duration(minutes: 1));
    expect(lock.unlock('2580'), isTrue);
    lock.check('0000');
    expect(lock.pause, Duration.zero);
  });

  test('отпечаток включается, только если телефон узнал владельца', () async {
    await lock.setCode('2580');
    phone.isOwner = false;
    expect(await lock.setBiometrics(true), isFalse);
    expect(lock.usesBiometrics, isFalse);
    phone.isOwner = true;
    expect(await lock.setBiometrics(true), isTrue);
    leave(const Duration(minutes: 2));
    phone.isOwner = false;
    expect(await lock.unlockWithBiometrics(), isFalse);
    expect(lock.isLocked, isTrue);
    phone.isOwner = true;
    expect(await lock.unlockWithBiometrics(), isTrue);
    expect(lock.isLocked, isFalse);
  });

  test('забытый код снимает блокировка телефона, если она была при владельце', () async {
    phone.isSecure = false;
    await lock.setCode('2580');
    leave(const Duration(minutes: 2));
    // Чужой поставил свою блокировку уже потом.
    phone.isSecure = true;
    expect(await lock.recover(), isFalse);
    expect(lock.isLocked, isTrue);

    lock.unlock('2580');
    await pumpEventQueue();
    leave(const Duration(minutes: 2));
    expect(await lock.recover(), isTrue);
    expect((lock.isOn, lock.isLocked, phone.isHidden), (false, false, false));
  });

  testWidgets('код включается в настройках и закрывает приложение', (t) async {
    t.view.physicalSize = const Size(400, 850);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (_, child) => LockGate(child: child!),
        home: const SecurityScreen(),
      ),
    );
    await t.pump();
    await t.tap(find.byType(Switch).first);
    await settle(t);
    await type(t, '2580');
    expect(find.text('Повторите код'), findsOneWidget);
    await type(t, '2581');
    expect(find.text('Коды не совпали. Начните сначала'), findsOneWidget);
    await type(t, '2580');
    await type(t, '2580');
    await settle(t);
    expect(lock.isOn, isTrue);
    await t.tap(find.text('Включить'));
    await settle(t);
    expect(lock.usesBiometrics, isTrue);

    // Экран остаётся под замком и не виден.
    phone.isOwner = false;
    leave(const Duration(minutes: 2));
    await settle(t);
    expect(find.text('Введите код'), findsOneWidget);
    expect(find.text('Сменить код'), findsNothing);
    expect(phone.asked, 2, reason: 'отпечаток спрашивается сам');
    expect(await lock.didPopRoute(), isTrue);

    await type(t, '1111');
    expect(find.textContaining('Код не подошёл'), findsOneWidget);
    await type(t, '2580');
    await settle(t);
    expect(find.text('Введите код'), findsNothing);
    expect(find.text('Сменить код'), findsOneWidget);

    // Выключить можно, только зная код.
    await t.tap(find.byType(Switch).first);
    await settle(t);
    expect(find.text('Введите нынешний код'), findsOneWidget);
    await type(t, '2580');
    await settle(t);
    expect(lock.isOn, isFalse);
  });

  testWidgets('приложение открывается под замком, после кода сразу главный экран', (t) async {
    t.view.physicalSize = const Size(800, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await lock.setCode('2580');
      await lock.load();
    });
    await t.pumpWidget(FinanceApp(controller: FinanceController()));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Введите код'), findsOneWidget);
    expect(find.text('Общий баланс'), findsNothing);
    await type(t, '2580');
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Общий баланс'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('код помещается на маленьком экране и крупным шрифтом', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await lock.setCode('2580');
      await lock.load();
    });
    for (final scale in [1.0, 1.6]) {
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: const Size(320, 568), textScaler: TextScaler.linear(scale)),
            child: const LockGate(child: SizedBox()),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      if (scale == 1) expect(find.text('0').hitTestable(), findsOneWidget);
    }
  });

  testWidgets('настройка находится поиском, раздел открывается', (t) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: SettingsScreen(controller: FinanceController())));
    await t.pump();
    await t.enterText(find.byType(TextField), 'темная');
    await t.pump();
    expect(find.text('Оформление'), findsOneWidget);
    expect(find.text('Банки и счета'), findsNothing);
    await t.enterText(find.byType(TextField), 'пароль');
    await t.pump();
    expect(find.text('Код для входа'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'ыыы');
    await t.pump();
    expect(find.textContaining('Такого нет'), findsOneWidget);
    await t.tap(find.byTooltip('Стереть'));
    await t.pump();
    await t.tap(find.text('Деньги и планы'));
    await t.pumpAndSettle();
    expect(find.text('День зарплаты'), findsOneWidget);
    // The guessing of categories is on from the start, the rounding is not.
    final rounding = find.descendant(
      of: find.ancestor(of: find.text('Округление в копилку'), matching: find.byType(SurfaceRow)),
      matching: find.byType(Switch),
    );
    expect(t.widget<Switch>(rounding).value, isFalse);
    await t.tap(rounding);
    await t.pump();
    expect(t.widget<Switch>(rounding).value, isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  test('ответы и сроки есть и на кыргызском', () {
    AppLanguage.current = AppLanguage.ky;
    addTearDown(() => AppLanguage.current = AppLanguage.ru);
    for (final topic in HelpTopic.values) {
      for (final phrase in topic.phrases) {
        expect(tr(phrase), isNot(phrase));
      }
    }
    for (final delay in LockDelay.values) {
      expect(delay.title, isNot(contains('ерез')));
    }
  });
}
