import 'package:intl/intl.dart';
import '../l10n/tr.dart';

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

  /// The person has hidden the sums from others: in the app, on the widgets
  /// and in the notifications.
  static bool isHidden = false;

  /// A sum on the screen that can be hidden with the eye.
  static String shown(double amount, {bool showSign = false, bool? withDecimals, String? currency}) =>
      isHidden
      ? '*** ${currency ?? defaultCurrency}'
      : format(amount, showSign: showSign, withDecimals: withDecimals, currency: currency);

  /// [text] of a bank without its sums when they are hidden.
  static String masked(String text) => isHidden
      ? text.replaceAll(RegExp(r'\d[\d\s.,]*(?=\s*(?:сом|KGS|USD|EUR|RUB|KZT|[сc](?![a-zа-яё])))', caseSensitive: false), '*** ')
      : text;

  static bool isBelowZero(double amount) => (amount * 100).round() < 0;

  /// Money on an account: with a minus when it is a debt.
  static String balance(double amount) => format(amount, showSign: isBelowZero(amount));

  /// [balance] on the screen: hidden with the eye.
  static String shownBalance(double amount) => shown(amount, showSign: isBelowZero(amount));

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

/// The same day in two languages: «5 декабря» and «5-декабрь».
DateFormat _date(String ru, String ky) => AppLanguage.current == AppLanguage.ky
    ? DateFormat(ky, AppLanguage.ky.locale)
    : DateFormat(ru, AppLanguage.ru.locale);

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
    ? tr('Начните серию')
    : tr('{0} {1} подряд', [days, plural(days, tr('день'), tr('дня'), tr('дней'))]);

class AppDateFormatter {
  AppDateFormatter._();

  static String formatShortDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDate = DateTime(date.year, date.month, date.day);

    final difference = today.difference(targetDate).inDays;

    if (difference == 0) {
      return tr('Сегодня');
    } else if (difference == 1) {
      return tr('Вчера');
    } else if (difference == -1) {
      return tr('Завтра');
    }

    return _date('d MMMM', 'd-MMMM').format(date);
  }

  /// «5 дек.» without «Сегодня»: for lists of an old period.
  static String formatDay(DateTime date) => _date('d MMM', 'd-MMM').format(date);

  /// «5 декабря»
  static String formatDayMonth(DateTime date) => _date('d MMMM', 'd-MMMM').format(date);

  /// A day of the history: «Вчера», «27 декабря, воскресенье» or, in another
  /// year, «27 декабря 2025».
  static String formatHistoryDay(DateTime date) {
    final now = DateTime.now();
    final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
    if (days.abs() < 2) return formatShortDate(date);
    if (date.year != now.year) return formatFullDate(date);
    return '${formatDayMonth(date)}, ${_date('EEEE', 'EEEE').format(date)}';
  }

  /// «пн»
  static String formatWeekday(DateTime date) => _date('EE', 'EE').format(date);

  /// «дек.»
  static String formatMonth(DateTime date) => _date('LLL', 'LLL').format(date);

  static String formatFullDate(DateTime date) {
    return _date('d MMMM y', "y-'ж'., d-MMMM").format(date);
  }

  static String formatTime(DateTime date) {
    return DateFormat('HH:mm').format(date);
  }

  static String formatMonthYear(DateTime date) {
    return _date('LLLL y', 'LLLL y').format(date);
  }

  /// [formatMonthYear] that begins a line: «Декабрь 2026».
  static String formatMonthTitle(DateTime date) {
    final text = formatMonthYear(date);
    return text[0].toUpperCase() + text.substring(1);
  }

  static String formatDaysRemaining(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final days = target.difference(today).inDays;

    if (days < 0) {
      return tr('Просрочено на {0} дн.', [days.abs()]);
    } else if (days == 0) {
      return tr('Сегодня');
    } else if (days == 1) {
      return tr('Завтра');
    } else if (days <= 4) {
      return tr('Через {0} дня', [days]);
    } else {
      return tr('Через {0} дней', [days]);
    }
  }
}
