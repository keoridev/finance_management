import 'dart:convert';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/material.dart' show Color, Icons;
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../models/account.dart';
import '../models/money_left.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../state/appearance_settings.dart';
import '../state/debt_book.dart';
import '../utils/formatters.dart';
import '../widgets/split_bill_sheet.dart';
import 'mbank_parser_service.dart';
import 'merchant_memory_service.dart';
import 'phrase_parser.dart';
import 'smart_categories.dart';
import 'storage_service.dart';
import 'subscription_finder.dart';
import 'widget_launch_service.dart';

/// What is needed to write a phrase down while the app itself is closed: the
/// accounts and the categories, but not the balances or the records. The
/// result goes to the same queue as the payments of the banks.
class QuickBook {
  final List<Account> accounts;
  final List<TransactionCategory> categories;

  const QuickBook({required this.accounts, required this.categories});

  /// Read anew every time: the app may have changed them meanwhile.
  static Future<QuickBook> open() async {
    // Without the window of the app nobody else loads the names of the months.
    await initializeDateFormatting('ru_RU');
    await (await SharedPreferences.getInstance()).reload();
    MerchantMemoryService.reset();
    await MerchantMemoryService.init();
    await AppearanceSettings.instance.load();
    final (accounts, categories) = await StorageService.loadForQuickEntry();
    return QuickBook(
      accounts: accounts,
      categories: categories.isEmpty ? TransactionCategory.defaultCategories : categories,
    );
  }

  List<PhraseEntry> read(String text, {DateTime? now}) =>
      PhraseParser.parse(text, accounts: accounts, now: now ?? DateTime.now());

  /// The records for the queue. [chosen] are the categories the person has
  /// picked by the title: the app will learn them.
  static List<Map<String, dynamic>> events(
    List<PhraseEntry> entries, {
    Map<String, String> chosen = const {},
    String said = '',
    DateTime? now,
  }) {
    final stamp = (now ?? DateTime.now()).microsecondsSinceEpoch.toRadixString(36);
    return [
      for (final (i, e) in entries.indexed)
        {
          'eventId': 'phrase_${stamp}_$i',
          'id': 'phrase_${stamp}_$i',
          'source': 'phrase',
          'title': e.title,
          'amount': e.amount,
          'type': e.type.name,
          'categoryId': chosen[e.title] ?? e.categoryId,
          'isChosen': chosen.containsKey(e.title),
          'accountId': ?e.accountId,
          'body': said,
          'timestamp': e.date.millisecondsSinceEpoch,
        },
    ];
  }

  /// «Такси, 200 сом», for a notification or for Siri.
  static String told(List<PhraseEntry> entries) => [
    for (final e in entries) '${tr(e.title)}, ${e.isIncome ? '+' : ''}${CurrencyFormatter.shown(e.amount)}',
  ].join('; ');

  /// What to say and to offer about a payment of a bank in the island and in the
  /// notification. The category is found by the same rules as when the app
  /// records it; without `category` the person has to be asked. Null when there
  /// is nothing to say.
  static Future<Map<String, dynamic>?> categoryOf(Map<String, dynamic> event) async {
    final book = await open();
    // From the settings, to see what the island is like.
    final isSample = event['source'] == 'sample';
    final parsed = isSample
        ? ParsedMBankNotification(
            amount: (event['amount'] as num).toDouble(),
            type: TransactionType.expense,
            title: event['merchant'] as String,
            categoryId: event['category'] as String? ?? _other,
            rawText: '',
            timestamp: DateTime.now(),
          )
        : MBankParserService.fromEvent(event);
    if (parsed == null || parsed.type != TransactionType.expense) return null;
    final title = parsed.title;
    final (left, own) = isSample ? (null, null) : await _leftAfter(event);
    // The app may have taken the payment already: then its limit has it.
    String? limitOf(String category) => parsed.currency != 'KGS'
        ? null
        : left?.limitOf(category, extra: category == own ? 0 : parsed.amount);

    final choices = book.choicesFor(title);
    final isKnown =
        parsed.categoryId != _other || !isSample && MerchantMemoryService.learnedCategory(title) != null;
    final category = isKnown ? choices.where((c) => c.id == parsed.categoryId).firstOrNull : null;
    final isPerson = MBankParserService.isToPerson(parsed);
    // Debts are kept in som.
    final isSom = parsed.currency == 'KGS';
    return {
      'title': tr(title),
      'shop': MerchantMemoryService.wordsOf(title).isEmpty ? '' : title,
      if (category != null) 'category': _told(category, limitOf(category.id)),
      'choices': [for (final c in choices) _told(c, limitOf(c.id))],
      'hint': ?left?.today,
      if (isSom && isPerson) 'debt': _debtOf(parsed),
      if (isSom && parsed.amount >= 10) 'splits': [for (final people in const [2, 3, 4, 5]) _splitOf(parsed, people)],
    };
  }

  /// What is left after all the payments that wait for the app, without the
  /// category of this one, and the category the app has given to it already.
  static Future<(MoneyLeft?, String?)> _leftAfter(Map<String, dynamic> event) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = MoneyLeft.decode(prefs.getString(MoneyLeft.storageKey));
    if (saved == null) return (null, null);
    // On the iPhone the queue is kept elsewhere and comes with the question.
    final raw = event['queue'] ?? jsonDecode(prefs.getString(WidgetLaunchService.pendingKey) ?? '[]');
    String idOf(Map<dynamic, dynamic> e) => '${e['eventId'] ?? e['id']}';
    final queue = [for (final e in raw as List) Map<String, dynamic>.from(e as Map)];
    if (!queue.any((e) => idOf(e) == idOf(event))) queue.add(event);

    final chosen = <String, String>{};
    final undone = <String>{};
    for (final e in queue) {
      if (e['source'] == 'category') chosen['${e['target']}'] = '${e['categoryId']}';
      if (e['source'] == 'undo') undone.add('${e['target']}');
    }
    final waiting = <WaitingPayment>[];
    for (final e in queue) {
      final id = idOf(e);
      if (undone.contains(id) || const {'category', 'undo', 'debt'}.contains(e['source'])) continue;
      final isPhrase = e['source'] == 'phrase';
      final parsed = isPhrase ? null : MBankParserService.fromEvent(e);
      if (!isPhrase && (parsed == null || parsed.isBalanceOnly || parsed.currency != 'KGS')) continue;
      final type = isPhrase ? '${e['type']}' : parsed!.type.name;
      if (type == TransactionType.transfer.name) continue;
      waiting.add((
        id: 'bank_$id',
        title: isPhrase ? '${e['title']}' : parsed!.title,
        category: id == idOf(event) ? '' : chosen[id] ?? (isPhrase ? '${e['categoryId']}' : parsed!.categoryId),
        amount: isPhrase ? (e['amount'] as num).toDouble() : parsed!.amount,
        isIncome: type == TransactionType.income.name,
        date: isPhrase
            ? DateTime.fromMillisecondsSinceEpoch((e['timestamp'] as num).toInt())
            : parsed!.timestamp,
      ));
    }
    return (
      saved.after(waiting, now: DateTime.now(), isSame: SubscriptionFinder.isSame),
      saved.seen['bank_${idOf(event)}'],
    );
  }

  /// Whom the money was lent to, when the bank did not say it.
  static String borrowerOf(String title, DateTime date) => MBankParserService.nameless.contains(title)
      ? tr('Перевод {0}', [AppDateFormatter.formatDayMonth(date)])
      : title;

  static Map<String, Object> _debtOf(ParsedMBankNotification p) {
    final sum = CurrencyFormatter.shown(p.amount);
    return {
      'id': 'debt',
      'people': 0,
      'name': tr('Это долг'),
      'part': '',
      'icon': Icons.handshake_outlined.codePoint,
      'told': MBankParserService.nameless.contains(p.title)
          ? tr('Вам вернут {0}', [sum])
          : tr('{0} вернёт {1}', [p.title, sum]),
      'detail': tr('В долгах до {0}', [AppDateFormatter.formatDayMonth(DebtBook.endOfMonth(p.timestamp))]),
    };
  }

  static Map<String, Object> _splitOf(ParsedMBankNotification p, int people) {
    final part = SplitBillSheet.partOf(p.amount, people);
    return {
      'id': 'split$people',
      'people': people,
      'name': tr(const {2: 'На двоих', 3: 'На троих', 4: 'На четверых', 5: 'На пятерых'}[people]!),
      'part': tr('по {0}', [CurrencyFormatter.shown(part)]),
      'icon': Icons.group_outlined.codePoint,
      'told': people == 2
          ? tr('Друг вернёт {0}', [CurrencyFormatter.shown(part)])
          : tr('Друзья вернут {0}', [CurrencyFormatter.shown(part * (people - 1))]),
      'detail': tr('Имена можно вписать в «Долгах»'),
    };
  }

  /// Bills that friends pay together.
  static const Set<String> _shared = {'cat_restaurants', 'cat_entertainment'};

  static const String _other = 'cat_other_expense';

  /// All the categories of expenses, the likely ones first.
  List<TransactionCategory> choicesFor(String title) {
    final chances = SmartCategories.chances(title);
    double weight(TransactionCategory c) {
      if (c.id == _other) return -1;
      final chance = chances[c.id] ?? 0;
      // What the name says, then what the person chooses more often.
      return (chance < 0.1 ? 0 : chance) + MerchantMemoryService.shopsIn(c.id) / 1000;
    }

    final all = [
      for (final (i, c) in categories.where((c) => c.type == TransactionType.expense).indexed) (c, weight(c), i),
    ]..sort((a, b) => a.$2 == b.$2 ? a.$3.compareTo(b.$3) : b.$2.compareTo(a.$2));
    return [for (final (c, _, _) in all) c];
  }

  /// The island is black whatever the theme: the icons have to be seen on it.
  static Map<String, Object> _told(TransactionCategory c, String? limit) {
    var color = c.color;
    while (color.computeLuminance() < 0.28) {
      color = Color.lerp(color, const Color(0xFFFFFFFF), 0.15)!;
    }
    return {
      'id': c.id,
      'name': c.name,
      'icon': c.icon.codePoint,
      'color': color.toARGB32(),
      if (_shared.contains(c.id)) 'isShared': true,
      'limit': ?limit,
    };
  }

  /// Remembers the choice made outside the app. The app learns it too, when it
  /// takes the choice out of the queue.
  static Future<void> learn(String shop, String category) async {
    await (await SharedPreferences.getInstance()).reload();
    MerchantMemoryService.reset();
    await MerchantMemoryService.init();
    await MerchantMemoryService.learnMerchant(shop, category);
  }

  /// The answer to the native side: the records and what to say about them.
  static Future<Map<String, String>> answer(String text, {DateTime? now}) async {
    final entries = (await open()).read(text, now: now);
    return {
      'events': jsonEncode(events(entries, said: text)),
      'told': entries.isEmpty ? tr('Не хватает суммы. Например: такси 200') : told(entries),
    };
  }
}
