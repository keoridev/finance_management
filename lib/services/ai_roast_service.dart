import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../l10n/tr.dart';

class AIRoastResult {
  final String roastText;
  final String verdict;
  final Color verdictColor;
  final int toxicityScore;
  final bool isFromApi;
  final DateTime date;

  const AIRoastResult({
    required this.roastText,
    required this.verdict,
    required this.verdictColor,
    required this.toxicityScore,
    required this.isFromApi,
    required this.date,
  });
}

class AIRoastService {
  static const String _prefApiKey = 'arc_ai_roast_api_key';

  /// Gemini model shared by the spending roast and the receipt scanner.
  /// Google retires old models: a retired ID answers 404 to every request.
  static const String geminiModel = 'gemini-3.8-flash';
  static const String _prefProvider = 'arc_ai_roast_provider';

  static Future<String?> getApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final key = prefs.getString('api_key') ??
          prefs.getString('gemini_api_key') ??
          prefs.getString('arc_gemini_api_key') ??
          prefs.getString(_prefApiKey);
      if (key != null && key.trim().isNotEmpty) {
        return key.trim();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveApiKey(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cleanKey = key.trim();
      await prefs.setString(_prefApiKey, cleanKey);
      await prefs.setString('api_key', cleanKey);
      await prefs.setString('gemini_api_key', cleanKey);
      await prefs.setString('arc_gemini_api_key', cleanKey);
    } catch (_) {}
  }

  static Future<String> getProvider() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_prefProvider) ?? 'gemini';
    } catch (_) {
      return 'gemini';
    }
  }

  static Future<void> saveProvider(String provider) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefProvider, provider);
    } catch (_) {}
  }

  static Future<AIRoastResult> generateRoast({
    required List<Transaction> transactions,
    required double totalBalance,
    required int streak,
    String dreamGoal = 'свою цель',
    double remainingGoal = 0,
  }) async {
    final apiKey = await getApiKey();

    if (apiKey != null && apiKey.isNotEmpty) {
      try {
        final apiResult = await _callGeminiApi(
          apiKey: apiKey,
          transactions: transactions,
          totalBalance: totalBalance,
          streak: streak,
          dreamGoal: dreamGoal,
          remainingGoal: remainingGoal,
        );
        if (apiResult != null) return apiResult;
      } catch (e) {
        debugPrint('[AIRoastService] Gemini API call failed: $e. Falling back to local engine.');
      }
    }

    return _generateLocalRoast(
      transactions: transactions,
      totalBalance: totalBalance,
      streak: streak,
      dreamGoal: dreamGoal,
      remainingGoal: remainingGoal,
    );
  }

  static Future<AIRoastResult?> _callGeminiApi({
    required String apiKey,
    required List<Transaction> transactions,
    required double totalBalance,
    required int streak,
    required String dreamGoal,
    required double remainingGoal,
  }) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 3);

    try {
      final now = DateTime.now();
      final recent = transactions
          .where((t) => t.date.isAfter(now.subtract(const Duration(days: 7))))
          .take(15)
          .map((t) => {
                'title': t.title,
                'amount': t.amount,
                'type': t.type.name,
                'category': t.categoryId,
                'date': t.date.toIso8601String(),
              })
          .toList();

      final prompt =
          'Ты — циничная, жесткая, саркастичная капибара-финансист из Бишкека в рамках Winter Arc. '
          'Прожарь пользователя максимально токсично за его недельные траты. Используй молодежный сленг, '
          'бишкекский колорит (маршрутки, лагманы, Фаиза, Дордой, Яндекс Такси). '
          '${remainingGoal > 0 ? 'Цель пользователя: $dreamGoal (осталось ${remainingGoal.toInt()} сом). ' : ''}'
          'Текущий баланс: ${totalBalance.toInt()} сом. Стрик без спонтанных трат: $streak дней. '
          'Список трат за неделю: ${jsonEncode(recent)}. '
          'Формат ответа строго JSON:\n'
          '{"verdict": "Короткий вердикт обычными буквами (до 20 символов)", '
          '"roast": "Текст прожарки на 3-5 предложений. Без эмодзи, только чистый сарказм.", '
          '"toxicity": число от 60 до 99}'
          '${AppLanguage.current == AppLanguage.ky ? ' Тексты внутри JSON пиши на кыргызском языке.' : ''}';

      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$geminiModel:generateContent?key=$apiKey',
      );

      final request = await client.postUrl(url);
      request.headers.contentType = ContentType.json;

      final body = jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt}
            ]
          }
        ],
        'generationConfig': {
          'temperature': 0.85,
          'maxOutputTokens': 4096,
        }
      });

      debugPrint('[AIRoastService] Calling Gemini Roast API (API key length: ${apiKey.length})');
      request.write(body);
      final response = await request.close().timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final responseBody = await response.transform(utf8.decoder).join();
        final json = jsonDecode(responseBody);
        final candidateText =
            json['candidates']?[0]?['content']?['parts']?[0]?['text'] as String?;

        if (candidateText != null && candidateText.trim().isNotEmpty) {
          // Strictly strip markdown code block fences (e.g. ```json ... ```)
          String cleanedJson = candidateText.replaceAll(RegExp(r'```(?:json)?|```'), '').trim();

          final firstBrace = cleanedJson.indexOf('{');
          final lastBrace = cleanedJson.lastIndexOf('}');
          if (firstBrace != -1 && lastBrace != -1 && lastBrace >= firstBrace) {
            cleanedJson = cleanedJson.substring(firstBrace, lastBrace + 1);
          }

          final Map<String, dynamic> parsed = Map<String, dynamic>.from(jsonDecode(cleanedJson) as Map);

          return AIRoastResult(
            roastText: parsed['roast'] as String? ?? tr('За неделю набралось много трат.'),
            verdict: parsed['verdict'] as String? ?? tr('Много трат'),
            verdictColor: AppColors.expense,
            toxicityScore: (parsed['toxicity'] as num?)?.toInt() ?? 88,
            isFromApi: true,
            date: DateTime.now(),
          );
        }
      }
    } finally {
      client.close();
    }
    return null;
  }

  /// Written on the device, without the network.
  static AIRoastResult _generateLocalRoast({
    required List<Transaction> transactions,
    required double totalBalance,
    required int streak,
    required String dreamGoal,
    required double remainingGoal,
  }) {
    final now = DateTime.now();
    final weekExpenses = transactions.where((t) =>
        t.type == TransactionType.expense &&
        t.categoryId != 'cat_savings' &&
        t.date.isAfter(now.subtract(const Duration(days: 7))));

    final totalSpent = weekExpenses.fold(0.0, (s, t) => s + t.amount);

    // Analyze specific category spends
    final cafeSpent = weekExpenses
        .where((t) => t.categoryId == 'cat_restaurants')
        .fold(0.0, (s, t) => s + t.amount);
    final taxiSpent = weekExpenses
        .where((t) => t.categoryId == 'cat_transport')
        .fold(0.0, (s, t) => s + t.amount);
    final shoppingSpent = weekExpenses
        .where((t) => t.categoryId == 'cat_shopping')
        .fold(0.0, (s, t) => s + t.amount);

    AIRoastResult result(String verdict, int score, String text) =>
        AIRoastResult(
          roastText: text,
          verdict: verdict,
          verdictColor: score < 50 ? AppColors.income : AppColors.expense,
          toxicityScore: score,
          isFromApi: false,
          date: now,
        );

    final total = CurrencyFormatter.format(totalSpent);
    if (totalSpent == 0) {
      return result(
        tr('Ни сома за неделю'),
        25,
        tr('За семь дней не записано ни одной траты. Либо это сила воли, либо '
            'кто-то забыл внести чеки. Если правда — снимаю мандарин.'),
      );
    }
    if (taxiSpent > 800) {
      return result(
        tr('Такси-олигарх'),
        92,
        tr('{0} на дорогу за неделю. '
            'Маршрутка едет туда же и стоит в разы меньше. Всего за неделю '
            'ушло {1}, и заметную часть увёз таксист.', [CurrencyFormatter.format(taxiSpent), total]),
      );
    }
    if (cafeSpent > 1200) {
      return result(
        tr('Почётный гость'),
        95,
        tr('{0} в кафе за неделю. Официанты '
            'уже узнают вас по шагам, а холодильник дома — нет. Попробуйте '
            'поужинать дома хотя бы дважды.', [CurrencyFormatter.format(cafeSpent)]),
      );
    }
    if (shoppingSpent > 1500) {
      return result(
        tr('Друг пункта выдачи'),
        89,
        tr('{0} на покупки за неделю. '
            'Проверьте, сколько из этого уже распаковано.'
            '{1}', [CurrencyFormatter.format(shoppingSpent), remainingGoal > 0 ? tr(' А до цели «{0}» ещё {1}.', [dreamGoal, CurrencyFormatter.format(remainingGoal)]) : '']),
      );
    }
    final biggest = weekExpenses.reduce((a, b) => a.amount >= b.amount ? a : b);
    if (biggest.amount >= totalSpent / 2) {
      return result(
        tr('Один большой чек'),
        60,
        tr('За неделю ушло {0}, и больше половины забрала одна запись: '
            '«{1}», {2}. '
            'Остальное на её фоне почти незаметно.', [total, biggest.title, CurrencyFormatter.format(biggest.amount)]),
      );
    }
    return result(
      tr('По мелочи'),
      60,
      tr('За неделю ушло {0}. Ничего крупного, просто много раз «всего-то '
          'двести сом». Именно так деньги и заканчиваются.', [total]),
    );
  }
}
