import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/receipt.dart';
import 'merchant_memory_service.dart';
import 'smart_categories.dart';
import 'widget_launch_service.dart';

/// Understands paper receipts. The QR code gives the exact sum and time, the
/// letters on the paper give the shop and the purchases; both are read on the
/// phone. The tax service can give the same list without mistakes, on request.
abstract final class ReceiptReader {
  static const String _host = 'tax.salyk.kg';

  /// The QR code of a photo, or null when it is not of a receipt.
  static Future<Receipt?> readQr(String path) async {
    try {
      return parseQr(await WidgetLaunchService.readReceiptQr(path) ?? '');
    } catch (e) {
      debugPrint('[ReceiptReader] No QR code: $e');
      return null;
    }
  }

  static Future<Receipt> readText(String path) async {
    try {
      return parseText(await WidgetLaunchService.readReceiptText(path) ?? '');
    } catch (e) {
      debugPrint('[ReceiptReader] The text was not read: $e');
      return const Receipt();
    }
  }

  /// `…/ticket?date=20260917T175623&sum=91950&…`, the sum is in tyiyn.
  static Receipt? parseQr(String text) {
    final link = Uri.tryParse(text.trim());
    if (link == null || link.host != _host || !link.path.endsWith('/ticket')) return null;
    final sum = int.tryParse(link.queryParameters['sum'] ?? '') ?? 0;
    return Receipt(
      total: sum / 100,
      isTotalSure: sum > 0,
      date: _date(link.queryParameters['date'] ?? ''),
      link: link.replace(scheme: 'https'),
    );
  }

  static DateTime? _date(String text) {
    final m = RegExp(r'^(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)?').firstMatch(text);
    if (m == null) return null;
    int at(int i) => int.parse(m[i] ?? '0');
    return DateTime(at(1), at(2), at(3), at(4), at(5), at(6));
  }

  /// The list of purchases from the tax service. Null when it did not answer.
  static Future<Receipt?> fetch(Uri link) async {
    if (link.host != _host || !link.isScheme('https')) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(link);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 12));
      return parseTax(jsonDecode(body));
    } catch (e) {
      debugPrint('[ReceiptReader] The tax service did not answer: $e');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Receipt? parseTax(Object? json) {
    if (json is! Map) return null;
    double money(Object? value) => value is num ? value.round() / 100 : 0;
    final lines = [
      for (final item in (json['items'] as List? ?? const []).whereType<Map>())
        if ('${item['goodName'] ?? ''}'.trim() case final name when name.isNotEmpty)
          ReceiptLine(name, money(item['goodCost']), quantity: (item['goodQuantity'] as num?)?.toDouble() ?? 1),
    ];
    final total = money(json['ticketTotalSum']);
    if (total <= 0) return null;
    final place = json['crData'];
    return Receipt(
      shop: _shopName(place is Map ? '${place['locationName'] ?? ''}' : ''),
      lines: lines,
      total: total,
      isTotalSure: true,
    );
  }

  // The letters on the paper.

  static final _total = RegExp('итог|коплат|всего|жалп|бардыгы|total');
  static final _paid = RegExp('безнал|банковск|карто[йи]|оплачено|электронн');
  static final _cash = RegExp('^нал[ио]чн|получено|внесено');
  static final _change = RegExp('сдача|кайтарым');

  /// Lines that are never a purchase.
  static final _service = RegExp(
    '^(?:ндс|нсп|инн|рнм|рнк|ккм|фн|фд|фм|фп|зн|чек|кассо|смена|касс|дата|время|тел|адрес|ул|стол|официант|'
    'продажа|спасибо|приход|сно|налог|скидк|округл|подитог|промежут|сайт|www|https?|заказ|гость|гостей|оператор|'
    'обслуживан[а-я]*процент|бонус|карта|терминал|код|rrn|рег)',
  );
  static final _money = RegExp(r'(\d{1,3}(?:[ \u00A0]\d{3})+|\d+)\s?[.,]\s?(\d{2})(?!\d)');
  static final _whole = RegExp(r'(?:^|\s)(\d{1,3}(?: \d{3})+|\d{1,6})\s*(?:сом[а-я]*|kgs|с|c)?[^\p{L}\d]*$', unicode: true, caseSensitive: false);
  static final _times = RegExp(r'^\D{0,3}(\d+(?:[.,]\d{1,3})?)\s*(?:шт|кг|л|г|уп)?\.?\s*[xх×*X]\s*(\d[\d ]*(?:[.,]\d{1,2})?)', caseSensitive: false);
  /// «3. », with up to a few scraps of the edge before it.
  static final _number = RegExp(r'^\S{0,3}\s?\W{0,3}\d{1,3}[.)]\s+|^\d+[.,]\d\s+');
  static final _day = RegExp(r'(?<!\d)(\d{2})[./-](\d{2})[./-](20\d{2}|\d{2})(?!\d)');
  static final _hour = RegExp(r'(?<!\d)([01]?\d|2[0-3]):([0-5]\d)(?!\d)');

  static Receipt parseText(String text) {
    final lines = [
      for (final line in text.split('\n'))
        if (_withoutEdge(line) case final clean when clean.isNotEmpty) clean,
    ];

    final purchases = <ReceiptLine>[];
    double? total, paid, cash, change;
    var pending = '';
    var isOver = false;
    for (final line in lines) {
      final word = _plain(line);
      final sum = _sumIn(line);
      if (_total.hasMatch(word) && !word.startsWith('подитог')) {
        // «Итого со скидкой» comes after «Итого».
        if (sum != null) total = sum;
        isOver = isOver || sum != null;
        pending = '';
        continue;
      }
      if (_change.hasMatch(word)) {
        change = sum;
      } else if (_paid.hasMatch(word)) {
        paid ??= sum;
      } else if (_cash.hasMatch(word)) {
        cash ??= sum;
      }
      if (_paid.hasMatch(word) || _cash.hasMatch(word) || _change.hasMatch(word)) {
        isOver = isOver || sum != null;
        continue;
      }
      if (isOver) continue;
      if (_service.hasMatch(word) || _day.hasMatch(line)) {
        pending = '';
        continue;
      }

      final times = _times.firstMatch(line);
      if (times != null) {
        final quantity = _value(times[1]!);
        final price = _value(times[2]!);
        final cost = _sumIn(line.substring(times.end)) ?? quantity * price;
        if (pending.isNotEmpty && cost > 0) {
          purchases.add(ReceiptLine(pending, _round(cost), quantity: quantity));
        }
        pending = '';
        continue;
      }
      final name = _nameOf(line);
      if (sum != null && sum > 0 && name.isNotEmpty) {
        purchases.add(ReceiptLine(name, sum, quantity: _quantityIn(line)));
        pending = '';
      } else if (name.isNotEmpty) {
        pending = name;
      } else if (sum != null && pending.isNotEmpty) {
        purchases.add(ReceiptLine(pending, sum));
        pending = '';
      }
    }

    final change0 = change ?? 0;
    final known = total ?? paid ?? (cash == null ? null : cash - change0);
    final added = purchases.fold(0.0, (s, p) => s + p.sum);
    return Receipt(
      shop: _shopIn(lines),
      lines: purchases,
      total: _round(known != null && known > 0 ? known : added),
      isTotalSure: known != null && known > 0,
      date: _dateIn(lines),
      isCash: cash != null && paid == null,
    );
  }

  static final _scrap = RegExp(r'^(?:\S{1,2}|[^\p{L}\d]{1,4})\s+', unicode: true);
  static final _farScrap = RegExp(r'^\S{1,4}\s{3,}(?=\S)');
  static final _start = RegExp(r'^(?:\d{1,3}[.)]|\d+(?:[.,]\d+)?\s*[xх×*]|[=≡]?\s*\d[\d ]*[.,]\d{2})', caseSensitive: false);

  /// The edge of the paper is read as a letter or two before the line.
  static String _withoutEdge(String raw) {
    var line = raw.replaceAll('\u00A0', ' ').trim();
    for (var i = 0; i < 4 && !_start.hasMatch(line); i++) {
      final scrap = _farScrap.firstMatch(line) ?? _scrap.firstMatch(line);
      if (scrap == null) break;
      line = line.substring(scrap.end);
    }
    return line;
  }

  static double _round(double value) => (value * 100).round() / 100;
  static double _value(String text) => double.tryParse(text.replaceAll(' ', '').replaceAll(',', '.')) ?? 0;

  /// The sum at the end of the line. The last column wins over the number
  /// before it: «Лагман   2   640».
  static double? _sumIn(String line) {
    final exact = _money.allMatches(line).lastOrNull;
    if (exact != null) return double.parse('${exact[1]!.replaceAll(RegExp(r'\s'), '')}.${exact[2]}');
    final columns = line.split(RegExp(r'\s{2,}'));
    final whole = _whole.firstMatch(columns.last) ?? _whole.firstMatch(line);
    if (whole == null) return null;
    var digits = whole[1]!;
    // «Чай 1 70» with one space: how many and how much.
    if (columns.length == 1 && RegExp(r'^\d \d{3}$').hasMatch(digits) && !_total.hasMatch(_plain(line))) {
      digits = digits.split(' ').last;
    }
    return double.parse(digits.replaceAll(' ', ''));
  }

  static double _quantityIn(String line) {
    final m = RegExp(r'\s(\d{1,2})\s+\d[\d ]*(?:[.,]\d{2})?\D*$').firstMatch(line);
    final value = int.tryParse(m?[1] ?? '') ?? 1;
    return value < 1 ? 1 : value.toDouble();
  }

  /// The words of the line without its number and sums. Empty for leftovers of
  /// a badly printed line.
  static String _nameOf(String line) {
    var name = line.replaceFirst(_number, '');
    final end = RegExp(r'(?:\s+[=≡]?\s*\d[\d ]*(?:\s?[.,]\s?\d{2})?\s*(?:сом[а-я]*|kgs|с|c)?)+[^\p{L}\d]*$', unicode: true, caseSensitive: false);
    name = name.replaceFirst(end, '').replaceAll(RegExp(r'\s+'), ' ');
    name = name.replaceAll(RegExp(r'^[^\p{L}\d"«]+|[^\p{L}\d"»%)]+$', unicode: true), '');
    return RegExp(r'\p{L}{3}', unicode: true).hasMatch(name) ? name : '';
  }

  static DateTime? _dateIn(List<String> lines) {
    for (final (index, line) in lines.indexed) {
      final m = _day.firstMatch(line);
      if (m == null) continue;
      final (day, month) = (int.parse(m[1]!), int.parse(m[2]!));
      if (day < 1 || day > 31 || month < 1 || month > 12) continue;
      final rest = line.substring(m.end);
      final time = _hour.firstMatch(rest) ?? (index + 1 < lines.length ? _hour.firstMatch(lines[index + 1]) : null);
      final year = int.parse(m[3]!);
      return DateTime(
        year < 100 ? 2000 + year : year, month, day,
        time == null ? 12 : int.parse(time[1]!), time == null ? 0 : int.parse(time[2]!),
      );
    }
    return null;
  }

  static final _company = RegExp(r'^[^\p{L}]*(?:осоо|оcoo|ooo|ооо|0с00|зао|оао|ип|чп)(?![\p{L}\d])[\s."«]*', unicode: true, caseSensitive: false);

  /// The name is above the first purchase. The sign of the shop is better than
  /// the company that owns it.
  static String _shopIn(List<String> lines) {
    final head = <String>[];
    for (final line in lines.take(8)) {
      final word = _plain(line);
      if (_service.hasMatch(word) || _day.hasMatch(line) || _money.hasMatch(line)) break;
      if (RegExp(r'(?:^|\s)(?:ул|пр|просп|г|мкр)[.\s]', caseSensitive: false).hasMatch(line)) continue;
      if (RegExp(r'\p{L}{3}', unicode: true).hasMatch(line)) head.add(line);
    }
    if (head.isEmpty) return '';
    final known = head.where((l) => !_company.hasMatch(l) && MerchantMemoryService.guessCategory(l) != null);
    return _shopName(known.firstOrNull ?? head.where((l) => !_company.hasMatch(l)).firstOrNull ?? head.first);
  }

  static String _shopName(String raw) => raw
      .replaceFirst(_company, '')
      .replaceAll(RegExp(r'^[^\p{L}\d«"]+|[^\p{L}\d»"]+$', unicode: true), '')
      .replaceAll(RegExp('["“”„]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static const Map<String, String> _alike = {
    'a': 'а', 'b': 'в', 'c': 'с', 'e': 'е', 'h': 'н', 'k': 'к', 'm': 'м', 'o': 'о', 'p': 'р', 't': 'т', 'x': 'х',
    'y': 'у', '0': 'о', 'r': 'г', 'n': 'п', 'u': 'и', '6': 'б', '3': 'з',
  };

  /// Letters only, with the Latin ones the recognition mixes in put right:
  /// «HcN», «ИТ0Г0».
  static String _plain(String line) {
    final lower = line.toLowerCase();
    if (lower.contains('total')) return 'total';
    // Of the first words: a sum at the end is not a word.
    final words = lower.split(RegExp(r'\s+')).where((w) => RegExp(r'\p{L}', unicode: true).hasMatch(w));
    return [
      for (final c in words.join().split('')) _alike[c] ?? c,
    ].join().replaceAll(RegExp('[^а-яёңөү%]'), '');
  }

  /// By the shop first; otherwise what most of the money went for.
  static String categoryOf(Receipt receipt) {
    String? of(String name) =>
        MerchantMemoryService.learnedCategory(name) ??
        MerchantMemoryService.guessCategory(name) ??
        SmartCategories.guess(name);
    if (receipt.shop.isNotEmpty) {
      if (of(receipt.shop) case final found?) return found;
    }
    final sums = <String, double>{};
    for (final line in receipt.lines) {
      final found = MerchantMemoryService.categoryOfWord(line.name) ?? of(line.name);
      if (found != null) sums[found] = (sums[found] ?? 0) + line.sum;
    }
    if (sums.isEmpty) return 'cat_other_expense';
    return sums.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }
}
