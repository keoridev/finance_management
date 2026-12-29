import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'smart_categories.dart';

/// Chooses a category by the name of the shop. What the person has chosen for a
/// shop always wins over the built-in list.
class MerchantMemoryService {
  /// The old store mixed the built-in list with first words of titles, so one
  /// transfer to «Айбек» could decide for unrelated payments. It is not read.
  static const String _prefKey = 'arc_learned_merchants_v2';
  static const String _smartKey = 'arc_smart_categories';

  /// Words of a shop name, joined with a space, to the category.
  static final Map<String, String> _learned = {};
  static bool _isLoaded = false;

  /// A key matches whole words; with `*` it matches the beginning of a word.
  static const Map<String, List<String>> _rules = {
    'cat_health': [
      'бонецк*', 'аквалаб*', 'aquilab', 'aqualab', 'инвитро', 'invitro', 'евролаб', 'eurolab', 'гаммалаб',
      'анализ*', 'лаборатор*', 'юрфа', 'бимед', 'неомед', 'неман', 'neman', 'фарм*', 'pharm*', 'аптек*',
      'apteka', 'клиник*', 'clinic', 'госпитал*', 'больниц*', 'поликлиник*', 'медцентр*', 'стоматолог*',
      'дентал*', 'dental*', 'лекарь', 'диагност*', 'узи', 'мрт', 'рентген*', 'medcheck', 'оптика',
    ],
    'cat_restaurants': [
      'фаиза', 'faiza', 'нават', 'navat', 'бублик', 'bublik', 'куликов*', 'kulikov*', 'додо', 'dodo', 'kfc',
      'бургер*', 'burger*', 'чайхан*', 'chaihana', 'столов*', 'кофе*', 'coffee*', 'кафе', 'cafe', 'пицц*',
      'pizza*', 'суши', 'sushi', 'ресторан*', 'restaurant', 'шаурм*', 'донер*', 'doner', 'пекарн*',
      'кондитерск*', 'glovo', 'яндекс еда', 'yandex eda', 'обед*', 'ужин*', 'ланч*', 'еда', 'еду',
    ],
    'cat_groceries': [
      'глобус*', 'globus*', 'фрунзе', 'frunze', 'народный', 'narodnyi', 'narodnyy', 'азия', 'достор', 'dostor',
      'корзинка', 'супермаркет*', 'гипермаркет*', 'минимаркет*', 'supermarket', 'hypermarket', 'minimarket',
      'продукт*', 'базар', 'спар', 'spar',
    ],
    'cat_transport': [
      'яндекс', 'yandex', 'яндекс go', 'yandex go', 'такси', 'taxi', 'индрайв*', 'indrive', 'маршрутк*',
      'автобус*', 'троллейбус*', 'тулпар*', 'tulpar', 'газпром*', 'gazprom*', 'бишкекпетролеум',
      'petroleum', 'азс', 'бензин*', 'парковк*', 'parking', 'проезд*', 'авиа*', 'pegasus',
    ],
    'cat_shopping': [
      'wildberries', 'вайлдберриз', 'wb', 'ozon', 'озон', 'aliexpress', 'lalafo', 'дордой', 'dordoi', 'цум',
      'asia mall', 'азия молл', 'zara', 'бутик*', 'одежд*', 'обувь', 'яндекс маркет', 'yandex market',
    ],
    'cat_housing': [
      'коммунал*', 'северэлектро', 'ошэлектро', 'электроэнерг*', 'тазалык', 'бишкектеплосеть', 'теплосеть',
      'водоканал*', 'кыргызгаз', 'интернет', 'акнет', 'aknet', 'мегалайн', 'megaline', 'saima*', 'skynet',
      'homeline', 'мегаком', 'megacom', 'о!', 'o!', 'nurtelecom', 'beeline', 'билайн', 'аренда', 'квартплат*',
    ],
    'cat_entertainment': [
      'синематика', 'cinematica', 'broadway', 'кино', 'кинотеатр*', 'cinema*', 'steam', 'playstation', 'netflix',
      'spotify', 'youtube', 'яндекс плюс', 'yandex plus', 'яндекс музыка', 'боулинг',
    ],
  };

  /// They name no kind of shop, so they only help when nothing else does.
  static const Map<String, List<String>> _weakRules = {
    'cat_groceries': ['магазин*', 'маркет', 'market'],
  };

  /// What people call a purchase themselves. Banks write the name of the shop
  /// instead, so these words do not take part in reading of their messages.
  static const Map<String, List<String>> _spoken = {
    'cat_restaurants': [
      'чай', 'перекус*', 'завтрак*', 'самс*', 'плов', 'лагман*', 'манты', 'фастфуд', 'бар', 'тамак', 'түшкү тамак',
    ],
    'cat_groceries': [
      'хлеб*', 'лепешк*', 'лепёшк*', 'молок*', 'мясо', 'овощ*', 'фрукт*', 'вода', 'воду', 'сахар', 'яйц*', 'мука',
      'азык*', 'нан', 'эт', 'сүт', 'суу', 'жемиш*',
    ],
    'cat_transport': ['метро', 'поезд*', 'билет*', 'заправк*', 'мойк*', 'проездн*', 'жол кире', 'унаа', 'май куюу'],
    'cat_housing': ['квартир*', 'свет', 'газ', 'связь', 'телефон', 'отоплени*', 'ижара', 'үй акы', 'жарык', 'байланыш'],
    'cat_health': ['врач*', 'лекарств*', 'зуб*', 'витамин*', 'таблетк*', 'дары*', 'врачу', 'доктур*'],
    'cat_shopping': ['куртк*', 'джинс*', 'футболк*', 'плать*', 'кроссовк*', 'подарок', 'подарки', 'кийим*', 'белек*'],
    'cat_entertainment': ['концерт*', 'игр*', 'театр*', 'подписк*', 'оюн*'],
  };

  static String? categoryOfWord(String text) => _match(_spoken, text);

  static Future<void> init() async {
    if (_isLoaded) return;
    _isLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final decoded = jsonDecode(prefs.getString(_prefKey) ?? '{}');
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          // Chosen in this session already: newer than what was saved.
          _learned.putIfAbsent('${entry.key}', () => '${entry.value}');
        }
      }
      SmartCategories.isOn = prefs.getBool(_smartKey) ?? true;
    } catch (e) {
      debugPrint('[MerchantMemoryService] Error loading rules: $e');
    }
    await SmartCategories.load();
    for (final entry in _learned.entries) {
      if (!entry.key.startsWith('+')) SmartCategories.learn(entry.key, entry.value);
    }
  }

  static Future<void> setSmart(bool isOn) async {
    SmartCategories.isOn = isOn;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_smartKey, isOn);
  }

  /// How many shops the person has taught.
  static int get learnedCount => _learned.keys.where((k) => !k.startsWith('+')).length;

  /// How many shops the person has put into [category].
  static int shopsIn(String category) => _learned.values.where((c) => c == category).length;

  /// Everything the person has taught is gone, the built-in knowledge stays.
  static Future<void> forgetAll() async {
    _learned.clear();
    SmartCategories.forget();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKey);
  }

  /// The category the person chose for this shop.
  static String? learnedCategory(String merchant, {bool isIncome = false}) {
    final words = wordsOf(merchant);
    if (words.isEmpty) return null;
    final prefix = isIncome ? '+' : '';

    String? best;
    var bestLength = 0;
    for (final entry in _learned.entries) {
      if (entry.key.startsWith('+') != isIncome) continue;
      final known = entry.key.substring(prefix.length).split(' ').toSet();
      if (known.length == words.length && known.containsAll(words)) return entry.value;
      // «Globus» and «Globus Asia Mall» are the same shop.
      final isSame = words.containsAll(known) || known.containsAll(words);
      if (isSame && known.length > bestLength) {
        best = entry.value;
        bestLength = known.length;
      }
    }
    return best;
  }

  static String? getCategoryForTextSync(String text) =>
      learnedCategory(text) ?? _match(_rules, text);

  /// Like [getCategoryForTextSync], but «Магазин …» counts as groceries.
  static String? guessCategory(String text) =>
      getCategoryForTextSync(text) ?? _match(_weakRules, text);

  /// The longest key wins: «яндекс еда» over «яндекс».
  static String? _match(Map<String, List<String>> rules, String text) {
    final padded = ' ${text.toLowerCase().replaceAll(_separators, ' ')} ';
    String? best;
    var bestLength = 0;
    for (final MapEntry(key: category, value: keys) in rules.entries) {
      for (final key in keys) {
        final isStem = key.endsWith('*');
        final word = isStem ? key.substring(0, key.length - 1) : key;
        if (word.length <= bestLength) continue;
        if (padded.contains(isStem || word.endsWith('!') ? ' $word' : ' $word ')) {
          best = category;
          bestLength = word.length;
        }
      }
    }
    return best;
  }

  static final RegExp _separators = RegExp(r'[^a-zа-яёңөү0-9!]+');

  /// Remembers the choice of the person for this shop.
  static Future<void> learnMerchant(
    String merchant,
    String categoryId, {
    bool isIncome = false,
  }) async {
    final words = wordsOf(merchant);
    if (words.isEmpty) return;
    final key = '${isIncome ? '+' : ''}${(words.toList()..sort()).join(' ')}';
    if (_learned[key] == categoryId) return;
    _learned[key] = categoryId;
    if (!isIncome) SmartCategories.learn(words.join(' '), categoryId);
    await init();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, jsonEncode(_learned));
    } catch (e) {
      debugPrint('[MerchantMemoryService] Error saving a rule: $e');
    }
  }

  /// The next [init] reads everything anew.
  static void reset() {
    _learned.clear();
    SmartCategories.forget();
    _isLoaded = false;
  }

  /// Words that say nothing about the shop.
  static const Set<String> _generic = {
    'оплата', 'оплаты', 'чек', 'платеж', 'платёж', 'регулярный', 'подписка', 'com', 'www', 'покупка', 'покупки', 'перевод', 'расход', 'доход', 'поступление',
    'пополнение', 'исходящий', 'входящий', 'кафе', 'магазин', 'магазине', 'аптека', 'аптеке', 'сом', 'kgs', 'банк',
    'mbank', 'счет', 'счёт', 'карта', 'осоо', 'зао', 'оао', 'для', 'экран', 'qr',
  };

  static bool isSameShop(String one, String other) => setEquals(wordsOf(one), wordsOf(other));

  /// What is left of the name of a shop: no numbers, no general words.
  static Set<String> wordsOf(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-zа-яёңөү0-9]+'), ' ')
      .split(' ')
      .where((w) => w.length >= 2 && !_generic.contains(w) && !RegExp(r'^\d+$').hasMatch(w))
      .toSet();
}
