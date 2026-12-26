import 'package:intl/intl.dart';

class CurrencyFormatter {
  CurrencyFormatter._();

  static const String defaultCurrency = 'сом';

  static final NumberFormat _formatter = NumberFormat.currency(
    locale: 'ru_RU',
    symbol: defaultCurrency,
    decimalDigits: 0,
  );

  static final NumberFormat _decimalFormatter = NumberFormat.currency(
    locale: 'ru_RU',
    symbol: defaultCurrency,
    decimalDigits: 2,
  );

  /// Set by AppearanceSettings.
  static bool showTyiyn = true;

  /// The person has hidden the sums on the main screen from others.
  static bool isHidden = false;

  /// A sum on the screen that can be hidden with the eye.
  static String shown(double amount, {bool showSign = false, bool? withDecimals, String? currency}) =>
      isHidden
      ? '*** ${currency ?? defaultCurrency}'
      : format(amount, showSign: showSign, withDecimals: withDecimals, currency: currency);

  static bool isBelowZero(double amount) => (amount * 100).round() < 0;

  /// Money on an account: with a minus when it is a debt.
  static String balance(double amount) => format(amount, showSign: isBelowZero(amount));

  static bool hasTyiyn(double amount) => (amount * 100).round() % 100 != 0;

  /// Shows tyiyn when there are any: «25,50 сом», but «25 сом». A sum is never
  /// rounded up: hidden tyiyn are cut off.
  static String format(
    double amount, {
    bool showSign = false,
    bool? withDecimals,
    String? currency,
  }) {
    final decimals = withDecimals ?? (showTyiyn && hasTyiyn(amount));
    // 819.9999999 is an artefact of doubles, not 819 сом.
    final tyiyn = (amount.abs() * 100).round();
    final value = decimals ? tyiyn / 100 : (tyiyn ~/ 100).toDouble();

    final NumberFormat formatter;
    if (currency == null || currency == defaultCurrency) {
      formatter = decimals ? _decimalFormatter : _formatter;
    } else {
      formatter = NumberFormat.currency(
        locale: 'ru_RU',
        symbol: currency,
        decimalDigits: decimals ? 2 : 0,
      );
    }
    final formatted = formatter.format(value).trim();

    if (showSign) {
      if (amount > 0) {
        return '+ $formatted';
      } else if (amount < 0) {
        return '- $formatted';
      }
    }
    return formatted;
  }
}

/// Picks the Russian plural: 1 день, 2 дня, 5 дней.
String plural(int count, String one, String few, String many) {
  final tens = count.abs() % 100;
  final units = tens % 10;
  if (tens > 10 && tens < 20) return many;
  if (units == 1) return one;
  return units >= 2 && units <= 4 ? few : many;
}

/// The length of the no-spend streak, as on the Android widget.
String streakLabel(int days) => days <= 0
    ? 'Начните серию'
    : '$days ${plural(days, 'день', 'дня', 'дней')} подряд';

class AppDateFormatter {
  AppDateFormatter._();

  static String formatShortDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDate = DateTime(date.year, date.month, date.day);

    final difference = today.difference(targetDate).inDays;

    if (difference == 0) {
      return 'Сегодня';
    } else if (difference == 1) {
      return 'Вчера';
    } else if (difference == -1) {
      return 'Завтра';
    }

    return DateFormat('d MMMM', 'ru_RU').format(date);
  }

  /// «5 дек.» without «Сегодня»: for lists of an old period.
  static String formatDay(DateTime date) => DateFormat('d MMM', 'ru_RU').format(date);

  /// «5 декабря»
  static String formatDayMonth(DateTime date) => DateFormat('d MMMM', 'ru_RU').format(date);

  static String formatFullDate(DateTime date) {
    return DateFormat('d MMMM y', 'ru_RU').format(date);
  }

  static String formatTime(DateTime date) {
    return DateFormat('HH:mm').format(date);
  }

  static String formatMonthYear(DateTime date) {
    return DateFormat('LLLL y', 'ru_RU').format(date);
  }

  static String formatDaysRemaining(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final days = target.difference(today).inDays;

    if (days < 0) {
      return 'Просрочено на ${days.abs()} дн.';
    } else if (days == 0) {
      return 'Сегодня';
    } else if (days == 1) {
      return 'Завтра';
    } else if (days <= 4) {
      return 'Через $days дня';
    } else {
      return 'Через $days дней';
    }
  }
}
