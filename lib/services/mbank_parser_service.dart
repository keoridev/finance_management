import '../models/bank.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import 'merchant_memory_service.dart';
import 'smart_categories.dart';

class ParsedMBankNotification {
  final double amount;

  /// A transfer when cash was taken from an ATM: the money is still there.
  final TransactionType type;
  final String title;
  final String categoryId;
  final double? balanceAfter;
  final String? cardLastDigits;
  final String rawText;
  final DateTime timestamp;
  final bool isSalary;
  final bool isBalanceOnly;

  /// «KGS», or the currency of the payment, e.g. «USD».
  final String currency;

  /// The bank named in the text, or null.
  final Bank? bank;

  const ParsedMBankNotification({
    required this.amount,
    required this.type,
    required this.title,
    required this.categoryId,
    this.balanceAfter,
    this.cardLastDigits,
    required this.rawText,
    required this.timestamp,
    this.isSalary = false,
    this.isBalanceOnly = false,
    this.currency = 'KGS',
    this.bank,
  });

  ParsedMBankNotification copyWith({
    double? amount,
    DateTime? timestamp,
    String? currency,
  }) {
    return ParsedMBankNotification(
      amount: amount ?? this.amount,
      type: type,
      title: title,
      categoryId: categoryId,
      balanceAfter: balanceAfter,
      cardLastDigits: cardLastDigits,
      rawText: rawText,
      timestamp: timestamp ?? this.timestamp,
      isSalary: isSalary,
      isBalanceOnly: isBalanceOnly,
      currency: currency ?? this.currency,
      bank: bank,
    );
  }
}

/// A sum with its currency and place in the text.
class _Sum {
  final double amount;
  final String currency;
  final int sign;
  final int start;

  /// The words before the sum, up to the previous sum or sentence.
  final String label;

  const _Sum(this.amount, this.currency, this.sign, this.start, this.label);
}

/// Turns messages and receipts of the banks into transactions. The Android
/// side (BankPatternConfig.kt) applies the same rules to live messages; this
/// one reads pasted texts and names the shop and the category.
class MBankParserService {
  static final RegExp _cardDigits = RegExp(
    r'(?:[*•·]\s?|\.{2,}\s?|карт[аы]\s+|karta\s+)(\d{4})(?!\d)',
    caseSensitive: false,
  );
  static final RegExp _spaces = RegExp('[\u00A0\u202F\u2007\u2009\u200A\t]');
  static final RegExp _phone = RegExp(
    r'\+?\s?996[\s\-()]*\d{3}[\s\-()]*\d{2,3}[\s\-]*\d{2,3}[\s\-]*\d{0,2}(?!\d)',
  );
  static final RegExp _sum = RegExp(
    r'(?<![\d*•.,:])([+\-−–]?)\s?'
    r'(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?(?!\d)|\d{1,3}(?: \d{3})+(?:[.,]\d{1,2})?(?!\d)|\d+(?:[.,]\d{1,2})?(?!\d))'
    r'\s*(сом(?:ов|а|дон)?|kgs|som|⃀|usd|\$|eur|€|rub|руб(?:лей|ля|\.)?|₽|kzt|тенге|₸|[сc])(?![a-zа-яё])',
    caseSensitive: false,
  );
  static final RegExp _labelBreak = RegExp(
    r'[;\n•]|[.!?](?=\s)|\d\s*(?:сом|kgs|⃀|[сc])(?![a-zа-яё])',
  );
  static final RegExp _balance = RegExp(
    // «Пополнение баланса MegaCom 200 сом» is a payment.
    r'(?<!пополнени[ея] )баланс|остаток|доступно|калдык|жеткиликтүү|balans|ostatok|dostupno',
  );
  static final RegExp _notTheSum = RegExp('комисси|кэшбэк|кешбэк|cashback|бонус|лимит|курс');
  static final RegExp _income = RegExp(
    r'зарплат|заработн\S* плат|(?:^|\s)з/п|salary|аванс|avans|вам перев|перевод от |перевели вам|входящ|возврат|vozvrat|'
    'поступил|поступлен|perevod ot|postupil|түштү|(?<![а-яё])приход(?![а-яё])|(?:вам|к вам) приш|пришл[иоа] |вам отправ|отправил[аи]? вам|'
    'вы получили|получен[оы]?(?![а-яё])|возвращ[её]н|на ваш[уае]? (?:карт|сч[её]т|кошел)|'
    'зачислен[а-я]* (?:вам|на (?:карт|сч[её]т)(?![а-я]* получател))|credited|you received|you.ve received|refund|sent you',
  );

  /// Simbank tells that money came by a sum and the name of the sender: «🤑 5 с».
  static final RegExp _came = RegExp(r'^\s*(?:🤑|💰|📥|➕)', unicode: true);
  static final RegExp _expense = RegExp(
    'оплат|покупк|списан|снятие|снят[оаы]|выдач[аи] наличн|выдан[оы]? наличн|перевод клиент|перевод на |перевод отправлен|вы перевели|'
    'пополнен[а-я]* (?:баланса|телефон|мобильн|номер|о!|megacom|мегаком|beeline|билайн)|'
    'oplat|pokupk|spisan|төлөм|debited|charged|зачислен[а-я]* (?:на сч[её]т |на карту )?получател',
  );
  static final RegExp _topUp = RegExp('пополнен|зачислен|начислен|внесен|popoln|zachisl|толукталды|которулган');
  static final RegExp _salary = RegExp(r'зарплат|заработн\S* плат|(?:^|\s)з/п|salary|аванс|avans');
  static final RegExp _transfer = RegExp('перевод|перевел|перевёл|perevod');

  static final RegExp _withdrawal = RegExp(
    r'снятие (?:наличн|средств|денег|в банкомат|в atm|через банкомат)|выдач[аи] наличн|выдан[оы]? наличн|'
    r'снят[оаы] [^.\n]{0,40}(?:наличн|банкомат|(?<![a-z])atm(?![a-z]))|cash withdrawal|withdrawal|snyatie|'
    r'накталай (?:алуу|алынды|берилди)|банкоматтан',
  );
  static final RegExp _atm = RegExp(r'снятие|банкомат|(?<![a-z])atm(?![a-z])');
  static final RegExp _paidAtAtm = RegExp(
    'оплат|покупк|пополнен|внесен|зачислен|перевод|комисси[яи] за |oplat|popoln|төлөм|толукта',
  );
  static final RegExp _isFee = RegExp(r'^[^а-яa-z]*(?:списан\S* |удержан\S* )?комисси');

  /// Whether cash was taken from an ATM or a desk of the bank. Things paid at
  /// an ATM and the fee for it are expenses.
  static bool isCashWithdrawal(String text) {
    final lower = text.replaceAll(_spaces, ' ').toLowerCase();
    if (_isFee.hasMatch(lower)) return false;
    return _withdrawal.hasMatch(lower) || _atm.hasMatch(lower) && !_paidAtAtm.hasMatch(lower);
  }

  static const String withdrawalTitle = 'Снятие наличных';

  /// Texts of our own notifications, which must never be imported back.
  static const List<String> _ownNotificationMarkers = [
    'Баланс автоматически обновлен',
    'Записан быстрый расход',
    'Синхронизация MBank',
  ];

  /// The bank an event came from. Null means that it is not known, e.g. for a
  /// payment reported by Google Wallet.
  static Bank? detectBank(Map<String, dynamic> event) =>
      Bank.of(event['bank'] as String?) ??
      Bank.of(event['title'] as String?) ??
      Bank.of((event['packageName'] as String?)?.replaceAll('.', ' '));

  /// Converts an event captured by the Android services (push, SMS, bank screen
  /// or the floating quick-entry sheet) into a transaction.
  static ParsedMBankNotification? fromEvent(Map<String, dynamic> event) {
    final title = event['title'] as String? ?? '';
    final body = event['body'] as String? ?? '';
    final text = '$title $body'.trim();
    if (_ownNotificationMarkers.any(text.contains)) return null;

    final timestampMs = (event['timestamp'] as num?)?.toInt() ?? 0;
    final timestamp = timestampMs > 0
        ? DateTime.fromMillisecondsSinceEpoch(timestampMs)
        : DateTime.now();
    final amount = (event['amount'] as num?)?.toDouble() ?? 0.0;

    // The user typed the amount and picked the category: nothing to parse.
    if (event['source'] == 'quick_sheet') {
      if (amount <= 0) return null;
      return ParsedMBankNotification(
        amount: amount,
        type: TransactionType.expense,
        title: title.isNotEmpty ? title : 'Расход',
        categoryId: event['categoryId'] as String? ?? 'cat_other_expense',
        rawText: text,
        timestamp: timestamp,
      );
    }

    // Queued before the app was updated: only the text can be trusted.
    if (!event.containsKey('source') || amount <= 0) {
      return parse(text)?.copyWith(timestamp: timestamp);
    }

    return _describe(
      text: body,
      amount: amount,
      currency: event['currency'] as String? ?? 'KGS',
      isIncome: event['isIncome'] == true,
      merchant: event['merchant'] as String?,
      balanceAfter: (event['balanceAfter'] as num?)?.toDouble(),
      cardDigits: event['cardDigits'] as String?,
      bank: detectBank(event),
      timestamp: timestamp,
    );
  }

  /// Reads the text of a push, an SMS or a receipt.
  static ParsedMBankNotification? parse(String text) {
    final clean = _clean(text);
    final sums = _sumsIn(clean);
    final card = _cardDigits.firstMatch(clean)?.group(1);
    final balance = sums
        .where((s) => s.currency == 'KGS' && _balance.hasMatch(s.label))
        .firstOrNull
        ?.amount;
    final payments = sums.where(
      (s) => s.amount > 0 && !_balance.hasMatch(s.label) && !_notTheSum.hasMatch(s.label),
    );
    final payment = payments.where((s) => s.currency == 'KGS').firstOrNull ?? payments.firstOrNull;

    if (payment == null) {
      if (balance == null) return null;
      return ParsedMBankNotification(
        amount: 0,
        type: TransactionType.income,
        title: 'Баланс',
        categoryId: 'cat_other_income',
        balanceAfter: balance,
        cardLastDigits: card,
        rawText: text,
        timestamp: DateTime.now(),
        isBalanceOnly: true,
        bank: Bank.of(text),
      );
    }

    return _describe(
      text: text,
      amount: payment.amount,
      currency: payment.currency,
      isIncome: _isIncome(clean, payment),
      balanceAfter: balance,
      cardDigits: card,
      bank: Bank.of(text),
      timestamp: DateTime.now(),
    );
  }

  /// Same length as [text], so that the positions stay valid.
  static String _clean(String text) => text
      .replaceAll(_spaces, ' ')
      .replaceAllMapped(_phone, (m) => ' ' * m.group(0)!.length);

  static List<_Sum> _sumsIn(String clean) {
    return _sum.allMatches(clean).map((match) {
      final before = clean.substring(0, match.start).toLowerCase();
      final breaks = _labelBreak.allMatches(before);
      final sign = match.group(1)!;
      return _Sum(
        _number(match.group(2)!),
        _currencyCode(match.group(3)!),
        sign.isEmpty ? 0 : (sign == '+' ? 1 : -1),
        match.start,
        breaks.isEmpty ? before : before.substring(breaks.last.end),
      );
    }).toList();
  }

  static double _number(String raw) {
    final isEnglish = RegExp(r'^\d{1,3}(?:,\d{3})+(?:\.\d+)?$').hasMatch(raw);
    return double.parse(
      isEnglish ? raw.replaceAll(',', '') : raw.replaceAll(' ', '').replaceAll(',', '.'),
    );
  }

  static String _currencyCode(String raw) {
    final lower = raw.toLowerCase();
    if (lower == 'usd' || lower == r'$') return 'USD';
    if (lower == 'eur' || lower == '€') return 'EUR';
    if (lower.startsWith('ru') || lower.startsWith('ру') || lower == '₽') return 'RUB';
    if (lower == 'kzt' || lower == 'тенге' || lower == '₸') return 'KZT';
    return 'KGS';
  }

  static bool _isIncome(String clean, _Sum sum) {
    final lower = clean.toLowerCase();
    if (_income.hasMatch(lower) || _came.hasMatch(clean)) return true;
    if (sum.sign != 0) return sum.sign > 0;
    return !_expense.hasMatch(lower) && _topUp.hasMatch(lower);
  }

  static ParsedMBankNotification _describe({
    required String text,
    required double amount,
    required String currency,
    required bool isIncome,
    required DateTime timestamp,
    String? merchant,
    double? balanceAfter,
    String? cardDigits,
    Bank? bank,
  }) {
    final lower = text.toLowerCase();
    final isSalary = isIncome && _salary.hasMatch(lower);
    final isTransfer = _transfer.hasMatch(lower);
    if (!isIncome && isCashWithdrawal('$text ${merchant ?? ''}')) {
      return ParsedMBankNotification(
        amount: amount,
        type: TransactionType.transfer,
        title: withdrawalTitle,
        categoryId: TransactionCategory.transfer.id,
        balanceAfter: balanceAfter,
        cardLastDigits: cardDigits,
        rawText: text,
        timestamp: timestamp,
        currency: currency,
        bank: bank,
      );
    }
    final name = merchant ?? (isIncome ? _senderIn(text) : _merchantIn(text));

    final String title;
    final String categoryId;
    if (isIncome) {
      title = isSalary
          ? 'Зарплата'
          : name != null
          ? (merchant == null || isTransfer ? 'Перевод: $name' : name)
          : (isTransfer ? 'Входящий перевод' : 'Поступление');
      categoryId = isSalary
          ? 'cat_salary'
          : MerchantMemoryService.learnedCategory(title, isIncome: true) ?? 'cat_other_income';
    } else {
      title = name ?? (isTransfer ? 'Исходящий перевод' : 'Платёж');
      categoryId = _expenseCategory(name, text) ?? 'cat_other_expense';
    }

    return ParsedMBankNotification(
      amount: amount,
      type: isIncome ? TransactionType.income : TransactionType.expense,
      title: title,
      categoryId: categoryId,
      balanceAfter: balanceAfter,
      cardLastDigits: cardDigits,
      rawText: text,
      timestamp: timestamp,
      isSalary: isSalary,
      currency: currency,
      bank: bank,
    );
  }

  /// Whether money went to a person and not to a shop.
  static bool isToPerson(ParsedMBankNotification payment) =>
      payment.type == TransactionType.expense &&
      (_person.hasMatch(payment.title) || _transfer.hasMatch('${payment.title} ${payment.rawText}'.toLowerCase()));

  /// The bank named nobody.
  static const Set<String> nameless = {'Входящий перевод', 'Исходящий перевод', 'Поступление', 'Платёж'};

  /// «Айбек Б.»
  static final RegExp _person = RegExp(r'^[А-ЯЁA-Z][а-яёa-z]+(?: [А-ЯЁA-Z][а-яёa-z]+)? [А-ЯЁA-Z]\.?(?: ?[А-ЯЁA-Z]\.?)?$');

  /// The four last digits of the card named in [text].
  static String? cardIn(String text) => _cardDigits.firstMatch(_clean(text))?.group(1);

  static String? _expenseCategory(String? name, String text) {
    if (name == null) return MerchantMemoryService.guessCategory(text);
    // A person may be called like a shop: «Азия К.»
    if (_person.hasMatch(name)) return MerchantMemoryService.learnedCategory(name);
    // The rest of the text helps: «Пополнение баланса MegaCom, терминал 12».
    // But not for transfers, where it is written by people.
    return MerchantMemoryService.guessCategory(name) ??
        (_transfer.hasMatch(text.toLowerCase())
            ? null
            : MerchantMemoryService.guessCategory(text) ?? SmartCategories.guess(name));
  }

  static const String _name = r"""[A-Za-zА-Яа-яЁёҮүӨөҢң0-9][A-Za-zА-Яа-яЁёҮүӨөҢң0-9 "'«»&!\-#]{1,40}?""";

  static final List<RegExp> _merchantPatterns = [
    RegExp('(?:получатель|кому|торговая точка|магазин|место|точка|терминал):\\s*($_name)(?=\\s*(?:[.,;:\\n]|\$))', caseSensitive: false),
    RegExp('(?<![A-Za-zА-Яа-яЁё0-9])(?:в|at|v)\\s+($_name)(?=\\s*(?:[.,;:\\n]|баланс|остаток|доступно|dostupno|карта|на сумму|\$))', caseSensitive: false),
    // «Оплата: Фаиза 650 сом», «Перевод Айбек Б. 500 сом»
    RegExp('(?:оплата|покупка|списание|перевод(?: клиенту)?|чек|квитанция|oplata|pokupka):?\\s+($_name\\.?)(?=\\s*[−–\\-]?\\s*\\d)', caseSensitive: false),
  ];

  static final RegExp _sender = RegExp('(?:^|\\s)(?:от|ot)\\s+($_name\\.?)(?=\\s*(?:[.,;:\\n\\d]|на сумму|\$))', caseSensitive: false);

  /// «Мамбеткулов О.А.» or «Айбек Б.» on a line or in a sentence of its own.
  static final RegExp _nameOnly = RegExp(
    r'(?:^|\n|\. )\s*([А-ЯЁҮӨҢ][а-яёүөң]+(?: [А-ЯЁҮӨҢ][а-яёүөң]+)?(?: [А-ЯЁҮӨҢ]\.){1,2}|[А-ЯЁҮӨҢ][а-яёүөң]+ [А-ЯЁҮӨҢ]\.[А-ЯЁҮӨҢ]\.?)(?=\s|$|[,;])',
  );

  static String? _senderIn(String text) {
    final clean = _clean(text);
    return _valid(_sender.firstMatch(clean)?.group(1)) ?? _valid(_nameOnly.firstMatch(clean)?.group(1));
  }

  static String? _merchantIn(String text) {
    final clean = _clean(text);
    for (final pattern in _merchantPatterns) {
      for (final match in pattern.allMatches(clean)) {
        final name = _valid(match.group(1));
        if (name != null) return name;
      }
    }
    // «Оплата 125 с. Баланс 469 с. Кафе Фаиза»
    for (final part in clean.split(RegExp(r'[,;\n]+|\.(?=\s|$)'))) {
      if (_sum.hasMatch('$part ')) continue;
      final name = _valid(part);
      if (name != null) return name;
    }
    return null;
  }

  /// Words that messages consist of, apart from the name of the shop.
  static final RegExp _service = RegExp(
    '^(?:покупк|оплат|плат[её]ж|перевод|клиент|списан|баланс|остаток|доступно|карт|karta|чек|квитанц|успешно|'
    'выполнен|провед|на сумму|на сч[её]т|на карт|спасибо|дата|время|код|комисси|кэшбэк|кешбэк|google (?:pay|wallet)|'
    'visa|mastercard|elcart|элкарт|төлөм|калдык|сом|kgs|терминал|пополнен|номер|qr)',
  );

  static String? _valid(String? raw) {
    if (raw == null) return null;
    final name = raw
        .replaceAll(RegExp(r'\s*[*•]\s*\d{4}'), '')
        .replaceAll(RegExp(r"""^[\s"'«:\-#]+|[\s"'»:\-#]+$"""), '')
        .trim();
    final letters = RegExp('[A-Za-zА-Яа-яЁёҮүӨөҢң]').allMatches(name).length;
    if (letters < 2 || name.length > 40) return null;
    final lower = name.toLowerCase();
    if (_service.hasMatch(lower) || Bank.of(lower) != null) return null;
    return name;
  }
}
