import 'package:flutter/material.dart';
import '../l10n/tr.dart';

/// The main colour of buttons and of the balance, with its darker shade.
enum AppAccent {
  honey('Мёд', Color(0xFFF0B04A), Color(0xFFD98F2B), Color(0xFFFFB020), Color(0xFFDD8500)),
  sun('Солнце', Color(0xFFF3D36B), Color(0xFFD3AE3A), Color(0xFFFFD52E), Color(0xFFDBA800)),
  apricot('Абрикос', Color(0xFFF5A27A), Color(0xFFD9805A), Color(0xFFFF9052), Color(0xFFDD6526)),
  pomegranate('Гранат', Color(0xFFE77F76), Color(0xFFC65F57), Color(0xFFFF6B5E), Color(0xFFD23F35)),
  rose('Роза', Color(0xFFE58FA6), Color(0xFFCB6F88), Color(0xFFFF7BA9), Color(0xFFD94A80)),
  lavender('Лаванда', Color(0xFFC3A0D8), Color(0xFFA67EBF), Color(0xFFC78BFF), Color(0xFF9C57DD)),
  iris('Ирис', Color(0xFFA3A6E2), Color(0xFF8084C6), Color(0xFF9A97FF), Color(0xFF6C67E0)),
  sky('Небо', Color(0xFF8FB8F0), Color(0xFF6C97D4), Color(0xFF63ADFF), Color(0xFF2F80DB)),
  water('Вода', Color(0xFF7FC4CE), Color(0xFF5AA5B1), Color(0xFF2CC8DC), Color(0xFF0799AD)),
  mint('Мята', Color(0xFF86D6C2), Color(0xFF5FB09C), Color(0xFF35DDB8), Color(0xFF0CAA88)),
  felt('Зелень', Color(0xFF8BD3A0), Color(0xFF64B37C), Color(0xFF52D47C), Color(0xFF1FA44C)),
  lime('Лайм', Color(0xFFBFD98A), Color(0xFF99B75F), Color(0xFFB4E33D), Color(0xFF84B00E));

  final String _title;
  String get title => tr(_title);
  final Color _soft;
  final Color _softShade;
  final Color _vivid;
  final Color _vividShade;
  const AppAccent(this._title, this._soft, this._softShade, this._vivid, this._vividShade);

  Color get color => AppColors.isVivid ? _vivid : _soft;
  Color get shade => AppColors.isVivid ? _vividShade : _softShade;

  /// The second colour until the person chooses another.
  AppAccent get pair => switch (this) {
    honey || rose || pomegranate || lime => water,
    water || sky || iris => honey,
    felt || apricot || sun => lavender,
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

  /// Full colours instead of the pastel ones.
  static bool isVivid = true;

  /// The ground takes a little of the main colour.
  static bool isTinted = false;

  /// The dark ground is black, for the screens that switch black off.
  static bool isBlack = false;

  static Color _pick(int light, int dark) => Color(isDark ? dark : light);

  static Color _ground(int light, int dark, int black, double tint) {
    final color = Color(isDark ? (isBlack ? black : dark) : light);
    return isTinted ? Color.alphaBlend(accent.color.withValues(alpha: tint), color) : color;
  }

  static const _vividOf = {
    0xFF8BD3A0: Color(0xFF52D47C),
    0xFF7FC4CE: Color(0xFF2CC8DC),
    0xFF9FA8DC: Color(0xFF8E9BFF),
    0xFFF0B04A: Color(0xFFFFB020),
    0xFFE58FA6: Color(0xFFFF7BA9),
    0xFFC3A0D8: Color(0xFFC78BFF),
    0xFFEC7A68: Color(0xFFFF6B5E),
    0xFFF6D27A: Color(0xFFFFD52E),
    0xFF9DB7BA: Color(0xFF84BAC6),
  };

  /// A built-in pastel colour as it is shown now. The others stay as chosen.
  static Color shown(Color color) => isVivid ? _vividOf[color.toARGB32()] ?? color : color;

  // Ground and surfaces
  static Color get background => _ground(0xFFFFFFFF, 0xFF161817, 0xFF000000, 0.09);
  static Color get surface => _ground(0xFFF2F4F3, 0xFF212423, 0xFF151716, 0.16);
  static Color get surfaceElevated => _ground(0xFFE3E7E5, 0xFF303433, 0xFF272A29, 0.20);
  static Color get surfaceSubtle => _ground(0xFFFFFFFF, 0xFF1C1F1E, 0xFF0D0F0E, 0.09);

  // Text
  static Color get textPrimary => _pick(0xFF1A1F1D, 0xFFF3F5F4);
  static Color get textLight => _pick(0xFF343B38, 0xFFDDE2E0);
  static Color get textSecondary => _pick(0xFF5B6561, 0xFFA5AEAA);
  static Color get textMuted => isTinted ? _pick(0xFF5F6965, 0xFFA0A9A5) : _pick(0xFF6C7672, 0xFF8E9793);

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
      Color.alphaBlend(second.color.withValues(alpha: isDark ? (isTinted ? 0.13 : 0.18) : 0.14), background);

  /// Text and icons on the accent.
  static const Color onHoney = Color(0xFF1A1F1D);

  /// A pastel colour of a category or an account, dark enough for the ground.
  static Color ink(Color color) {
    if (isDark) return color;
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness <= 0.33) return color;
    // Yellow and green are brighter than the rest at the same lightness.
    var lightness = 0.33;
    var dark = color;
    do {
      dark = hsl.withSaturation(hsl.saturation.clamp(0, 0.78)).withLightness(lightness).toColor();
      lightness -= 0.02;
    } while (dark.computeLuminance() > 0.13);
    return dark;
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
