import 'ky.dart';

/// The language of the app. Russian is the language of the source: a phrase
/// with no translation stays as it is.
enum AppLanguage {
  ru('Русский', 'ru_RU'),
  ky('Кыргызча', 'ky');

  final String label;

  /// For dates.
  final String locale;
  const AppLanguage(this.label, this.locale);

  /// Set by AppearanceSettings.
  static AppLanguage current = AppLanguage.ru;
}

final RegExp _slot = RegExp(r'\{(\d)\}');

/// Translates [text]; «{0}», «{1}» are replaced with [values]. A translation may
/// put them in another order.
String tr(String text, [List<Object?> values = const []]) {
  final phrase = AppLanguage.current == AppLanguage.ky ? kyrgyz[text] ?? text : text;
  if (values.isEmpty) return phrase;
  return phrase.replaceAllMapped(_slot, (m) => '${values[int.parse(m[1]!)]}');
}
