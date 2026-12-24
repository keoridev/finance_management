import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/currency_rate.dart';

/// Loads the official rates from nbkr.kg and keeps the last ones on the phone.
class NbkrRatesService {
  NbkrRatesService._();

  static const String _cacheKey = 'arc_nbkr_rates';

  static final Uri _feed = Uri.https('www.nbkr.kg', '/XML/daily.xml');

  /// Replaces the network in tests.
  @visibleForTesting
  static Future<String> Function(Uri url)? fetchOverride;

  static final _currency = RegExp(
    r'<Currency\s[^>]*ISOCode="([A-Z]{3})"[^>]*>(.*?)</Currency>',
    dotAll: true,
  );
  static final _date = RegExp(
    r'<CurrencyRates\s[^>]*Date="(\d{1,2})\.(\d{1,2})\.(\d{4})"',
  );

  /// Reads the feed. Anything unreadable is left out rather than guessed.
  @visibleForTesting
  static List<CurrencyRate> parse(String xml) {
    final day = _date.firstMatch(xml);
    if (day == null) return const [];
    final date = DateTime(
      int.parse(day.group(3)!),
      int.parse(day.group(2)!),
      int.parse(day.group(1)!),
    );

    final rates = <CurrencyRate>[];
    for (final match in _currency.allMatches(xml)) {
      final body = match.group(2)!;
      final nominal = _number(body, 'Nominal') ?? 1;
      final value = _number(body, 'Value');
      if (value == null || value <= 0 || nominal <= 0) continue;
      rates.add(
        CurrencyRate(
          code: match.group(1)!,
          officialRate: value / nominal,
          date: date,
        ),
      );
    }
    return rates;
  }

  static double? _number(String body, String tag) {
    final text = RegExp('<$tag>([^<]*)</$tag>').firstMatch(body)?.group(1);
    if (text == null) return null;
    return double.tryParse(
      text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'),
    );
  }

  /// Fresh rates of the shown currencies, or an empty list without them.
  static Future<List<CurrencyRate>> fetch() async {
    final byCode = {
      for (final rate in parse(await _load(_feed))) rate.code: rate,
    };
    return [for (final code in CurrencyRate.symbols.keys) ?byCode[code]];
  }

  static Future<String> _load(Uri url) async {
    try {
      final override = fetchOverride;
      if (override != null) return await override(url);
      return await _download(url).timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('[NbkrRatesService] ${url.path}: $e');
      return '';
    }
  }

  static Future<String> _download(Uri url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final response = await (await client.getUrl(url)).close();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('status ${response.statusCode}', uri: url);
      }
      // Codes and numbers are plain ASCII whatever encoding the feed declares.
      return await response.transform(latin1.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<CurrencyRate>> readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_cacheKey);
      if (text == null) return const [];
      return [
        for (final item in jsonDecode(text) as List)
          ?CurrencyRate.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> writeCache(List<CurrencyRate> rates) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode([for (final rate in rates) rate.toJson()]),
      );
    } catch (_) {}
  }
}
