import 'dart:convert';
import 'dart:ui' show Color;
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../models/account.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../state/appearance_settings.dart';
import '../utils/formatters.dart';
import 'mbank_parser_service.dart';
import 'merchant_memory_service.dart';
import 'phrase_parser.dart';
import 'smart_categories.dart';
import 'storage_service.dart';

/// What is needed to write a phrase down while the app itself is closed: the
/// accounts and the categories, but not the balances or the records. The
/// result goes to the same queue as the payments of the banks.
class QuickBook {
  final List<Account> accounts;
  final List<TransactionCategory> categories;

  const QuickBook({required this.accounts, required this.categories});

  /// Read anew every time: the app may have changed them meanwhile.
  static Future<QuickBook> open() async {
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

  /// The category of a payment of a bank, for the island and the notification:
  /// found by the same rules as when the app records it. Without `category` the
  /// person has to be asked. Null when there is nothing to choose.
  static Future<Map<String, dynamic>?> categoryOf(Map<String, dynamic> event) async {
    final book = await open();
    // From the settings, to see what the question is like.
    final isSample = event['source'] == 'sample';
    final parsed = isSample ? null : MBankParserService.fromEvent(event);
    if (!isSample && parsed?.type != TransactionType.expense) return null;
    final title = parsed?.title ?? '${event['merchant']}';
    final choices = book.choicesFor(title);
    final isKnown =
        parsed != null &&
        (parsed.categoryId != _other || MerchantMemoryService.learnedCategory(title) != null);
    final category = isKnown ? choices.where((c) => c.id == parsed.categoryId).firstOrNull : null;
    return {
      'title': tr(title),
      'shop': MerchantMemoryService.wordsOf(title).isEmpty ? '' : title,
      if (category != null) 'category': _told(category),
      'choices': [for (final c in choices) _told(c)],
    };
  }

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
  static Map<String, Object> _told(TransactionCategory c) {
    var color = c.color;
    while (color.computeLuminance() < 0.28) {
      color = Color.lerp(color, const Color(0xFFFFFFFF), 0.15)!;
    }
    return {'id': c.id, 'name': c.name, 'icon': c.icon.codePoint, 'color': color.toARGB32()};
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
