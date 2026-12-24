import 'package:flutter/material.dart';

/// The main colour of buttons and of the balance, with its darker shade.
enum AppAccent {
  honey('Мёд', Color(0xFFF0B04A), Color(0xFFD98F2B)),
  water('Вода', Color(0xFF7FC4CE), Color(0xFF5AA5B1)),
  felt('Зелень', Color(0xFF8BD3A0), Color(0xFF64B37C)),
  lavender('Лаванда', Color(0xFFC3A0D8), Color(0xFFA67EBF)),
  rose('Роза', Color(0xFFE58FA6), Color(0xFFCB6F88));

  final String title;
  final Color color;
  final Color shade;
  const AppAccent(this.title, this.color, this.shade);
}

/// Palette: the deep water of Issyk-Kul as the ground, capybara honey for
/// actions, and the colours of dyed felt for categories and states.
class AppColors {
  AppColors._();

  // Ground and surfaces
  static const Color background = Color(0xFF0E2429);
  static const Color surface = Color(0xFF17353C);
  static const Color surfaceElevated = Color(0xFF21454D);
  static const Color surfaceSubtle = Color(0xFF132D33);

  // Surface tints
  static const Color glassFill = Color(0xFF17353C);
  static const Color glassFillLight = Color(0x1AFFFFFF); // 10% white for highlight
  static const Color glassBorder = Color(0x1FFFFFFF); // 12% white crisp border
  static const Color glassBorderSubtle = Color(0x12FFFFFF); // 7% white

  // Accents
  static const Color iosBlue = Color(0xFF7FC4CE);
  static const Color iosGreen = Color(0xFF8BD3A0);
  static const Color iosRed = Color(0xFFEC7A68);
  static const Color iosOrange = Color(0xFFF0B04A);
  static const Color iosYellow = Color(0xFFF6D27A);
  static const Color iosPurple = Color(0xFFC3A0D8);
  static const Color iosIndigo = Color(0xFF9FA8DC);
  static const Color iosTeal = Color(0xFF7FC4CE);
  static const Color iosGray = Color(0xFF9DB7BA);

  // Text
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF9DB7BA);
  static const Color textMuted = Color(0xFF83A0A4);
  static const Color textLight = Color(0xFFE4EDEC);

  // Capybara honey
  /// Set by AppearanceSettings.
  static AppAccent accent = AppAccent.honey;
  static Color get capybaraAmber => accent.color;
  static const Color capybaraGold = Color(0xFFF5A623); // Golden caramel highlight
  static Color get capybaraCopper => accent.shade;
  static const Color capybaraDark = Color(0xFF17353C);
  static const Color capybaraGlow = Color(0x4DE09F3E); // Soft golden aura

  // Financial Accents (Primary is Capybara Amber)
  static Color get primary => accent.color;
  static const Color income = iosGreen;
  static const Color expense = iosRed;
  static const Color warning = capybaraGold;

  /// Text and icons on honey.
  static const Color onHoney = Color(0xFF0E2429);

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
  static const Color catOther = Color(0xFF9DB7BA);
}
