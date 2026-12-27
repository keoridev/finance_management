import 'package:finance_management/models/shyrdak.dart';
import 'package:finance_management/models/transaction.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/screens/shyrdak_screen.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/appearance_settings.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/utils/clock.dart';
import 'package:finance_management/widgets/shyrdak_poster.dart';
import 'package:finance_management/widgets/shyrdak_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ru_RU');
  });
  tearDown(() => Clock.forTests = null);

  Transaction spent(DateTime date, String category, double amount, {TransactionType type = TransactionType.expense}) =>
      Transaction(
        id: '$date$category$amount',
        title: category,
        amount: amount,
        date: date,
        type: type,
        categoryId: category,
        accountId: 'a',
      );
  List<Transaction> newestFirst(List<Transaction> list) => list..sort((a, b) => b.date.compareTo(a.date));

  group('кусочки', () {
    final now = DateTime(2026, 5, 10, 12);
    final month = DateTime(2026, 5);

    test('цвет дня от главной категории, узор от второй', () {
      final rug = Shyrdak.of(
        newestFirst([
          spent(DateTime(2026, 5, 2, 9), 'cat_groceries', 300),
          spent(DateTime(2026, 5, 2, 10), 'cat_transport', 200),
          spent(DateTime(2026, 5, 2, 11), 'cat_transport', 250),
          spent(DateTime(2026, 5, 2, 12), 'cat_salary', 90000, type: TransactionType.income),
          spent(DateTime(2026, 5, 2, 13), 'cat_transfer', 5000, type: TransactionType.transfer),
          spent(DateTime(2026, 5, 2, 14), 'cat_savings', 7000),
        ]),
        month,
        now,
      );
      expect(rug.pieces, hasLength(31));
      expect(rug.pieces[1]!.categories, ['cat_transport', 'cat_groceries']);
      expect(rug.pieces[1]!.spent, 750);
      expect(rug.categories, ['cat_transport', 'cat_groceries']);
    });

    test('до первой записи и после сегодняшнего дня кусочков нет', () {
      final rug = Shyrdak.of([spent(DateTime(2026, 5, 4, 9), 'cat_groceries', 300)], month, now);
      expect(rug.pieces[2], isNull);
      expect(rug.pieces[3]!.size, isPositive);
      expect(rug.pieces[4]!.size, 0, reason: 'день без трат тоже пришит');
      expect(rug.pieces[9], isNotNull);
      expect(rug.pieces[10], isNull);
      expect((rug.sewn, rug.last, rug.isDone), (7, 9, false));
      expect(Shyrdak.of(const [], month, now).isEmpty, isTrue);
    });

    test('пришитый кусочек не меняется от следующих дней', () {
      final before = [for (var d = 1; d <= 20; d++) spent(DateTime(2026, 4, d, 9), 'cat_groceries', 1000)];
      final may = [
        spent(DateTime(2026, 5, 1, 9), 'cat_groceries', 100),
        spent(DateTime(2026, 5, 2, 9), 'cat_groceries', 1000),
        spent(DateTime(2026, 5, 3, 9), 'cat_groceries', 9000),
      ];
      List<int> sizes(List<Transaction> more) => [
        for (final p in Shyrdak.of(newestFirst([...before, ...may, ...more]), month, now).pieces.take(3)) p!.size,
      ];
      expect(sizes([]), [1, 2, 3]);
      expect(sizes([for (var d = 4; d <= 10; d++) spent(DateTime(2026, 5, d, 9), 'cat_shopping', 50000)]), [1, 2, 3]);
    });

    test('в каждом месяце хватает места, и касание попадает в свой день', () {
      for (final days in [28, 29, 30, 31]) {
        expect(ShyrdakPainter.placesOf(days), hasLength(days));
      }
      expect(Shyrdak.of(const [], DateTime(2028, 2), now).pieces, hasLength(29));
      const size = Size(320, 240);
      expect(ShyrdakPainter.dayAt(const Offset(30, 30), size, 31), isNull, reason: 'угол');
      expect(ShyrdakPainter.dayAt(const Offset(80, 30), size, 31), 0);
      expect(ShyrdakPainter.dayAt(const Offset(30, 70), size, 31), 5);
      expect(ShyrdakPainter.dayAt(const Offset(5, 5), size, 31), isNull, reason: 'кайма');
    });
  });

  group('на экране', () {
    late FinanceController c;
    final today = DateTime(2026, 6, 3, 12);

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await AppearanceSettings.instance.load();
      await StorageService.clearAll();
      Clock.forTests = () => today;
      c = FinanceController();
      await c.loadFromStorage();
      await c.resetAllData();
    });
    tearDown(() => c.dispose());

    void month(int days) {
      for (var d = 1; d <= days; d++) {
        c.addTransaction(
          title: 'Globus',
          amount: 100.0 * d,
          date: DateTime(2026, 5, d, 9),
          type: TransactionType.expense,
          categoryId: 'cat_groceries',
          accountId: c.accounts.first.id,
        );
      }
    }

    test('о готовом ковре говорится один раз, в первые дни месяца', () async {
      month(7);
      expect(c.finishedRug, isNull, reason: 'почти пустой');
      month(12);
      expect(c.finishedRug, DateTime(2026, 5));
      Clock.forTests = () => DateTime(2026, 6, 6);
      expect(c.finishedRug, isNull);
      Clock.forTests = () => today;
      c.seeRug(DateTime(2026, 5));
      expect(c.finishedRug, isNull);
      await c.saveToStorage();
      final again = FinanceController();
      await again.loadFromStorage();
      expect(again.finishedRug, isNull);
      again.dispose();
    });

    testWidgets('месяцы листаются, день открывается, картинка без сумм', (t) async {
      t.view
        ..physicalSize = const Size(390, 1800)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.runAsync(() async => month(20));
      await t.pumpWidget(MaterialApp(home: ShyrdakScreen(controller: c, month: DateTime(2026, 5, 9))));
      await t.pumpAndSettle();
      expect(find.text('Май 2026'), findsOneWidget);
      expect(find.text('Ковёр готов. Коснитесь кусочка, чтобы увидеть день.'), findsOneWidget);

      final rug = t.getRect(find.byType(ShyrdakView).first);
      await t.tapAt(rug.topLeft + Offset(rug.width * 2 / 8, rug.height / 6));
      await t.pumpAndSettle();
      expect(find.textContaining('1 мая, потрачено 100'), findsOneWidget);

      await t.tap(find.byIcon(Icons.ios_share_rounded));
      await t.pumpAndSettle();
      final texts = t.widgetList<Text>(
        find.descendant(of: find.byType(ShyrdakPoster), matching: find.byType(Text)),
      );
      expect(texts.map((w) => w.data), ['Май 2026', 'Мой шырдак из трат', 'Продукты', 'ARC Finance']);
      Navigator.of(t.element(find.byType(ShyrdakPosterSheet))).pop();
      await t.pumpAndSettle();

      await t.tap(find.text('Июнь'));
      await t.pumpAndSettle();
      expect(find.text('Июнь 2026'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  });
}
