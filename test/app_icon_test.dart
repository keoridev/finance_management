import 'dart:io';
import 'package:finance_management/widgets/app_icon_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('com.example.finance_management/widget');
  final asked = <String>[];
  String? current;
  var isAllowed = true;

  setUp(() {
    asked.clear();
    current = 'capybara';
    isAllowed = true;
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'getAppIcon') return current;
      if (call.method != 'setAppIcon') return null;
      asked.add('${(call.arguments as Map)['name']}');
      return isAllowed;
    });
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: AppIconPicker())));
    await t.pump();
  }

  bool isChosen(WidgetTester t, String title) =>
      t.widget<Semantics>(find.byWidgetPredicate((w) => w is Semantics && w.properties.label == title)).properties.selected!;

  testWidgets('иконка меняется, а отказ телефона виден', (t) async {
    await open(t);
    expect(isChosen(t, 'Капибара'), isTrue);
    await t.tap(find.text('Тундук'));
    await t.pump();
    expect(asked, ['tunduk']);
    expect(isChosen(t, 'Тундук'), isTrue);

    isAllowed = false;
    await t.tap(find.text('Монета'));
    await t.pump();
    await t.pump();
    expect(find.text('Телефон не дал сменить иконку'), findsOneWidget);
    expect(isChosen(t, 'Тундук'), isTrue);
  });

  testWidgets('там, где сменить нельзя, выбора нет', (t) async {
    current = null;
    await open(t);
    expect(find.text('Иконка приложения'), findsNothing);
  });

  test('каждая иконка есть и в Android, и в айфоне', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final kotlin = File(
      'android/app/src/main/kotlin/com/example/finance_management/AppIcon.kt',
    ).readAsStringSync();
    final project = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    for (final icon in AppIcon.values) {
      expect(File(icon.picture).existsSync(), isTrue, reason: icon.name);
      if (icon == AppIcon.capybara) continue;
      final name = icon.name[0].toUpperCase() + icon.name.substring(1);
      expect(manifest, contains('android:name=".${name}Icon"'));
      expect(manifest, contains('android:icon="@mipmap/ic_launcher_${icon.name}"'));
      expect(kotlin, contains('"${icon.name}" to "${name}Icon"'));
      expect(project, contains('AppIcon$name'));
      expect(File('ios/Runner/Assets.xcassets/AppIcon$name.appiconset/Icon.png').existsSync(), isTrue);
    }
  });
}
