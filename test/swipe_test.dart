import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/transaction_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late FinanceController c;

  setUp(() async {
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ru_RU');
    AppearanceSettings.instance.setAsksOnSwipe(true);
    c = FinanceController();
    c.addTransaction(
      title: 'Кофе', amount: 90, date: DateTime.now(), type: TransactionType.expense,
      categoryId: 'cat_restaurants', accountId: 'acc_mbank',
    );
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (context, _) => TransactionGroup(controller: c, transactions: c.transactions.toList()),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester t, double dx) async {
    await t.drag(find.text('Кофе').first, Offset(dx, 0));
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    c.dispose();
  }

  testWidgets('a swipe left deletes only after the answer', (t) async {
    await open(t);
    await swipe(t, -600);
    expect(find.text('Удалить операцию?'), findsOneWidget);
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect((c.transactions.length, c.archivedCount), (1, 0));
    expect(find.text('Кофе'), findsOneWidget);

    await swipe(t, -600);
    await t.tap(find.text('Удалить'));
    await t.pumpAndSettle();
    expect((c.transactions.length, c.archivedCount), (0, 1));
    await close(t);
  });

  testWidgets('a swipe right repeats only after the answer', (t) async {
    await open(t);
    await swipe(t, 600);
    expect(find.text('Повторить операцию?'), findsOneWidget);
    // A tap beside the sheet is a no.
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(c.transactions.length, 1);

    await swipe(t, 600);
    await t.tap(find.widgetWithText(ElevatedButton, 'Повторить'));
    await t.pump(const Duration(milliseconds: 600));
    expect(c.transactions.length, 2);
    await close(t);
  });

  testWidgets('the question can be turned off, but not by a cancelled one', (t) async {
    await open(t);
    await swipe(t, -600);
    await t.tap(find.text('Больше не спрашивать'));
    await t.pumpAndSettle();
    await t.tap(find.text('Отмена'));
    await t.pumpAndSettle();
    expect(AppearanceSettings.instance.asksOnSwipe, isTrue);

    await swipe(t, -600);
    await t.tap(find.text('Больше не спрашивать'));
    await t.pumpAndSettle();
    await t.tap(find.text('Удалить'));
    await t.pumpAndSettle();
    expect(AppearanceSettings.instance.asksOnSwipe, isFalse);

    c.restoreTransaction(c.archivedTransactions.first.id);
    await t.pumpAndSettle();
    await swipe(t, -600);
    expect(find.text('Удалить операцию?'), findsNothing);
    expect(c.archivedCount, 1);
    await close(t);
  });

  test('the choice is kept', () async {
    addTearDown(c.dispose);
    AppearanceSettings.instance.setAsksOnSwipe(false);
    await pumpEventQueue();
    expect((await SharedPreferences.getInstance()).getBool(AppearanceSettings.swipeKey), isFalse);
    await AppearanceSettings.instance.load();
    expect(AppearanceSettings.instance.asksOnSwipe, isFalse);
  });
}
