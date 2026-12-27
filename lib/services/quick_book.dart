import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../models/account.dart';
import '../models/transaction_category.dart';
import '../state/appearance_settings.dart';
import '../utils/formatters.dart';
import 'merchant_memory_service.dart';
import 'phrase_parser.dart';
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

  /// The answer to the native side: the records and what to say about them.
  static Future<Map<String, String>> answer(String text, {DateTime? now}) async {
    final entries = (await open()).read(text, now: now);
    return {
      'events': jsonEncode(events(entries, said: text)),
      'told': entries.isEmpty ? tr('Не хватает суммы. Например: такси 200') : told(entries),
    };
  }
}
