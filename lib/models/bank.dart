/// A bank whose app and messages are read. The names are the same as in
/// BankPatternConfig.kt, which recognises the bank on the Android side.
class Bank {
  final String name;

  /// How the bank is called in messages and in accounts added by hand.
  final List<String> aliases;

  const Bank._(this.name, this.aliases);

  static const List<Bank> all = [
    Bank._('MBank', ['mbank', 'мбанк']),
    Bank._('Bakai', ['bakai', 'бакай']),
    Bank._('Simbank', ['simbank', 'симбанк', 'doscredo', 'дос-кредо', 'доскредо']),
    Bank._('Optima', ['optima', 'оптима']),
    Bank._('Demir Bank', ['demir', 'демир']),
    Bank._('Eldik Bank', ['eldik', 'элдик', 'rsk', 'рск']),
    Bank._('Айыл Банк', ['айыл', 'ayil', 'aiyl']),
    Bank._('KICB', ['kicb']),
    Bank._('Компаньон', ['компаньон', 'kompanion']),
    Bank._('FINCA', ['finca', 'финка']),
    Bank._('Керемет Банк', ['керемет', 'keremet']),
    Bank._('Halyk', ['halyk', 'халык']),
    Bank._('О!Деньги', ['о!деньги', 'о! деньги', 'o! деньги', 'o!деньги', 'o!dengi']),
    Bank._('MegaPay', ['megapay', 'мегапей']),
  ];

  /// The bank named in [text], or null.
  static Bank? of(String? text) {
    if (text == null) return null;
    final lower = text.toLowerCase();
    for (final bank in all) {
      if (bank.aliases.any((alias) => _startsAWord(lower, alias))) return bank;
    }
    return null;
  }

  static final RegExp _letter = RegExp('[a-zа-яё0-9]');

  static bool _startsAWord(String text, String word) {
    for (var at = text.indexOf(word); at >= 0; at = text.indexOf(word, at + 1)) {
      if (at == 0 || !_letter.hasMatch(text[at - 1])) return true;
    }
    return false;
  }
}
