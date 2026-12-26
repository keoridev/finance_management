import '../l10n/tr.dart';

/// What a savings goal looks like while it is put together.
enum GoalPicture {
  bicycle('Велосипед', 'велосипед|велик|самокат|скутер|мото'),
  trip('Поездка', 'поездк|отпуск|путешеств|тур|море|иссык|ысык|саякат|билет|дубай|стамбул|отдых|эс алуу'),
  phone('Телефон', 'телефон|айфон|iphone|samsung|самсунг|xiaomi|смартфон'),
  laptop('Ноутбук', 'ноутбук|ноут|macbook|макбук|компьютер|комп|планшет|ipad'),
  car('Машина', 'машин|авто|унаа|тачк'),
  home('Дом', 'дом|квартир|ипотек|ремонт|үй|батир|участок|мебель'),
  gift('Праздник', 'подар|белек|свадьб|той|праздник|день рожд|кольц'),
  ornament('Просто копить', '');

  final String _title;
  final String _words;
  String get title => tr(_title);
  const GoalPicture(this._title, this._words);

  /// By the name the person gave: «Велосипед для сына» is a bicycle.
  static GoalPicture guess(String title) {
    final text = title.toLowerCase();
    for (final picture in values) {
      if (picture._words.isEmpty) continue;
      // From the beginning of a word, or «авто» would be found in «завтра».
      if (RegExp('(?:^|[^\\p{L}])(?:${picture._words})', unicode: true).hasMatch(text)) return picture;
    }
    return ornament;
  }
}
