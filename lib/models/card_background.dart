import '../l10n/tr.dart';

/// What is drawn on the card of an account.
enum CardBackground {
  /// The pattern of the whole app. Kept under the name that the horns, the
  /// only pattern once, had in the storage.
  theme('Как в теме', 'horns'),
  horns('Рога', 'ram'),
  tunduk('Тундук', 'tunduk'),
  mountains('Горы', 'mountains'),
  waves('Волны', 'waves'),
  diamonds('Ромбы', 'diamonds'),
  tulips('Тюльпаны', 'tulips'),
  plain('Без узора', 'plain'),

  /// The picture is kept with the attachments, see [Account.photoId].
  photo('Своё фото', 'photo');

  final String _title;
  String get title => tr(_title);

  /// The name in the storage.
  final String stored;
  const CardBackground(this._title, this.stored);

  static CardBackground of(String? stored) => values.where((b) => b.stored == stored).firstOrNull ?? theme;
}
