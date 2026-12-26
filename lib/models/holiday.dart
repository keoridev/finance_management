import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import '../utils/clock.dart';

/// A holiday the app dresses up for.
enum Holiday {
  newYear('С Новым годом!', AppAccent.sky, AppAccent.felt),
  nooruz('Нооруз майрамыңыз кут болсун!', AppAccent.felt, AppAccent.honey);

  final String _greeting;
  String get greeting => tr(_greeting);
  final AppAccent accent;
  final AppAccent second;
  const Holiday(this._greeting, this.accent, this.second);

  /// New Year from 20 December to 8 January, Nooruz from 14 to 24 March.
  static Holiday? on(DateTime day) => switch ((day.month, day.day)) {
    (12, >= 20) || (1, <= 8) => newYear,
    (3, >= 14 && <= 24) => nooruz,
    _ => null,
  };

  /// The days when it is time to congratulate.
  bool get isNow {
    final now = Clock.now();
    return switch (this) {
      newYear => (now.month == 12 && now.day == 31) || (now.month == 1 && now.day <= 2),
      nooruz => now.month == 3 && now.day >= 20 && now.day <= 22,
    };
  }
}
