import 'package:finance_management/models/transaction_category.dart';
import 'package:finance_management/screens/debts_screen.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/som_coin.dart';
import 'package:finance_management/widgets/transaction_success_overlay.dart';
import 'package:finance_management/widgets/tunduk_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late FinanceController c;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ru_RU');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.clearAll();
    c = FinanceController();
  });

  Future<void> open(WidgetTester t, Widget child, {bool isStill = false}) => t.pumpWidget(
    MaterialApp(
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: isStill),
        child: app!,
      ),
      home: child,
    ),
  );

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    c.dispose();
    await t.pump(const Duration(seconds: 5));
  }

  TundukPainter tunduk(List<double> values, {TundukShape? from, double progress = 1, int? begun}) =>
      TundukPainter(
        values: values,
        begun: begun ?? values.length,
        from: from,
        progress: progress,
        felt: Colors.amber,
        ringColor: Colors.brown,
        pole: Colors.white,
        picked: Colors.black,
      );

  group('тундук', () {
    test('начинает с прошлого месяца и приходит к новому', () {
      final march = tunduk([for (var i = 0; i < 31; i++) i == 0 ? 100.0 : 50.0]).shape;
      final values = [for (var i = 0; i < 28; i++) i == 0 ? 0.0 : 50.0];
      TundukShape at(double progress) => tunduk(values, from: march, progress: progress).shape;

      expect(at(0).poles, hasLength(31));
      expect(at(0).poles.first.wound, march.poles.first.wound);
      expect(at(0).poles[30].body, 1);
      expect(at(0.5).poles.first.wound, inExclusiveRange(0, march.poles.first.wound));
      expect(at(0.5).poles[30].body, inExclusiveRange(0, 1));

      final done = at(1), plain = tunduk(values).shape;
      expect(done.poles, hasLength(28));
      for (var i = 0; i < 28; i++) {
        expect(done.poles[i].wound, plain.poles[i].wound);
        expect(done.poles[i].turn, plain.poles[i].turn);
        expect(done.poles[i].body, 1);
      }
    });

    test('из месяца в год и обратно не ломается', () {
      final month = tunduk(List.filled(31, 10.0)).shape;
      final year = tunduk(List.filled(12, 300.0), from: month, progress: 0.5).shape;
      expect(year.poles, hasLength(12));
      final back = tunduk(List.filled(30, 10.0), from: year, progress: 0.5).shape;
      expect(back.poles, hasLength(30));
      expect(back.poles.map((p) => p.body), everyElement(1));
    });
  });

  testWidgets('закрытый долг перечёркивается, складывается и уходит в закрытые', (t) async {
    // The latest one stands on top.
    c.debts.add(person: 'Нургуль', amount: 1500, isMine: false);
    final debt = c.debts.add(person: 'Айбек', amount: 3000, isMine: false);
    await open(t, DebtsScreen(controller: c));
    final full = t.getSize(find.byType(DebtRow).first).height;
    final below = find.text('Нургуль');
    final place = t.getTopLeft(below).dy;

    c.debts.pay(debt.id, 3000);
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Закрытые'), findsNothing, reason: 'строка ещё на месте');
    expect(find.text('Айбек'), findsOneWidget);
    expect(t.getTopLeft(below).dy, place);

    await t.pump(const Duration(milliseconds: 380));
    expect(t.getTopLeft(below).dy, inExclusiveRange(place - full, place), reason: 'складывается');

    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(find.text('Закрытые'), findsOneWidget);
    expect(find.text('Айбек'), findsOneWidget);
    expect(t.getTopLeft(below).dy, closeTo(place - full, 1));
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('долг, удалённый во время анимации, исчезает сразу', (t) async {
    final debt = c.debts.add(person: 'Айбек', amount: 3000, isMine: true);
    await open(t, DebtsScreen(controller: c));
    c.debts.pay(debt.id, 3000);
    await t.pump(const Duration(milliseconds: 300));
    c.debts.remove(debt.id);
    await t.pump();
    expect(find.text('Айбек'), findsNothing);
    await close(t);
  });

  testWidgets('без анимаций на телефоне долг закрывается сразу', (t) async {
    final debt = c.debts.add(person: 'Айбек', amount: 3000, isMine: false);
    await open(t, DebtsScreen(controller: c), isStill: true);
    c.debts.pay(debt.id, 3000);
    await t.pump();
    expect(find.text('Закрытые'), findsOneWidget);
    await close(t);
  });

  group('монета', () {
    late BuildContext at;

    Future<void> record(WidgetTester t, {bool isIncome = false, bool isStill = false}) async {
      await open(
        t,
        Builder(
          builder: (context) {
            at = context;
            return const Scaffold();
          },
        ),
        isStill: isStill,
      );
      TransactionSuccessOverlay.show(
        at,
        title: 'Globus',
        amount: 100,
        isIncome: isIncome,
        category: TransactionCategory.transfer,
      );
      await t.pump();
    }

    Future<void> leave(WidgetTester t) async {
      await t.pump(const Duration(seconds: 5));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Globus'), findsNothing);
      await close(t);
    }

    testWidgets('летит снизу в значок категории', (t) async {
      await record(t);
      final icon = find.byIcon(TransactionCategory.transfer.icon);
      expect(icon, findsOneWidget);
      double away() => (t.getCenter(find.byType(SomCoinFace)) - t.getCenter(icon)).distance;
      await t.pump(const Duration(milliseconds: 200));
      final start = away();
      await t.pump(const Duration(milliseconds: 480));
      expect(away(), lessThan(start / 4));
      await t.pump(const Duration(milliseconds: 200));
      expect(find.byType(SomCoinFace), findsNothing);
      await leave(t);
    });

    testWidgets('не летит у дохода и когда анимации выключены', (t) async {
      await record(t, isIncome: true);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(SomCoinFace), findsNothing);
      await t.pump(const Duration(seconds: 6));
      await t.pump(const Duration(seconds: 1));
      await record(t, isStill: true);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(SomCoinFace), findsNothing);
      await leave(t);
    });
  });
}
