import 'dart:convert';
import 'dart:io';
import 'package:finance_management/models/account.dart';
import 'package:finance_management/models/card_background.dart';
import 'package:finance_management/models/goal_picture.dart';
import 'package:finance_management/models/transaction_type.dart';
import 'package:finance_management/services/attachment_service.dart';
import 'package:finance_management/services/database_service.dart';
import 'package:finance_management/services/storage_service.dart';
import 'package:finance_management/state/finance_controller.dart';
import 'package:finance_management/widgets/account_card.dart';
import 'package:finance_management/widgets/edit_account_modal.dart';
import 'package:finance_management/widgets/transaction_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late FinanceController controller;

  setUpAll(() async {
    sqfliteFfiInit();
    DatabaseService.mockDatabaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('ru_RU');
  });

  File photo(String name) => File('${temp.path}/$name.png')
    ..writeAsBytesSync(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
    );

  Future<void> restart() async {
    await controller.saveToStorage();
    controller.dispose();
    controller = FinanceController();
    await controller.loadFromStorage();
  }

  void add(String id, TransactionType type) => controller.addTransaction(
    id: id,
    title: 'Операция',
    amount: 100,
    date: DateTime.now(),
    type: type,
    categoryId: 'cat_other_expense',
    accountId: 'acc_mbank',
  );

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('attachments');
    AttachmentService.testDirectory = temp;
    SharedPreferences.setMockInitialValues({});
    await StorageService.clearAll();
    controller = FinanceController();
    await controller.loadFromStorage();
  });

  tearDown(() async {
    await controller.saveToStorage();
    controller.dispose();
    temp.deleteSync(recursive: true);
  });

  test('comment and photo survive a restart, the archive and a restore', () async {
    add('a', TransactionType.expense);
    add('b', TransactionType.income);
    expect(controller.updateTransactionComment('a', ' Подарок маме '), isTrue);
    expect(await controller.setTransactionPhoto('a', photo('one').path), isTrue);
    expect(await controller.setTransactionPhoto('b', photo('two').path), isTrue);
    await restart();

    String? comment(String id) => controller.transactions.singleWhere((t) => t.id == id).comment;
    expect(comment('a'), 'Подарок маме');
    expect(File(controller.photoOf('a')!).existsSync(), isTrue);
    expect(controller.photoOf('b'), isNot(controller.photoOf('a')));

    controller.deleteTransaction('a');
    await restart();
    controller.restoreTransaction('a');
    expect(comment('a'), 'Подарок маме');
    expect(controller.photoOf('a'), isNotNull);

    controller.updateTransactionComment('a', '');
    expect(comment('a'), isNull);
  });

  test('replaced and removed photos leave no files', () async {
    add('a', TransactionType.expense);
    final files = Directory('${temp.path}/attachments');
    await controller.setTransactionPhoto('a', photo('one').path);
    final first = controller.photoOf('a');
    await controller.setTransactionPhoto('a', photo('two').path);
    expect(controller.photoOf('a'), isNot(first));
    expect(files.listSync(), hasLength(1));

    expect(await controller.setTransactionPhoto('a', '${temp.path}/missing.png'), isFalse);
    expect(controller.photoOf('a'), isNotNull);

    await controller.setTransactionPhoto('a', null);
    expect(controller.photoOf('a'), isNull);
    expect(files.listSync(), isEmpty);
  });

  test('the background of a card and the picture of a goal survive a restart', () async {
    Account card() => controller.accounts.first;
    final files = Directory('${temp.path}/attachments');
    void change(CardBackground background, {String? photo}) => controller.editAccount(
      card().id,
      name: 'Моя',
      lastDigits: '',
      color: Colors.teal,
      background: background,
      photo: photo,
    );

    expect(card().background, CardBackground.horns);
    controller.editSavingsGoal(
      controller.savingsGoals.first.id,
      title: 'На мечту',
      targetAmount: 100,
      picture: GoalPicture.car,
    );
    change(CardBackground.photo, photo: photo('own').path);
    await pumpEventQueue();
    await restart();
    expect(card().background, CardBackground.photo);
    expect(File(AttachmentService.pathOf(card().photoId)!).existsSync(), isTrue);
    expect(controller.savingsGoals.first.picture, GoalPicture.car);

    // Another edit does not lose the photo, a pattern takes its place.
    change(CardBackground.photo);
    await pumpEventQueue();
    expect(AttachmentService.pathOf(card().photoId), isNotNull);
    change(CardBackground.waves);
    await pumpEventQueue();
    await restart();
    expect(card().background, CardBackground.waves);
    expect(files.listSync(), isEmpty);
  });

  testWidgets('a pattern is chosen in the form of the account', (tester) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EditAccountForm(controller: controller, account: controller.accounts.first),
          ),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Тундук'));
    await tester.pump();
    expect(tester.widget<AccountCard>(find.byType(AccountCard)).account.background, CardBackground.tunduk);
    expect(controller.accounts.first.background, CardBackground.horns, reason: 'ещё не сохранено');
    await tester.tap(find.text('Сохранить'));
    await tester.pump(const Duration(seconds: 1));
    expect(controller.accounts.first.background, CardBackground.tunduk);
  });

  test('a database of the previous version keeps its transactions', () async {
    final path = '${temp.path}/old.db';
    const columns =
        'id TEXT PRIMARY KEY, title TEXT NOT NULL, amount REAL NOT NULL, date INTEGER NOT NULL, type INTEGER NOT NULL, '
        'category_id TEXT NOT NULL, account_id TEXT NOT NULL, to_account_id TEXT, note TEXT';
    for (final hasArchive in [true, false]) {
      await databaseFactoryFfi.deleteDatabase(path);
      final db = await databaseFactoryFfi.openDatabase(path);
      await db.execute('CREATE TABLE transactions ($columns)');
      if (hasArchive) await db.execute('CREATE TABLE archived_transactions ($columns)');
      await db.insert('transactions', {
        'id': 'x', 'title': 'Старая', 'amount': 5, 'date': 1, 'type': 0, 'category_id': 'c', 'account_id': 'a',
      });
      await DatabaseService.onUpgrade(db, 2, 3);
      final row = (await db.query('transactions')).single;
      expect(row['title'], 'Старая');
      expect(row.containsKey('comment'), isTrue);
      await db.close();
    }
  });

  testWidgets('a comment is written in the details and shown in the list', (tester) async {
    add('a', TransactionType.income);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => TransactionGroup(
              controller: controller,
              transactions: controller.transactions,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Операция'));
    await tester.pumpAndSettle();
    expect(find.text('Из галереи'), findsOneWidget);
    await tester.tap(find.text('Написать'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Аванс за проект');
    await tester.tap(find.byTooltip('Сохранить комментарий'));
    await tester.pumpAndSettle();

    expect(controller.transactions.single.comment, 'Аванс за проект');
    expect(find.text('Аванс за проект'), findsNWidgets(2));

    await tester.tap(find.text('Исправить'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Аванс');
    await tester.tapAt(const Offset(400, 5));
    await tester.pumpAndSettle();
    expect(controller.transactions.single.comment, 'Аванс');
    await tester.pumpWidget(const SizedBox());
    // Lets the timers of storage finish.
    await tester.pump(const Duration(seconds: 30));
  });
}
