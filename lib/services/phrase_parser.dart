import '../models/account.dart';
import '../models/bank.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import 'mbank_parser_service.dart';
import 'merchant_memory_service.dart';
import 'smart_categories.dart';

/// One record told in words: «такси 200».
class PhraseEntry {
  final String title;
  final double amount;
  final TransactionType type;
  final String categoryId;

  /// Null when no account is named.
  final String? accountId;
  final DateTime date;

  const PhraseEntry({
    required this.title,
    required this.amount,
    required this.type,
    required this.categoryId,
    required this.accountId,
    required this.date,
  });

  bool get isIncome => type == TransactionType.income;

  /// Cash taken from the card, which stays with the person.
  bool get isWithdrawal => type == TransactionType.transfer;
}

/// Understands «кофе 150», «вчера обед 350 с Optima», «зарплата 45 000»,
/// «такси 200, хлеб 35». Works on the phone, in Russian and in Kyrgyz.
abstract final class PhraseParser {
  static const String _end = r'(?![\p{L}\d])';
  static const String _start = r'(?<![\p{L}\d:.,])';

  static RegExp _words(String pattern) =>
      RegExp('$_start(?:$pattern)$_end', unicode: true, caseSensitive: false);

  static final RegExp _number = RegExp(
    '(?<![\\p{L}\\d:.,])([+\\-−–])?\\s*(\\d{1,3}(?: \\d{3})+|\\d+)(?:[.,](\\d{1,2}))?(?![\\d:])'
    '\\s*(?:(тыс[а-я]*|миң|к|k|млн|миллион[а-я]*)$_end\\.?)?'
    '\\s*(?:(сом[а-я]*|som|kgs)$_end)?',
    unicode: true,
    caseSensitive: false,
  );

  /// «2 шт», «3 кг»: how many, not how much money.
  static final RegExp _quantity = RegExp(
    '^\\s*(?:шт[а-я]*|кг|кило[а-я]*|г|гр|л|литр[а-я]*|порци[а-я]*|пачк[а-я]*|%|процент[а-я]*|дн[а-я]*|час[а-я]*|даана|литр)$_end',
    unicode: true,
    caseSensitive: false,
  );

  static final _yesterday = _words('вчера|кечээ');
  static final _beforeYesterday = _words('позавчера|мурда күнү|мурдагы күнү');
  static final _today = _words('сегодня|бүгүн');
  static final _salary = _words('зарплат[а-я]*|аванс[а-я]*|айлык|маяна');
  static final _income = _words(
    'получил[а-я]*|получен[а-я]*|доход[а-я]*|приш[её]л|пришл[а-я]*|верну(?:л|ли|ла)|преми[а-я]*|'
    'стипенди[а-я]*|пенси[а-я]*|продал[а-я]*|подарили|кешбэк|кэшбэк|алдым|киреше|түштү|сыйлык',
  );
  static final _cash = _words('наличны[а-я]*|наличк[а-я]*|налом|нал|накталай');
  static final _withdrew = _words('снял[аи]?|снятие|снято|обналичил[аи]?|банкомат[а-я]*');
  static final _putIn = _words('пополнил[аи]?|пополнение|положил[аи]?|вн[её]с(?:ла|ли)?|оплатил[аи]?|салдым');
  static final _filler = _words(
    'потратил[а-я]*|купил[а-я]*|заплатил[а-я]*|оплатил[а-я]*|отдал[а-я]*|расход|получил[а-я]*|запиши|добавь|'
    'карт[а-я]*|сч[её]т[а-я]*|сом[а-я]*|сатып алдым|төлөдүм|сарптадым|жазып кой',
  );
  static final _edge = RegExp(
    r'^(?:(?:за|на|с|со|из|в|во|по|и|для)\s+)+|(?:\s+(?:за|на|с|со|из|в|во|по|и|для|от))+$',
    caseSensitive: false,
  );

  static List<PhraseEntry> parse(String text, {required List<Account> accounts, required DateTime now}) {
    final clean = text.replaceAll(RegExp(r'[\u00A0\u202F\t]'), ' ').trim();
    return [
      for (final part in _split(clean)) ?_parseOne(part, accounts, now),
    ];
  }

  /// Every part has a sum: «обед, кофе 350» is one record.
  static List<String> _split(String text) {
    final parts = <String>[];
    var pending = '';
    for (final piece in text.split(RegExp(r'[;\n]|,(?!\d)|,(?=\d{3,}(?!\d))'))) {
      pending = pending.isEmpty ? piece : '$pending, ${piece.trim()}';
      final withDigits = _digits(pending);
      if (_amounts(withDigits).isEmpty) continue;
      parts.addAll(_splitSpoken(withDigits));
      pending = '';
    }
    // Words after the last sum belong to it: «такси 200, домой».
    if (pending.trim().isNotEmpty && parts.isNotEmpty) parts.last = '${parts.last}, ${pending.trim()}';
    return parts;
  }

  /// Nobody says commas: «такси 200 обед 350».
  static List<String> _splitSpoken(String text) {
    final sums = _amounts(text);
    if (sums.length < 2) return [text];
    final parts = <String>[];
    var from = 0;
    for (final sum in sums) {
      final words = text.substring(from, sum.start).replaceAll(_filler, '');
      if (!RegExp(r'\p{L}{2}', unicode: true).hasMatch(words)) return [text];
      parts.add(text.substring(from, sum.end));
      from = sum.end;
    }
    parts.last += text.substring(from);
    return parts;
  }

  static List<RegExpMatch> _amounts(String text) => [
    for (final m in _number.allMatches(text))
      if (_valueOf(m) > 0 && (_hasUnit(m) || !_quantity.hasMatch(text.substring(m.end)))) m,
  ];

  static bool _hasUnit(RegExpMatch m) => m[4] != null || m[5] != null;

  static double _valueOf(RegExpMatch m) {
    final number = double.parse('${m[2]!.replaceAll(' ', '')}.${m[3] ?? '0'}');
    return switch (m[4]?.toLowerCase()) {
      null => number,
      final unit when unit.startsWith('м') && unit != 'миң' => number * 1000000,
      _ => number * 1000,
    };
  }

  static PhraseEntry? _parseOne(String text, List<Account> accounts, DateTime now) {
    final sums = _amounts(text);
    if (sums.isEmpty) return null;
    final main = sums.where(_hasUnit).firstOrNull ?? sums.where((m) => m[1] != null).firstOrNull ?? sums.last;
    var amount = _valueOf(main);
    var end = main.end;
    // «2 тысячи 300»
    if (main[4] != null) {
      final tail = sums.where((m) => m.start >= main.end && text.substring(main.end, m.start).trim().isEmpty);
      if (tail.firstOrNull case final rest? when _valueOf(rest) < 1000 && rest[1] == null) {
        amount += _valueOf(rest);
        end = rest.end;
      }
    }
    if (amount > 100000000) return null;

    var words = '${text.substring(0, main.start)} ${text.substring(end)}';
    var date = now;
    for (final (pattern, days) in [(_beforeYesterday, 2), (_yesterday, 1), (_today, 0)]) {
      if (!pattern.hasMatch(words)) continue;
      words = words.replaceAll(pattern, ' ');
      date = DateTime(now.year, now.month, now.day - days, now.hour, now.minute);
    }

    // «Снял 5000 в банкомате», but not «снял квартиру 15000».
    if (_withdrew.hasMatch(words) && !_putIn.hasMatch(words)) {
      final cards = [for (final a in accounts) if (a.type != AccountType.cash) a];
      final (cardId, rest) = _account(words, cards);
      final isNamed = _cash.hasMatch(rest) || _words('банкомат[а-я]*').hasMatch(rest);
      final other = _title(rest.replaceAll(_withdrew, ' ').replaceAll(_cash, ' ').replaceAll(_income, ' '));
      if (cards.isNotEmpty && (isNamed || other.isEmpty)) {
        return PhraseEntry(
          title: MBankParserService.withdrawalTitle,
          amount: (amount * 100).round() / 100,
          type: TransactionType.transfer,
          categoryId: TransactionCategory.transfer.id,
          accountId: cardId ?? cards.first.id,
          date: date,
        );
      }
    }

    // «Зарплатная» is the name of a card, not an income.
    final (accountId, rest) = _account(words, accounts);
    final isSalary = _salary.hasMatch(rest);
    final isIncome = isSalary || _isPlus(main[1]) || (main[1] == null && _income.hasMatch(rest));
    final named = _title(rest);
    return PhraseEntry(
      title: named.isEmpty ? (isIncome ? 'Доход' : 'Расход') : named,
      amount: (amount * 100).round() / 100,
      type: isIncome ? TransactionType.income : TransactionType.expense,
      categoryId: isIncome
          ? MerchantMemoryService.learnedCategory(named, isIncome: true) ??
                (isSalary ? 'cat_salary' : 'cat_other_income')
          : _expense(named),
      accountId: accountId,
      date: date,
    );
  }

  static bool _isPlus(String? sign) => sign == '+';

  static String _expense(String title) =>
      MerchantMemoryService.learnedCategory(title) ??
      MerchantMemoryService.categoryOfWord(title) ??
      MerchantMemoryService.guessCategory(title) ??
      SmartCategories.guess(title) ??
      'cat_other_expense';

  /// The account named in the words, and the words without it.
  static (String?, String) _account(String words, List<Account> accounts) {
    for (final a in accounts) {
      final aliases = [a.name, for (final b in Bank.all) if (b == Bank.of(a.bankName)) ...b.aliases];
      for (final alias in aliases) {
        if (alias.trim().length < 3) continue;
        // «с оптимы», «на зарплатную»
        final stem = alias.trim().replaceFirst(RegExp(r'(?<=[а-я]{4})(?:а|я|ая|й|ый|ий|о)$'), '');
        final pattern = _words('${RegExp.escape(stem)}[а-я]{0,3}');
        if (pattern.hasMatch(words)) return (a.id, words.replaceAll(pattern, ' '));
      }
    }
    if (_cash.hasMatch(words)) {
      final cash = accounts.where((a) => a.type == AccountType.cash).firstOrNull;
      if (cash != null) return (cash.id, words.replaceAll(_cash, ' '));
    }
    return (null, words);
  }

  static String _title(String words) {
    var title = words.replaceAll(_filler, ' ').replaceAll(RegExp(r'\s+'), ' ').replaceAll(' ,', ',');
    title = title.replaceAll(RegExp(r'^[\s,.:\-–—]+|[\s,.:\-–—]+$'), '');
    title = title.replaceAll(_edge, '').trim();
    return title.isEmpty ? '' : title[0].toUpperCase() + title.substring(1);
  }

  // Numbers in words. The recognizer of speech writes most of them in digits.

  static const Map<String, int> _values = {
    'один': 1, 'одна': 1, 'два': 2, 'две': 2, 'три': 3, 'четыре': 4, 'пять': 5, 'шесть': 6, 'семь': 7,
    'восемь': 8, 'девять': 9, 'десять': 10, 'одиннадцать': 11, 'двенадцать': 12, 'тринадцать': 13,
    'четырнадцать': 14, 'пятнадцать': 15, 'шестнадцать': 16, 'семнадцать': 17, 'восемнадцать': 18,
    'девятнадцать': 19, 'двадцать': 20, 'тридцать': 30, 'сорок': 40, 'пятьдесят': 50, 'шестьдесят': 60,
    'семьдесят': 70, 'восемьдесят': 80, 'девяносто': 90, 'сто': 100, 'двести': 200, 'триста': 300,
    'четыреста': 400, 'пятьсот': 500, 'шестьсот': 600, 'семьсот': 700, 'восемьсот': 800, 'девятьсот': 900,
    'бир': 1, 'эки': 2, 'үч': 3, 'төрт': 4, 'беш': 5, 'алты': 6, 'жети': 7, 'сегиз': 8, 'тогуз': 9, 'он': 10,
    'жыйырма': 20, 'отуз': 30, 'кырк': 40, 'элүү': 50, 'алтымыш': 60, 'жетимиш': 70, 'сексен': 80, 'токсон': 90,
  };
  static const Set<String> _thousand = {'тысяча', 'тысячи', 'тысяч', 'тысячу', 'миң'};

  static String _digits(String text) {
    if (RegExp(r'\d').hasMatch(text)) return text;
    final result = <String>[];
    var total = 0, group = 0;
    var isOpen = false;
    void close() {
      if (isOpen) result.add('${total + group}');
      total = group = 0;
      isOpen = false;
    }

    for (final word in text.replaceAll(RegExp('полторы тысячи', caseSensitive: false), 'тысяча пятьсот').split(' ')) {
      final lower = word.toLowerCase();
      if (_values[lower] case final value?) {
        group += value;
        isOpen = true;
      } else if (lower == 'жүз') {
        group = (group % 100 == 0 ? 1 : group % 100) * 100;
        isOpen = true;
      } else if (_thousand.contains(lower)) {
        total += (group == 0 ? 1 : group) * 1000;
        group = 0;
        isOpen = true;
      } else {
        close();
        result.add(word);
      }
    }
    close();
    return result.join(' ');
  }
}
