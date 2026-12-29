import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Guesses the category of a shop nobody has seen before, from the pieces of
/// its name. The model (tools/categories/train.py) is 130 KB and works on the
/// phone. What the person corrects moves it a little on this phone only.
class SmartCategories {
  static const String asset = 'assets/categories/model.bin';

  /// The order of the model. The last one is «no idea»: people, companies.
  static const List<String> _known = [
    'cat_groceries', 'cat_restaurants', 'cat_transport', 'cat_housing', 'cat_health', 'cat_shopping',
    'cat_entertainment', '',
  ];

  /// Below it the guess is kept silent: a wrong category is worse than none.
  static const double _sure = 0.5;

  static SmartCategories? _loaded;

  /// The switch of the person, in the settings.
  static bool isOn = true;

  final int _buckets;
  final Float32List _scale;
  final Float32List _bias;
  final Int8List _weights;

  /// What was learned on this phone, by bucket. New categories get a column.
  final Map<int, List<double>> _own = {};
  final List<String> _categories = [..._known];
  final List<double> _ownBias = List.filled(8, 0, growable: true);

  SmartCategories._(this._buckets, this._scale, this._bias, this._weights);

  factory SmartCategories.read(ByteData data) {
    final buckets = data.getUint32(0, Endian.little);
    Float32List numbers(int from) =>
        Float32List.fromList([for (var i = 0; i < 8; i++) data.getFloat32(from + i * 4, Endian.little)]);
    return SmartCategories._(
      buckets,
      numbers(8),
      numbers(40),
      Int8List.fromList(data.buffer.asInt8List(data.offsetInBytes + 72, buckets * 8)),
    );
  }

  static bool get isLoaded => _loaded != null;

  static Future<void> load() async {
    if (_loaded != null) return;
    try {
      _loaded = SmartCategories.read(await rootBundle.load(asset));
    } catch (e) {
      debugPrint('[SmartCategories] The model was not read: $e');
    }
  }

  /// Null when the name says nothing for sure.
  static String? guess(String name) => isOn ? _loaded?.categoryOf(name) : null;

  /// How likely every category is, however unsure. Empty when nothing is known.
  static Map<String, double> chances(String name) {
    final model = _loaded;
    if (!isOn || model == null) return const {};
    final pieces = features(name, model._buckets);
    if (pieces.isEmpty) return const {};
    final found = model.chancesOf(pieces);
    return {
      for (final (i, id) in model._categories.indexed)
        if (id.isNotEmpty) id: found[i],
    };
  }

  static void learn(String name, String category) => _loaded?.teach(name, category);

  /// Starts again from the model itself.
  static void forget() {
    final model = _loaded;
    if (model == null) return;
    model._own.clear();
    model._categories.length = 8;
    model._ownBias
      ..length = 8
      ..fillRange(0, 8, 0);
  }

  String? categoryOf(String name) {
    final pieces = features(name, _buckets);
    if (pieces.isEmpty) return null;
    final chances = chancesOf(pieces);
    var best = 0;
    for (var i = 1; i < chances.length; i++) {
      if (chances[i] > chances[best]) best = i;
    }
    return chances[best] < _sure || _categories[best].isEmpty ? null : _categories[best];
  }

  List<double> chancesOf(List<int> pieces) {
    final sums = [for (var i = 0; i < _categories.length; i++) i < 8 ? 0.0 : -2.0];
    for (final piece in pieces) {
      for (var i = 0; i < 8; i++) {
        sums[i] += _weights[piece * 8 + i] * _scale[i];
      }
      final own = _own[piece];
      if (own == null) continue;
      for (var i = 0; i < own.length; i++) {
        sums[i] += own[i];
      }
    }
    final length = pieces.isEmpty ? 1.0 : sqrt(pieces.length);
    var top = double.negativeInfinity;
    for (var i = 0; i < sums.length; i++) {
      sums[i] = sums[i] / length + (i < 8 ? _bias[i] : 0) + _ownBias[i];
      top = max(top, sums[i]);
    }
    var total = 0.0;
    for (var i = 0; i < sums.length; i++) {
      total += sums[i] = exp(sums[i] - top);
    }
    return [for (final s in sums) s / total];
  }

  /// A few small steps towards the choice of the person: enough for names like
  /// this one, not enough to turn the others over.
  void teach(String name, String category) {
    final pieces = features(name, _buckets);
    if (pieces.isEmpty) return;
    var target = category.startsWith('cat_other') ? 7 : _categories.indexOf(category);
    if (target < 0) {
      target = _categories.length;
      _categories.add(category);
      _ownBias.add(0);
    }
    final step = 1 / sqrt(pieces.length);
    for (var i = 0; i < 8; i++) {
      final chances = chancesOf(pieces);
      if (chances[target] > 0.75) break;
      for (final piece in pieces) {
        final own = _own.putIfAbsent(piece, () => List.filled(_categories.length, 0.0, growable: true));
        while (own.length < _categories.length) {
          own.add(0);
        }
        for (var c = 0; c < chances.length; c++) {
          own[c] += step * ((c == target ? 1 : 0) - chances[c]);
        }
      }
    }
  }

  static const Map<String, String> _latin = {
    'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'д': 'd', 'е': 'e', 'ё': 'e', 'ж': 'zh', 'з': 'z', 'и': 'i', 'й': 'i',
    'к': 'k', 'л': 'l', 'м': 'm', 'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's', 'т': 't', 'у': 'u', 'ф': 'f',
    'х': 'h', 'ц': 'ts', 'ч': 'ch', 'ш': 'sh', 'щ': 'sch', 'ъ': '', 'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'iu', 'я': 'ia',
    'ң': 'n', 'ө': 'o', 'ү': 'u',
  };

  /// Different ways to write the same sound.
  static const List<(String, String)> _same = [
    ('yu', 'iu'), ('ju', 'iu'), ('ya', 'ia'), ('ja', 'ia'), ('kh', 'h'), ('ck', 'k'), ('c', 'k'), ('y', 'i'),
    ('j', 'i'), ('w', 'v'), ('q', 'k'), ('ph', 'f'), ('x', 'ks'),
  ];
  static final RegExp _notLetters = RegExp('[^a-z]+');
  static final RegExp _twice = RegExp(r'(.)\1+');

  /// «Продукты» and «PRODUKTY» are the same word.
  static List<String> _wordsOf(String text) {
    var latin = [for (final c in text.toLowerCase().split('')) _latin[c] ?? c].join().replaceAll('_', '');
    latin = latin.replaceAll('ch', '\u0001');
    for (final (from, to) in _same) {
      latin = latin.replaceAll(from, to);
    }
    latin = latin.replaceAll('\u0001', 'ch').replaceAll(_notLetters, ' ').replaceAllMapped(_twice, (m) => m[1]!);
    return latin.split(' ').where((w) => w.length > 1).take(12).toList();
  }

  static int _hash(String text) {
    var hash = 0x811c9dc5;
    for (final byte in text.codeUnits) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  /// The words and their pieces of 3, 4 and 5 letters, as in train.py.
  static List<int> features(String text, [int buckets = 1 << 14]) {
    final words = _wordsOf(text);
    final found = <int>{};
    for (final word in words) {
      final padded = '<$word>';
      found.add(_hash(padded) % buckets);
      for (var n = 3; n <= 5; n++) {
        for (var i = 0; i + n <= padded.length; i++) {
          found.add(_hash(padded.substring(i, i + n)) % buckets);
        }
      }
    }
    for (var i = 0; i + 1 < words.length; i++) {
      found.add(_hash('${words[i]} ${words[i + 1]}') % buckets);
    }
    return found.toList()..sort();
  }
}
