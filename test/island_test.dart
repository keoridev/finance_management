import 'package:finance_management/screens/island_screen.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/services/widget_launch_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel('com.example.finance_management/widget');
  late Map<String, bool> status;
  late List<String> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'islandStatus' => status,
        'tryIsland' || 'checkPhoneIsland' || 'tryCategoryQuestion' => true,
        _ => null,
      };
    });
  });

  Future<void> open(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(360, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: IslandScreen()));
    await tester.pumpAndSettle();
  }

  testWidgets('without the permission it asks for it first', (tester) async {
    status = {'phone': false, 'canDraw': false, 'settings': false};
    await open(tester);
    expect(find.text('Попробовать'), findsNothing);
    await tester.tap(find.text('Разрешить'));
    expect(calls, contains('requestOverlayPermission'));
  });

  testWidgets('the island of the phone is used after the person has seen it work', (tester) async {
    status = {'phone': false, 'open': true, 'refused': false, 'canDraw': true, 'settings': true};
    await open(tester);
    expect(find.text('Рисует ARC Finance вокруг камеры'), findsOneWidget);
    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    expect(calls, contains('checkPhoneIsland'));
    status = {...status, 'phone': true};
    await tester.tap(find.text('Да, была'));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool(WidgetLaunchService.seenIslandKey), isTrue);
    expect(find.text('В островке самого телефона'), findsOneWidget);
    expect(find.text('Проверить снова'), findsOneWidget);
  });

  testWidgets('a phone that shows nothing leaves the island to the app', (tester) async {
    status = {'phone': false, 'open': true, 'refused': false, 'canDraw': true, 'settings': true};
    await open(tester);
    await tester.tap(find.text('Проверить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Нет'));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool(WidgetLaunchService.seenIslandKey), isFalse);
    expect(find.textContaining('Телефон не пускает'), findsOneWidget);

    // It said no by itself: there is nothing to ask about.
    status = {...status, 'refused': true};
    await tester.tap(find.text('Проверить снова'));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Да, была'), findsNothing);
  });

  testWidgets('it can be tried and switched off', (tester) async {
    status = {'phone': false, 'canDraw': true, 'settings': false};
    await open(tester);
    await tester.tap(find.text('Попробовать'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(calls, contains('tryIsland'));
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool(WidgetLaunchService.islandKey), isFalse);
    expect(find.text('Попробовать'), findsNothing);
  });

  testWidgets('the question about the category can be tried and switched off', (tester) async {
    status = {'phone': false, 'canDraw': true, 'settings': false};
    await open(tester);
    await tester.tap(find.text('Посмотреть вопрос'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(calls, contains('tryCategoryQuestion'));
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool(AppearanceSettings.askCategoryKey), isFalse);
    expect(find.text('Посмотреть вопрос'), findsNothing);
  });

  testWidgets('when a native dynamic island is detected it can switch to drawing its own', (tester) async {
    status = {'phone': true, 'open': true, 'refused': false, 'canDraw': true, 'settings': false};
    await open(tester);
    expect(find.text('В островке самого телефона'), findsOneWidget);
    expect(find.text('Рисовать свой'), findsOneWidget);

    status = {...status, 'phone': false};
    await tester.ensureVisible(find.byType(Switch).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getBool(WidgetLaunchService.seenIslandKey), isFalse);
    expect(find.text('Рисует ARC Finance вокруг камеры'), findsOneWidget);
  });
}
