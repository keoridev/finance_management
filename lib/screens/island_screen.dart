import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../services/widget_launch_service.dart';
import '../theme/app_colors.dart';
import '../widgets/glass_container.dart';
import '../widgets/island_preview.dart';
import '../widgets/surface_list.dart';

/// Recorded payments at the camera of an Android phone.
class IslandScreen extends StatefulWidget {
  const IslandScreen({super.key});

  static void open(BuildContext context) =>
      Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => const IslandScreen()));

  @override
  State<IslandScreen> createState() => _IslandScreenState();
}

class _IslandScreenState extends State<IslandScreen> with WidgetsBindingObserver {
  bool _isOn = true;
  bool _asksCategory = true;

  /// The answer about the island of the phone, null until it is given.
  bool? _seen;

  /// A sample is on its way: the answer is asked for next.
  bool _isAsking = false;
  Map<String, bool>? _status;

  bool get _isPhoneUsed => _status?['phone'] ?? false;
  bool get _isPhoneOpen => _status?['open'] ?? false;
  bool get _isRefused => _status?['refused'] ?? false;
  bool get _needsPermission => _status != null && !_isPhoneUsed && !(_status!['canDraw'] ?? false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the settings of the phone.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final status = await WidgetLaunchService.islandStatus();
    if (!mounted) return;
    setState(() {
      _isOn = prefs.getBool(WidgetLaunchService.islandKey) ?? true;
      _asksCategory = prefs.getBool(WidgetLaunchService.askCategoryKey) ?? true;
      _seen = prefs.getBool(WidgetLaunchService.seenIslandKey);
      _status = status;
    });
  }

  Future<void> _turn(bool isOn) async {
    setState(() => _isOn = isOn);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WidgetLaunchService.islandKey, isOn);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(persist: false, content: Text(text)));

  Future<void> _ask(bool isOn) async {
    setState(() => _asksCategory = isOn);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WidgetLaunchService.askCategoryKey, isOn);
  }

  Future<void> _try(Future<bool> Function() sample) async {
    final isShown = await sample();
    if (!mounted) return;
    if (!isShown) return _say(tr('Сначала разрешите показ поверх других приложений'));
    if (_isPhoneUsed) _say(tr('Сверните приложение: сумма появится через 4 секунды'));
  }

  Future<void> _checkPhone() async {
    await WidgetLaunchService.requestNotificationPermission();
    final isSent = await WidgetLaunchService.checkPhoneIsland();
    if (!mounted || !isSent) return;
    setState(() => _isAsking = true);
    _say(tr('Сверните приложение: сумма появится через 4 секунды'));
  }

  Future<void> _answer(bool seen) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WidgetLaunchService.seenIslandKey, seen);
    if (!mounted) return;
    setState(() => _isAsking = false);
    await _load();
  }

  Future<void> _forceOwn(bool drawOwn) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WidgetLaunchService.seenIslandKey, !drawOwn);
    if (!mounted) return;
    setState(() => _isAsking = false);
    await _load();
  }

  Widget _buildPhone() {
    if (!_isPhoneOpen) {
      return SurfaceRow(
        icon: Icons.phone_android_rounded,
        title: tr('Островок телефона'),
        subtitle: tr('Если он есть, разрешите приложению живые уведомления'),
        action: RowAction(label: tr('Открыть настройки'), onPressed: WidgetLaunchService.openPhoneIslandSettings),
      );
    }
    final isAsking = _isAsking && !_isRefused;
    return SurfaceRow(
      icon: Icons.phone_android_rounded,
      title: isAsking ? tr('Сумма была в островке телефона?') : tr('Островок телефона'),
      subtitle: isAsking
          ? tr('Именно в самом островке, а не в списке уведомлений')
          : _isRefused || _seen == false
          ? tr('Телефон не пускает туда ARC Finance, поэтому островок рисует само приложение')
          : _seen == true
          ? tr('Телефон пускает туда ARC Finance')
          : tr('Проверьте, пускает ли он ARC Finance. Большинство телефонов пускает только избранные приложения'),
      action: isAsking
          ? Row(
              spacing: 24,
              children: [
                RowAction(label: tr('Да, была'), onPressed: () => _answer(true)),
                RowAction(label: tr('Нет'), onPressed: () => _answer(false)),
              ],
            )
          : RowAction(
              label: _seen == null && !_isRefused ? tr('Проверить') : tr('Проверить снова'),
              onPressed: _checkPhone,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GlassBackgroundScaffold(
      appBar: AppBar(title: Text(tr('Островок у камеры'))),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              IslandPreview(isOn: _isOn),
              const SizedBox(height: 14),
              Text(
                tr('Когда оплата из банка записалась, у камеры появится сумма. Нажмите, чтобы раскрыть, смахните вверх, чтобы убрать.'),
                style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              SurfaceList(
                children: [
                  SurfaceRow.toggle(
                    icon: Icons.camera_front_rounded,
                    title: tr('Показывать островок'),
                    subtitle: !_isOn
                        ? tr('Выключен. Об оплате расскажет обычное уведомление')
                        : _isPhoneUsed
                        ? tr('В островке самого телефона')
                        : tr('Рисует ARC Finance вокруг камеры'),
                    value: _isOn,
                    onChanged: _turn,
                    action: _isOn && !_needsPermission ? RowAction(label: tr('Попробовать'), onPressed: () => _try(WidgetLaunchService.tryIsland)) : null,
                  ),
                  if (_isOn && _needsPermission)
                    SurfaceRow(
                      icon: Icons.layers_outlined,
                      title: tr('Нужно разрешение'),
                      subtitle: tr('Разрешите показ поверх других приложений, иначе островку негде появиться'),
                      action: RowAction(
                        label: tr('Разрешить'),
                        onPressed: WidgetLaunchService.requestOverlayPermission,
                      ),
                    ),
                  if (_isOn && (_isPhoneOpen || (_status?['settings'] ?? false))) _buildPhone(),
                  SurfaceRow.toggle(
                    icon: Icons.help_outline_rounded,
                    title: tr('Спрашивать категорию'),
                    subtitle: _isOn
                        ? tr('Если не ясно, на что ушли деньги, выберите прямо в островке. Приложение открывать не нужно')
                        : tr('Если не ясно, на что ушли деньги, выберите прямо в уведомлении. Приложение открывать не нужно'),
                    value: _asksCategory,
                    onChanged: _ask,
                    action: _isOn && _asksCategory && !_needsPermission
                        ? RowAction(
                            label: tr('Посмотреть вопрос'),
                            onPressed: () => _try(WidgetLaunchService.tryCategoryQuestion),
                          )
                        : null,
                  ),
                  if (_isOn && _isPhoneOpen && !_isRefused && (_isPhoneUsed || _seen == false))
                    SurfaceRow.toggle(
                      icon: Icons.auto_awesome_motion_rounded,
                      title: tr('Рисовать свой'),
                      subtitle: tr('Включите, если в островке телефона ничего не появляется'),
                      value: !_isPhoneUsed,
                      onChanged: _forceOwn,
                    ),
                ],
              ),
              if (_isOn) ...[
                SectionTitle(tr('Почему не всегда в островке телефона')),
                Text(
                  tr('Своим островком распоряжается производитель телефона. Музыку, звонки и таймер он показывает сам, '
                      'а другие приложения пускает по своему списку. На многих телефонах без согласия производителя туда не попасть. '
                      'Поэтому ARC Finance умеет рисовать свой островок на том же месте.'),
                  style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
