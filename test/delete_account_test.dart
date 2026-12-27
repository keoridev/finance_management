import 'package:finance_management/models/account.dart';
import 'package:finance_management/screens/settings_screen.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a deleted account leaves the open list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = FinanceController()
      ..addAccount(
        name: 'Simbank',
        bankName: 'Simbank',
        initialBalance: 100,
        type: AccountType.card,
        color: Colors.teal,
      );
    await tester.pumpWidget(MaterialApp(home: SettingsScreen(controller: controller)));
    await tester.pump(const Duration(seconds: 1));
    await tester.scrollUntilVisible(find.text('Банки и счета'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Банки и счета'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Мои счета'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Удалить счёт Simbank'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Удалить'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byTooltip('Удалить счёт Simbank'), findsNothing);
    expect(controller.accounts.single.id, 'acc_mbank');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
