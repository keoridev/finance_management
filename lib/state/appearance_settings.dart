import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_look.dart';
import '../models/holiday.dart';
import '../models/scene_moment.dart';
import '../theme/app_colors.dart';
import '../utils/clock.dart';
import '../utils/formatters.dart';
import '../l10n/tr.dart';
import '../widgets/capybara.dart';
import '../widgets/felt_ornament.dart';
import '../widgets/profile_scene.dart';

/// Parts of the main screen under the balance.
enum HomeBlock {
  shortcuts('Быстрые платежи'),
  accounts('Банки и счета'),
  envelopes('Конверты'),
  recent('Последние операции'),
  debts('Долги'),
  limits('Лимиты на месяц'),
  goals('Копилки'),
  subscriptions('Подписки');

  final String _title;
  String get title => tr(_title);
  const HomeBlock(this._title);
}

/// The top of the main screen.
enum HomeHeader {
  color('Цветная'),
  scene('Живой вид'),
  rug('Ковёр'),
  plain('Простая');

  final String _title;
  String get title => tr(_title);
  const HomeHeader(this._title);
}

/// How the app looks: the accent, tyiyn in sums, the parts of the main screen.
class AppearanceSettings extends ChangeNotifier {
  AppearanceSettings._();
  static final AppearanceSettings instance = AppearanceSettings._();

  static const _groundKey = 'arc_ground';
  static const _accentKey = 'arc_accent';
  static const islandColorKey = 'arc_island_color';
  static const _secondKey = 'arc_second';
  static const _tyiynKey = 'arc_show_tyiyn';
  static const _sumsKey = 'arc_sums_hidden';
  static const _orderKey = 'arc_home_order';
  static const _hiddenKey = 'arc_home_hidden';
  static const _languageKey = 'arc_language';
  static const _sceneKey = 'arc_scene';
  static const _clothesKey = 'arc_clothes';
  static const _nameKey = 'arc_person_name';
  static const patternKey = 'arc_pattern';
  static const liveSceneKey = 'arc_live_scene';
  static const headerKey = 'arc_home_header';
  static const swipeKey = 'arc_swipe_question';
  static const askCategoryKey = 'arc_ask_category';
  static const softKey = 'arc_soft_colors';
  static const tintedKey = 'arc_tinted_ground';
  static const blackKey = 'arc_black_ground';
  static const furKey = 'arc_fur';
  static const earnedKey = 'arc_earned';
  static const holidaysKey = 'arc_holidays';
  static const ownColorKey = 'arc_holiday_own_color';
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
  AppAccent get accent => _hasHolidayColors ? holiday!.accent : _accent;
  AppAccent get second => _hasHolidayColors ? holiday!.second : _second ?? _accent.pair;
  bool get showTyiyn => _showTyiyn;
  bool get areSumsHidden => _areSumsHidden;
  AppLanguage get language => _language;

  FeltPattern _pattern = FeltPattern.horns;
  FeltPattern get pattern => _pattern;

  void setPattern(FeltPattern value) {
    _pattern = value;
    _changed();
  }

  HomeHeader _header = HomeHeader.color;
  bool _isVivid = true;
  bool _isTinted = false;
  bool _isBlack = false;
  CapybaraFur _fur = CapybaraFur.brown;

  HomeHeader get header => _header;
  bool get isVivid => _isVivid;
  bool get isTinted => _isTinted;
  bool get isBlack => _isBlack;
  CapybaraFur get fur => _fur;

  void setHeader(HomeHeader value) {
    _header = value;
    _changed();
  }

  void setVivid(bool value) {
    _isVivid = value;
    _changed();
  }

  void setTinted(bool value) {
    _isTinted = value;
    _changed();
  }

  void setBlack(bool value) {
    _isBlack = value;
    _changed();
  }

  void setFur(CapybaraFur value) {
    _fur = value;
    _changed();
  }

  /// Everything that is only about beauty, at random and never the same again.
  /// Light or dark, the clothes and the parts of the screen stay.
  void shuffle(math.Random random) {
    T other<T>(List<T> values, T now) => ([...values]..remove(now))[random.nextInt(values.length - 1)];
    final main = other(AppAccent.values, accent);
    _header = other([HomeHeader.color, HomeHeader.scene, HomeHeader.rug], _header);
    _fur = other(CapybaraFur.values, _fur);
    _setAll(main, other(AppAccent.values, main), other(Scenery.values, _scene), other(FeltPattern.values, _pattern));
  }

  /// The ready one the app looks like now, or null for a mix of the person's own.
  AppLook? get look => AppLook.values
      .where((l) => l.accent == accent && l.second == second && l.scene == _scene && l.pattern == _pattern)
      .firstOrNull;

  void setLook(AppLook value) => _setAll(value.accent, value.second, value.scene, value.pattern);

  /// Puts back what [setLook] or [shuffle] will change.
  VoidCallback get undoLook {
    final (accent, second, scene, pattern, header, fur) = (_accent, _second, _scene, _pattern, _header, _fur);
    return () {
      _header = header;
      _fur = fur;
      _setAll(accent, second, scene, pattern);
    };
  }

  void _setAll(AppAccent accent, AppAccent? second, Scenery scene, FeltPattern pattern) {
    if (_hasHolidayColors) _ownColorIn = _holidayName;
    _accent = accent;
    _second = second;
    _scene = scene;
    _pattern = pattern;
    _changed();
  }

  Scenery _scene = Scenery.mountains;
  bool _isSceneLive = true;
  bool _asksOnSwipe = true;

  /// Whether a swipe over an operation asks before it archives or repeats it.
  bool get asksOnSwipe => _asksOnSwipe;

  void setAsksOnSwipe(bool value) {
    _asksOnSwipe = value;
    _changed();
  }

  bool _asksCategory = true;

  /// Whether the island asks what the money went for when the app cannot tell.
  bool get asksCategory => _asksCategory;

  void setAsksCategory(bool value) {
    _asksCategory = value;
    _changed();
  }

  /// Whether the land in the profile follows the clock and moves.
  bool get isSceneLive => _isSceneLive;

  void setSceneLive(bool value) {
    _isSceneLive = value;
    _changed();
  }

  /// The light over the land now.
  SceneMoment get sceneMoment => _isSceneLive
      ? SceneMoment.at(Clock.now())
      // The capybara sleeps at night anyway.
      : Clock.isBedtime
      ? SceneMoment.stillNight
      : SceneMoment.still;

  Set<CapybaraItem> _clothes = const {CapybaraItem.mandarin};
  Set<CapybaraItem> _earned = const {};
  int _calmDays = 0;
  String _name = '';

  bool _hasHolidays = true;

  /// The holiday during which the person has chosen a colour of their own.
  String _ownColorIn = '';
  Holiday? _shownHoliday;

  bool get hasHolidays => _hasHolidays;

  /// What to dress the app up for today.
  Holiday? get holiday => _hasHolidays ? Holiday.on(Clock.now()) : null;

  /// New Year takes the end of one year and the beginning of the next.
  String get _holidayName {
    final now = Clock.now();
    return '${holiday?.name}${now.month == 12 ? now.year + 1 : now.year}';
  }

  bool get _hasHolidayColors => holiday != null && _ownColorIn != _holidayName;

  void setHolidays(bool value) {
    _hasHolidays = value;
    _changed();
  }

  /// The app was opened again, maybe on another day.
  void dayChanged() {
    if (holiday != _shownHoliday) _apply();
  }

  /// What is behind the capybara in the profile, and what it wears.
  Scenery get scene => _scene;
  Set<CapybaraItem> get clothes => _clothes;

  /// How the person wants to be called; may be empty.
  String get name => _name;

  void setScene(Scenery value) {
    _scene = value;
    _changed();
  }

  bool isOpen(CapybaraItem item) => !item.isEarned || _earned.contains(item);

  /// How many days in a row there was no extra spending.
  int get calmDays => _calmDays;

  /// Tells what the person has reached and gives out the clothes for it. What is
  /// earned stays, also when the days start anew. Returns the new ones.
  List<CapybaraItem> reach({required int calmDays, required bool hasFullGoal}) {
    _calmDays = calmDays;
    final now = [
      if (calmDays >= CapybaraItem.tebeteyDays) CapybaraItem.tebetey,
      if (hasFullGoal) CapybaraItem.chapan,
    ].where((item) => !_earned.contains(item)).toList();
    if (now.isNotEmpty) {
      _earned = {..._earned, ...now};
      _changed();
    }
    return now;
  }

  /// Puts it on or takes it off. There is one place on the head.
  void toggleItem(CapybaraItem item) {
    if (!isOpen(item)) return;
    if (_clothes.contains(item)) {
      _clothes = {..._clothes}..remove(item);
    } else {
      _clothes = {for (final c in _clothes) if (!(c.isOnHead && item.isOnHead)) c, item};
    }
    _changed();
  }

  void setName(String value) {
    _name = value.trim();
    _changed();
  }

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
    _scene = Scenery.values.asNameMap()[prefs.getString(_sceneKey)] ?? Scenery.mountains;
    _isSceneLive = prefs.getBool(liveSceneKey) ?? true;
    _asksOnSwipe = prefs.getBool(swipeKey) ?? true;
    _asksCategory = prefs.getBool(askCategoryKey) ?? true;
    _pattern = FeltPattern.values.asNameMap()[prefs.getString(patternKey)] ?? FeltPattern.horns;
    _header = HomeHeader.values.asNameMap()[prefs.getString(headerKey)] ?? HomeHeader.color;
    _isVivid = !(prefs.getBool(softKey) ?? false);
    _isTinted = prefs.getBool(tintedKey) ?? false;
    _isBlack = prefs.getBool(blackKey) ?? false;
    _fur = CapybaraFur.values.asNameMap()[prefs.getString(furKey)] ?? CapybaraFur.brown;
    final items = CapybaraItem.values.asNameMap();
    _clothes = {for (final name in prefs.getStringList(_clothesKey) ?? ['mandarin']) ?items[name]};
    _earned = {for (final name in prefs.getStringList(earnedKey) ?? <String>[]) ?items[name]};
    _name = prefs.getString(_nameKey) ?? '';
    _hasHolidays = prefs.getBool(holidaysKey) ?? true;
    _ownColorIn = prefs.getString(ownColorKey) ?? '';
    final byName = HomeBlock.values.asNameMap();
    final saved = [for (final name in prefs.getStringList(_orderKey) ?? <String>[]) ?byName[name]];
    _order = saved.toSet().toList();
    // A part added by a newer version stands after the one it follows here.
    for (final (i, block) in HomeBlock.values.indexed) {
      if (_order.contains(block)) continue;
      _order.insert(i == 0 ? 0 : _order.indexOf(HomeBlock.values[i - 1]) + 1, block);
    }
    final hidden = prefs.getStringList(_hiddenKey);
    _hidden = hidden == null ? _hiddenByDefault : {for (final name in hidden) ?byName[name]};
    _apply();
    await _tellIsland(prefs);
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
    if (_hasHolidayColors) _ownColorIn = _holidayName;
    _accent = value;
    _changed();
  }

  void setSecond(AppAccent value) {
    if (_hasHolidayColors) {
      // The main colour stays as it is seen now.
      _accent = accent;
      _ownColorIn = _holidayName;
    }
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
    _shownHoliday = holiday;
    AppColors.accent = accent;
    AppColors.second = second;
    AppColors.isVivid = _isVivid;
    AppColors.isTinted = _isTinted;
    AppColors.isBlack = _isBlack;
    CapybaraFur.current = _fur;
    FeltPattern.current = _pattern;
    AppLanguage.current = _language;
    CurrencyFormatter.showTyiyn = _showTyiyn;
    CurrencyFormatter.isHidden = _areSumsHidden;
    notifyListeners();
  }

  /// The island at the camera is drawn while the app is closed.
  static Future<void> _tellIsland(SharedPreferences prefs) async {
    final color = AppColors.primary.toARGB32();
    if (prefs.getInt(islandColorKey) != color) await prefs.setInt(islandColorKey, color);
  }

  Future<void> _changed() async {
    _apply();
    final prefs = await SharedPreferences.getInstance();
    await _tellIsland(prefs);
    await prefs.setString(_groundKey, _ground.name);
    await prefs.setString(_accentKey, _accent.name);
    if (_second case final second?) {
      await prefs.setString(_secondKey, second.name);
    } else {
      await prefs.remove(_secondKey);
    }
    await prefs.setBool(_tyiynKey, _showTyiyn);
    await prefs.setBool(_sumsKey, _areSumsHidden);
    await prefs.setString(_languageKey, _language.name);
    await prefs.setString(_sceneKey, _scene.name);
    await prefs.setBool(liveSceneKey, _isSceneLive);
    await prefs.setBool(swipeKey, _asksOnSwipe);
    await prefs.setBool(askCategoryKey, _asksCategory);
    await prefs.setString(patternKey, _pattern.name);
    await prefs.setString(headerKey, _header.name);
    await prefs.setBool(softKey, !_isVivid);
    await prefs.setBool(tintedKey, _isTinted);
    await prefs.setBool(blackKey, _isBlack);
    await prefs.setString(furKey, _fur.name);
    await prefs.setStringList(_clothesKey, [for (final c in _clothes) c.name]);
    await prefs.setStringList(earnedKey, [for (final c in _earned) c.name]);
    await prefs.setString(_nameKey, _name);
    await prefs.setBool(holidaysKey, _hasHolidays);
    await prefs.setString(ownColorKey, _ownColorIn);
    await prefs.setStringList(_orderKey, [for (final b in _order) b.name]);
    await prefs.setStringList(_hiddenKey, [for (final b in _hidden) b.name]);
  }
}
