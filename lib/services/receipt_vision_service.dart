import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/receipt.dart';
import 'ai_roast_service.dart';

/// Reads a receipt with Gemini, for those who have their own key. Everybody
/// else needs only ReceiptReader, which works on the phone.
abstract final class ReceiptVisionService {
  static const _prompt =
      'Прочитай фото чека из Кыргызстана. Верни строго JSON без пояснений: '
      '{"shop": "название магазина или кафе", "items": [{"name": "товар", "sum": 100.0, "quantity": 1}], "total": 100.0}. '
      'Суммы в сомах. Если это не чек, верни {"items": [], "total": 0}.';

  static Future<bool> get isAvailable async => (await AIRoastService.getApiKey() ?? '').isNotEmpty;

  /// Null when there is no key, no internet or no receipt on the photo.
  static Future<Receipt?> read(File photo) async {
    final key = await AIRoastService.getApiKey();
    if (key == null || key.isEmpty) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/${AIRoastService.geminiModel}:generateContent',
      ));
      request.headers.contentType = ContentType.json;
      request.headers.set('x-goog-api-key', key);
      request.write(jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': _prompt},
              {
                'inline_data': {'mime_type': 'image/jpeg', 'data': base64Encode(await photo.readAsBytes())},
              },
            ],
          },
        ],
        'generationConfig': {'temperature': 0.1, 'maxOutputTokens': 4096},
      }));
      final response = await request.close();
      if (response.statusCode != 200) return null;
      final answer = jsonDecode(await response.transform(utf8.decoder).join());
      return parse(answer['candidates']?[0]?['content']?['parts']?[0]?['text'] as String? ?? '');
    } catch (e) {
      debugPrint('[ReceiptVision] $e');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Receipt? parse(String text) {
    final from = text.indexOf('{');
    final to = text.lastIndexOf('}');
    if (from < 0 || to <= from) return null;
    try {
      final json = jsonDecode(text.substring(from, to + 1)) as Map;
      final lines = [
        for (final item in (json['items'] as List? ?? const []).whereType<Map>())
          ReceiptLine('${item['name']}', (item['sum'] as num?)?.toDouble() ?? 0,
              quantity: (item['quantity'] as num?)?.toDouble() ?? 1),
      ];
      final total = (json['total'] as num?)?.toDouble() ?? 0;
      if (total <= 0 && lines.isEmpty) return null;
      return Receipt(
        shop: '${json['shop'] ?? ''}'.trim(),
        lines: lines,
        total: total > 0 ? total : lines.fold(0.0, (s, l) => s + l.sum),
        isTotalSure: total > 0,
      );
    } catch (_) {
      return null;
    }
  }
}
