import 'dart:io';

import 'package:finance_management/screens/receipt_scanner_screen.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Android launcher icons are real PNG files of the right size', () {
    const sizes = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };

    for (final entry in sizes.entries) {
      final path =
          'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png';
      final bytes = File(path).readAsBytesSync();

      expect(
        bytes.sublist(0, 8),
        [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
        reason: '$path is not a PNG, AAPT refuses to compile it',
      );
      final header = ByteData.sublistView(bytes, 16, 24);
      expect(header.getUint32(0), entry.value, reason: path);
      expect(header.getUint32(4), entry.value, reason: path);
    }
  });

  test('Release manifest requests network access', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();

    expect(manifest, contains('android.permission.INTERNET'));
  });

  testWidgets('A photo that cannot be recognised never becomes a sample receipt', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    const picker = MethodChannel('plugins.flutter.io/image_picker');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      picker,
      (call) async => 'assets/images/app_logo.jpg',
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        picker,
        null,
      ),
    );

    final controller = FinanceController();
    await tester.pumpWidget(
      MaterialApp(home: ReceiptScannerScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // No API key is configured, so recognition of this photo must fail.
    await tester.tap(find.byIcon(Icons.photo_library_rounded));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Гипермаркет «Фрунзе»'), findsNothing);
    expect(find.textContaining('API-ключ'), findsOneWidget);
    final save = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Записать расход в ARC'),
    );
    expect(save.onPressed, isNull);
  });
}
