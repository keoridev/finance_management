import 'package:flutter/material.dart';
import '../l10n/tr.dart';

/// The main colour of buttons and of the balance, with its darker shade.
enum AppAccent {
  honey('Мёд', Color(0xFFF0B04A), Color(0xFFD98F2B)),
  water('Вода', Color(0xFF7FC4CE), Color(0xFF5AA5B1)),
  felt('Зелень', Color(0xFF8BD3A0), Color(0xFF64B37C)),
  lavender('Лаванда', Color(0xFFC3A0D8), Color(0xFFA67EBF)),
  rose('Роза', Color(0xFFE58FA6), Color(0xFFCB6F88)),
  sky('Небо', Color(0xFF8FB8F0), Color(0xFF6C97D4)),
  apricot('Абрикос', Color(0xFFF5A27A), Color(0xFFD9805A)),
  mint('Мята', Color(0xFF86D6C2), Color(0xFF5FB09C)),
  pomegranate('Гранат', Color(0xFFE77F76), Color(0xFFC65F57));

  final String _title;
  String get title => tr(_title);
  final Color color;
  final Color shade;
  const AppAccent(this._title, this.color, this.shade);

  /// The second colour until the person chooses another.
  AppAccent get pair => switch (this) {
    honey || rose || pomegranate => water,
    water || sky => honey,
    felt || apricot => lavender,
    lavender => felt,
    mint => apricot,
  };
}

/// The background of the app.
enum AppGround {
  system('Как в телефоне'),
  light('Светлый'),
  dark('Тёмный');

  final String _title;
  String get title => tr(_title);
  const AppGround(this._title);
}

/// Neutral ground, light or dark, and one accent chosen by the person.
class AppColors {
  AppColors._();

  /// Both are set by AppearanceSettings.
  static bool isDark = true;
  static AppAccent accent = AppAccent.honey;
  static AppAccent second = AppAccent.water;

  static Color _pick(int light, int dark) => Color(isDark ? dark : light);

  // Ground and surfaces
  static Color get background => _pick(0xFFFFFFFF, 0xFF161817);
  static Color get surface => _pick(0xFFF2F4F3, 0xFF212423);
  static Color get surfaceElevated => _pick(0xFFE3E7E5, 0xFF303433);
  static Color get surfaceSubtle => _pick(0xFFFFFFFF, 0xFF1C1F1E);

  // Text
  static Color get textPrimary => _pick(0xFF1A1F1D, 0xFFF3F5F4);
  static Color get textLight => _pick(0xFF343B38, 0xFFDDE2E0);
  static Color get textSecondary => _pick(0xFF5B6561, 0xFFA5AEAA);
  static Color get textMuted => _pick(0xFF6C7672, 0xFF8E9793);

  // Tones, readable as text on the ground
  static Color get iosBlue => _pick(0xFF1C6F80, 0xFF7FC4CE);
  static Color get iosGreen => _pick(0xFF26774A, 0xFF8BD3A0);
  static Color get iosRed => _pick(0xFFC03A28, 0xFFEC7A68);
  static Color get iosOrange => _pick(0xFF985F06, 0xFFF0B04A);
  static Color get iosYellow => _pick(0xFF856300, 0xFFF6D27A);
  static Color get iosPurple => _pick(0xFF76519B, 0xFFC3A0D8);
  static Color get iosIndigo => _pick(0xFF4E59A8, 0xFF9FA8DC);
  static Color get iosTeal => iosBlue;
  static Color get iosGray => textSecondary;

  static Color get income => iosGreen;
  static Color get expense => iosRed;
  static Color get warning => iosOrange;

  /// Text and icons on a button filled with one of the tones.
  static Color get onTone => _pick(0xFFFFFFFF, 0xFF161817);

  // The accent: a fill, its darker shade, and a version for text on the ground
  static Color get primary => accent.color;
  static Color get primaryShade => accent.shade;
  static Color get accentText => ink(accent.color);

  // The second colour: links, hints and quiet fills next to the accent
  static Color get secondary => second.color;
  static Color get secondaryText => ink(second.color);
  static Color get secondarySoft =>
      Color.alphaBlend(second.color.withValues(alpha: isDark ? 0.18 : 0.14), background);

  /// Text and icons on the accent.
  static const Color onHoney = Color(0xFF1A1F1D);

  /// A pastel colour of a category or an account, dark enough for the ground.
  static Color ink(Color color) {
    if (isDark) return color;
    final hsl = HSLColor.fromColor(color);
    return hsl.lightness <= 0.33 ? color : hsl.withLightness(0.33).toColor();
  }

  // Categories: distinct enough to tell apart in the chart
  static const Color catGroceries = Color(0xFF8BD3A0);
  static const Color catTransport = Color(0xFF7FC4CE);
  static const Color catHousing = Color(0xFF9FA8DC);
  static const Color catRestaurants = Color(0xFFF0B04A);
  static const Color catHealth = Color(0xFFE58FA6);
  static const Color catShopping = Color(0xFFC3A0D8);
  static const Color catEntertainment = Color(0xFFEC7A68);
  static const Color catSalary = Color(0xFF8BD3A0);
  static const Color catFreelance = Color(0xFF7FC4CE);
  static const Color accountYellow = Color(0xFFF6D27A);
  static const Color catOther = Color(0xFF9DB7BA);
}
