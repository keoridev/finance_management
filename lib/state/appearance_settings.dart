import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../l10n/tr.dart';

/// Parts of the main screen under the balance.
enum HomeBlock {
  shortcuts('Быстрые платежи'),
  accounts('Банки и счета'),
  recent('Последние операции'),
  debts('Долги'),
  limits('Лимиты на месяц'),
  goals('Копилки'),
  subscriptions('Подписки');

  final String _title;
  String get title => tr(_title);
  const HomeBlock(this._title);
}

/// How the app looks: the accent, tyiyn in sums, the parts of the main screen.
class AppearanceSettings extends ChangeNotifier {
  AppearanceSettings._();
  static final AppearanceSettings instance = AppearanceSettings._();

  static const _groundKey = 'arc_ground';
  static const _accentKey = 'arc_accent';
  static const _secondKey = 'arc_second';
  static const _tyiynKey = 'arc_show_tyiyn';
  static const _sumsKey = 'arc_sums_hidden';
  static const _orderKey = 'arc_home_order';
  static const _hiddenKey = 'arc_home_hidden';
  static const _languageKey = 'arc_language';
  static const Set<HomeBlock> _hiddenByDefault = {
    HomeBlock.limits,
    HomeBlock.goals,
    HomeBlock.subscriptions,
  };

  AppGround _ground = AppGround.system;
  AppAccent _accent = AppAccent.honey;
  AppAccent? _second;
  bool _showTyiyn = true;
  bool _areSumsHidden = false;
  AppLanguage _language = AppLanguage.ru;
  List<HomeBlock> _order = HomeBlock.values;
  Set<HomeBlock> _hidden = _hiddenByDefault;

  AppGround get ground => _ground;
  AppAccent get accent => _accent;
  AppAccent get second => _second ?? _accent.pair;
  bool get showTyiyn => _showTyiyn;
  bool get areSumsHidden => _areSumsHidden;
  AppLanguage get language => _language;

  /// All the parts, the hidden ones too, in the order of the person.
  List<HomeBlock> get order => List.unmodifiable(_order);
  bool isVisible(HomeBlock block) => !_hidden.contains(block);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _ground = AppGround.values.asNameMap()[prefs.getString(_groundKey)] ?? AppGround.system;
    _accent = AppAccent.values.asNameMap()[prefs.getString(_accentKey)] ?? AppAccent.honey;
    _second = AppAccent.values.asNameMap()[prefs.getString(_secondKey)];
    _showTyiyn = prefs.getBool(_tyiynKey) ?? true;
    _areSumsHidden = prefs.getBool(_sumsKey) ?? false;
    _language = AppLanguage.values.asNameMap()[prefs.getString(_languageKey)] ?? _ofPhone;
    // The widgets and notifications read it from here.
    if (!prefs.containsKey(_languageKey)) await prefs.setString(_languageKey, _language.name);
    final byName = HomeBlock.values.asNameMap();
    final saved = [for (final name in prefs.getStringList(_orderKey) ?? <String>[]) ?byName[name]];
    // A part added by a newer version goes to the end.
    _order = {...saved, ...HomeBlock.values}.toList();
    final hidden = prefs.getStringList(_hiddenKey);
    _hidden = hidden == null ? _hiddenByDefault : {for (final name in hidden) ?byName[name]};
    _apply();
  }

  void setGround(AppGround value) {
    _ground = value;
    _changed();
  }

  /// The phone went from light to dark or back.
  void phoneBrightnessChanged() {
    if (_ground == AppGround.system) _apply();
  }

  /// Kyrgyz when the phone speaks it.
  static AppLanguage get _ofPhone =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ky' ? AppLanguage.ky : AppLanguage.ru;

  Future<void> setLanguage(AppLanguage value) async {
    _language = value;
    // First, because the widgets read it when they are told about the change.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, value.name);
    await _changed();
  }

  void setAccent(AppAccent value) {
    _accent = value;
    _changed();
  }

  void setSecond(AppAccent value) {
    _second = value;
    _changed();
  }

  void setShowTyiyn(bool value) {
    _showTyiyn = value;
    _changed();
  }

  void toggleSums() {
    _areSumsHidden = !_areSumsHidden;
    _changed();
  }

  void setVisible(HomeBlock block, bool isVisible) {
    _hidden = {..._hidden}..remove(block);
    if (!isVisible) _hidden.add(block);
    _changed();
  }

  void move(int from, int to) {
    final order = [..._order];
    order.insert(to, order.removeAt(from));
    _order = order;
    _changed();
  }

  void _apply() {
    AppColors.isDark = switch (_ground) {
      AppGround.light => false,
      AppGround.dark => true,
      AppGround.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark,
    };
    AppColors.accent = _accent;
    AppColors.second = second;
    AppLanguage.current = _language;
    CurrencyFormatter.showTyiyn = _showTyiyn;
    CurrencyFormatter.isHidden = _areSumsHidden;
    notifyListeners();
  }

  Future<void> _changed() async {
    _apply();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_groundKey, _ground.name);
    await prefs.setString(_accentKey, _accent.name);
    if (_second case final second?) await prefs.setString(_secondKey, second.name);
    await prefs.setBool(_tyiynKey, _showTyiyn);
    await prefs.setBool(_sumsKey, _areSumsHidden);
    await prefs.setString(_languageKey, _language.name);
    await prefs.setStringList(_orderKey, [for (final b in _order) b.name]);
    await prefs.setStringList(_hiddenKey, [for (final b in _hidden) b.name]);
  }
}
