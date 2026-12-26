import '../l10n/tr.dart';

/// What is drawn on the card of an account.
enum CardBackground {
  horns('Рога'),
  tunduk('Тундук'),
  mountains('Горы'),
  waves('Волны'),
  diamonds('Ромбы'),
  plain('Без узора'),

  /// The picture is kept with the attachments, see [Account.photoId].
  photo('Своё фото');

  final String _title;
  String get title => tr(_title);
  const CardBackground(this._title);

  static CardBackground of(String? name) => values.asNameMap()[name] ?? horns;
}
