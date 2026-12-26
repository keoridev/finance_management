import 'package:finance_management/models/capybara_reaction.dart';
import 'package:finance_management/models/goal_pace.dart';
import 'package:finance_management/models/goal_picture.dart';
import 'package:finance_management/models/savings_goal.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/goal_mosaic.dart';
import 'package:finance_management/widgets/goal_sheet.dart';
import 'package:finance_management/widgets/savings_goals_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 20, 12);
  SavingsGoal goal(double current, {double target = 10000, String title = 'Цель', GoalPicture? picture}) => SavingsGoal(
    id: 'g',
    title: title,
    targetAmount: target,
    currentAmount: current,
    icon: Icons.savings_rounded,
    color: Colors.purple,
    targetDate: now,
    picture: picture,
  );
  Transaction put(double amount, int daysAgo, {String to = 'g'}) => Transaction(
    id: '$amount $daysAgo',
    title: 'Копилка',
    amount: amount,
    date: now.subtract(Duration(days: daysAgo)),
    type: TransactionType.expense,
    categoryId: 'cat_savings',
    accountId: 'a',
    toAccountId: to,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('ru_RU');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'xyz.luan/audioplayers.global',
      (_) async => const StandardMethodCodec().encodeSuccessEnvelope(null),
    );
  });

  group('the date', () {
    test('comes from what was put aside in three months', () {
      final pace = GoalPace.of(goal(3000), [put(1500, 30), put(1500, 10)], now)!;
      expect(pace.perDay, 100);
      // 7000 more, 100 a day
      expect(pace.date, DateTime(2026, 12, 20 + 70));
    });

    test('is unknown after one deposit, in the first week and after a long break', () {
      expect(GoalPace.of(goal(1500), [put(1500, 30)], now), isNull);
      expect(GoalPace.of(goal(3000), [put(1500, 3), put(1500, 1)], now), isNull);
      expect(GoalPace.of(goal(3000), [put(1500, 200), put(1500, 150)], now), isNull);
      expect(GoalPace.of(goal(3000), [put(1500, 30, to: 'other'), put(1500, 10, to: 'other')], now), isNull);
    });

    test('is not needed when the goal is reached', () {
      expect(GoalPace.of(goal(10000), [put(5000, 30), put(5000, 10)], now), isNull);
    });
  });

  test('the picture is found by the name', () {
    expect(goal(0, title: 'Велосипед сыну').picture, GoalPicture.bicycle);
    expect(goal(0, title: 'Поездка на Иссык-Куль').picture, GoalPicture.trip);
    expect(goal(0, title: 'iPhone 17').picture, GoalPicture.phone);
    expect(goal(0, title: 'Жаңы үй').picture, GoalPicture.home);
    expect(goal(0, title: 'На завтра').picture, GoalPicture.ornament);
    expect(goal(0, title: 'Велосипед', picture: GoalPicture.car).picture, GoalPicture.car);
  });

  test('there are as many pieces as money', () {
    expect(MosaicPainter.countFor(0), 0);
    expect(MosaicPainter.countFor(0.0001), 1);
    expect(MosaicPainter.countFor(0.5), MosaicPainter.pieces ~/ 2);
    expect(MosaicPainter.countFor(0.9999), MosaicPainter.pieces - 1);
    expect(MosaicPainter.countFor(1), MosaicPainter.pieces);
    final order = MosaicPainter.orderFor(5);
    expect(order.toSet().length, MosaicPainter.pieces);
    expect(MosaicPainter.orderFor(5), order);
  });

  testWidgets('money is put in and the last som makes the capybara dance', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = FinanceController();
    addTearDown(c.dispose);
    c.updateAccountBalance('acc_mbank', 5000);
    c.deleteSavingsGoal(c.savingsGoals.single.id);
    c.addSavingsGoal(title: 'Телефон', targetAmount: 1500, icon: Icons.savings_rounded, color: Colors.purple);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => SingleChildScrollView(child: SavingsGoalsCard(controller: c)),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Телефон'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отложить'));
    await tester.pumpAndSettle();
    expect(c.savingsGoals.single.currentAmount, 1000);
    expect(c.reaction.value, isNull);

    await tester.enterText(find.byType(TextField), '9000');
    await tester.pump();
    expect(tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed, isNull, reason: 'не хватает денег');

    await tester.enterText(find.byType(TextField), '500');
    await tester.pump();
    await tester.tap(find.text('Отложить'));
    await tester.pumpAndSettle();
    expect(c.savingsGoals.single.isCompleted, isTrue);
    expect(c.reaction.value, CapybaraReaction.joy);
    expect(find.text('Собрано'), findsWidgets);
    expect(find.text('Отложить'), findsNothing);

    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить').last);
    await tester.pumpAndSettle();
    expect(c.savingsGoals, isEmpty);
    expect(c.transactions.length, 2);
    expect(find.byType(GoalSheet), findsNothing);
  });

  testWidgets('a goal is made and corrected with its picture', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = FinanceController();
    addTearDown(c.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => EditGoalSheet.show(context, c), child: const Text('go')))),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Поездка');
    await tester.enterText(find.byType(TextField).last, '30000');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Создать цель'));
    await tester.pumpAndSettle();
    final made = c.savingsGoals.last;
    expect((made.title, made.targetAmount, made.picture), ('Поездка', 30000, GoalPicture.trip));
    c.editSavingsGoal(made.id, title: 'Море', targetAmount: 40000, picture: GoalPicture.car);
    final now = c.savingsGoals.last;
    expect((now.title, now.targetAmount, now.picture), ('Море', 40000, GoalPicture.car));
  });
}
