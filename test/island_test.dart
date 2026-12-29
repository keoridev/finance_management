import 'package:finance_management/screens/island_screen.dart';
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
        'tryIsland' => true,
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

  testWidgets('the island of the phone is used, but the own one can be chosen', (tester) async {
    status = {'phone': true, 'canDraw': true, 'settings': true};
    await open(tester);
    expect(find.text('В островке самого телефона'), findsOneWidget);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(find.text('Рисует ARC Finance вокруг камеры'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool(WidgetLaunchService.ownIslandKey), isTrue);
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
}
