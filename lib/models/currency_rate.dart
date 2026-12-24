/// An official rate of the National Bank of the Kyrgyz Republic.
class CurrencyRate {
  final String code;

  /// Som for one unit of the currency.
  final double officialRate;

  /// The day the bank set this rate for.
  final DateTime date;

  const CurrencyRate({
    required this.code,
    required this.officialRate,
    required this.date,
  });

  /// The currencies shown in the app, in this order.
  static const Map<String, String> symbols = {
    'USD': '\$',
    'EUR': '€',
    'RUB': '₽',
    'KZT': '₸',
    'CNY': '¥',
  };

  String get symbol => symbols[code] ?? '';

  /// The bank publishes four digits, which matter for the cheap currencies.
  String get label =>
      '${officialRate.toStringAsFixed(officialRate < 10 ? 4 : 2)} сом'
          .replaceFirst('.', ',');

  Map<String, dynamic> toJson() => {
    'code': code,
    'rate': officialRate,
    'date': date.toIso8601String(),
  };

  static CurrencyRate? fromJson(Map<String, dynamic> json) {
    final rate = (json['rate'] as num?)?.toDouble();
    final date = DateTime.tryParse(json['date'] as String? ?? '');
    final code = json['code'] as String?;
    if (code == null || rate == null || rate <= 0 || date == null) return null;
    return CurrencyRate(code: code, officialRate: rate, date: date);
  }
}
