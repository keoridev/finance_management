import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import '../widgets/felt_ornament.dart';
import '../widgets/profile_scene.dart';

/// The colours, the pattern and the land that go together, for one tap.
enum AppLook {
  usual('Обычная', AppAccent.honey, AppAccent.water, Scenery.mountains, FeltPattern.horns),
  issykKul('Иссык-Куль', AppAccent.water, AppAccent.honey, Scenery.lake, FeltPattern.waves),
  alaArcha('Ала-Арча', AppAccent.felt, AppAccent.sky, Scenery.gorge, FeltPattern.peaks),
  sonKul('Сон-Куль', AppAccent.sky, AppAccent.felt, Scenery.highLake, FeltPattern.yurts),
  pasture('Жайлоо', AppAccent.lime, AppAccent.pomegranate, Scenery.pasture, FeltPattern.diamonds),
  aigul('Айгуль', AppAccent.pomegranate, AppAccent.lime, Scenery.mountains, FeltPattern.tulips),
  autumn('Осень', AppAccent.sun, AppAccent.apricot, Scenery.gorge, FeltPattern.horns),
  starry('Звёздная', AppAccent.iris, AppAccent.rose, Scenery.night, FeltPattern.peaks);

  final String _title;
  String get title => tr(_title);
  final AppAccent accent;
  final AppAccent second;
  final Scenery scene;
  final FeltPattern pattern;
  const AppLook(this._title, this.accent, this.second, this.scene, this.pattern);
}
