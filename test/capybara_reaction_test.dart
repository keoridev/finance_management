import 'package:finance_management/models/capybara_reaction.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/state/notification_controller.dart';
import 'package:finance_management/screens/profile_screen.dart';
import 'package:finance_management/utils/clock.dart';
import 'package:finance_management/widgets/capybara.dart';
import 'package:finance_management/widgets/capybara_reaction_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 20, 15);
  Transaction tx(double amount, {int daysAgo = 0, String category = 'cat_groceries', String? goal, TransactionType? type}) =>
      Transaction(
        id: '$amount-$daysAgo-$category',
        title: 'x',
        amount: amount,
        date: now.subtract(Duration(days: daysAgo)),
        type: type ?? TransactionType.expense,
        categoryId: category,
        accountId: 'acc_mbank',
        toAccountId: goal,
      );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ru_RU');
  });
  tearDown(() => Clock.forTests = null);

  group('what the capybara reacts to', () {
    final usual = [for (var d = 1; d <= 20; d++) tx(500, daysAgo: d)];

    test('an expense is large when it takes more than three usual days', () {
      expect(CapybaraReaction.to(tx(1400), usual, now), isNull);
      expect(CapybaraReaction.to(tx(1900), usual, now), CapybaraReaction.largeExpense);
    });

    test('nothing is large while a week is not recorded', () {
      expect(CapybaraReaction.to(tx(50000), [for (var d = 0; d < 6; d++) tx(100, daysAgo: d)], now), isNull);
      expect(CapybaraReaction.to(tx(50000), const [], now), isNull);
    });

    test('money put aside is not lost', () {
      expect(CapybaraReaction.to(tx(9000, goal: 'goal_dream'), usual, now), isNull);
    });

    test('a salary is one, an income is not, an old salary is not', () {
      const income = TransactionType.income;
      expect(CapybaraReaction.to(tx(40000, category: 'cat_salary', type: income), usual, now), CapybaraReaction.salary);
      expect(CapybaraReaction.to(tx(40000, category: 'cat_other_income', type: income), usual, now), isNull);
      expect(CapybaraReaction.to(tx(40000, category: 'cat_salary', type: income, daysAgo: 9), usual, now), isNull);
    });
  });

  test('a closed debt makes it dance even when much was paid', () {
    final c = FinanceController();
    addTearDown(c.dispose);
    for (var d = 1; d <= 10; d++) {
      c.addTransaction(
        title: 'x',
        amount: 100,
        date: DateTime.now().subtract(Duration(days: d)),
        type: TransactionType.expense,
        categoryId: 'cat_groceries',
        accountId: 'acc_mbank',
      );
    }
    expect(c.reaction.value, isNull);
    final debt = c.debts.add(person: 'Айбек', amount: 5000, isMine: true);
    c.payDebt(debt, 2000, accountId: 'acc_mbank');
    expect(c.reaction.value, CapybaraReaction.largeExpense);
    c.payDebt(c.debts.byId(debt.id)!, 3000, accountId: 'acc_mbank');
    expect(c.reaction.value, CapybaraReaction.joy);
  });

  for (final reaction in CapybaraReaction.values) {
    testWidgets('$reaction is played once and leaves nothing behind', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => CapybaraReactionStage.show(context, reaction),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await tester.pump();
      for (var i = 0; i < 27; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(CapybaraAct), findsOneWidget);
      }
      await tester.pumpAndSettle();
      expect(find.byType(CapybaraAct), findsNothing);
    });
  }

  testWidgets('it does not come when the phone asks for no animations', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => CapybaraReactionStage.show(context, CapybaraReaction.salary),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    expect(find.byType(CapybaraAct), findsNothing);
  });

  testWidgets('it sleeps in the profile at night and not by day', (tester) async {
    final c = FinanceController();
    final n = NotificationController();
    addTearDown(c.dispose);
    await AppearanceSettings.instance.load();
    Future<CapybaraFace> faceAt(int hour) async {
      Clock.forTests = () => DateTime(2026, 6, 1, hour);
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(key: ValueKey(hour), controller: c, notificationController: n)));
      return tester.widget<Capybara>(find.byType(Capybara).first).face;
    }

    expect(await faceAt(2), CapybaraFace.asleep);
    expect(await faceAt(23), CapybaraFace.asleep);
    expect(await faceAt(12), isNot(CapybaraFace.asleep));
    await tester.pumpWidget(const SizedBox());
    n.dispose();
  });
}
