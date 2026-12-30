import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../services/widget_launch_service.dart';
import '../state/appearance_settings.dart';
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

  /// The answer about the island of the phone, null until it is given.
  bool? _seen;

  /// A sample is on its way: the answer is asked for next.
  bool _isAsking = false;
  int _hole = 0;
  int _shift = 0;
  bool _isFitting = false;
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
      _seen = prefs.getBool(WidgetLaunchService.seenIslandKey);
      _hole = prefs.getInt(WidgetLaunchService.islandHoleKey) ?? 0;
      _shift = prefs.getInt(WidgetLaunchService.islandShiftKey) ?? 0;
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

  bool get _asksCategory => AppearanceSettings.instance.asksCategory;

  void _ask(bool isOn) => setState(() => AppearanceSettings.instance.setAsksCategory(isOn));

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
    // The question must not be left under the words at the bottom.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _phoneRow.currentContext;
      if (row == null || !row.mounted) return;
      Scrollable.ensureVisible(row, alignment: 0.3, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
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

  /// Saves the hole and shows a sample right away: it is fitted by eye.
  Future<void> _fit({required int hole, required int shift}) async {
    setState(() {
      _hole = hole;
      _shift = shift;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(WidgetLaunchService.islandHoleKey, hole);
    await prefs.setInt(WidgetLaunchService.islandShiftKey, shift);
    await WidgetLaunchService.tryIsland();
  }

  Widget _slider(String label, String value, int now, int min, int max, ValueChanged<int> onMoved, ValueChanged<int> onSet) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: TextStyle(fontSize: 15, color: AppColors.textPrimary))),
                Text(value, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
              ],
            ),
            Slider(
              value: now.clamp(min, max).toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              activeColor: AppColors.primary,
              inactiveColor: AppColors.textSecondary.withValues(alpha: 0.25),
              label: value,
              semanticFormatterCallback: (_) => '$label, $value',
              onChanged: (v) => onMoved(v.round()),
              onChangeEnd: (v) => onSet(v.round()),
            ),
          ],
        ),
      );

  /// The phones of some makers tell a hole much bigger than the camera.
  Widget _buildFitting() => SurfaceRow(
    icon: Icons.straighten_rounded,
    title: tr('Подогнать под камеру'),
    subtitle: tr('Если вырез великоват или островок стоит не на месте. После каждого движения он покажется наверху'),
    action: !_isFitting
        ? RowAction(label: tr('Настроить'), onPressed: () => setState(() => _isFitting = true))
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _slider(
                tr('Размер выреза'),
                _hole == 0 ? tr('Как говорит телефон') : '$_hole',
                _hole == 0 ? 28 : _hole,
                12,
                56,
                (v) => setState(() => _hole = v),
                (v) => _fit(hole: v, shift: _shift),
              ),
              _slider(
                tr('Выше или ниже'),
                _shift > 0 ? '+$_shift' : '$_shift',
                _shift,
                -16,
                32,
                (v) => setState(() => _shift = v),
                (v) => _fit(hole: _hole, shift: v),
              ),
              if (_hole != 0 || _shift != 0)
                RowAction(label: tr('Вернуть как было'), onPressed: () => _fit(hole: 0, shift: 0)),
            ],
          ),
  );

  Future<void> _copyReport() async {
    final report = await WidgetLaunchService.islandReport();
    if (report == null || !mounted) return;
    await Clipboard.setData(ClipboardData(text: report));
    _say(tr('Отчёт скопирован, вставьте его в сообщение'));
  }

  final _phoneRow = GlobalKey();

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
      key: _phoneRow,
      icon: Icons.phone_android_rounded,
      title: isAsking ? tr('Сумма была в островке телефона?') : tr('Островок телефона'),
      subtitle: isAsking
          ? tr('Именно в самом островке, а не в списке уведомлений')
          : _isRefused || _seen == false
          ? tr('Телефон не пускает туда ARC Finance, поэтому островок рисует само приложение')
          : _seen == true
          ? tr('Телефон пускает туда ARC Finance')
          : _status?['vivo'] ?? false
          ? tr('vivo пускает туда только приложения, которые одобрила сама. Пока ARC Finance нет в её списке, островок рисует приложение')
          : tr('Проверьте, пускает ли он ARC Finance. Большинство телефонов пускает только избранные приложения'),
      action: isAsking
          ? Row(
              spacing: 24,
              children: [
                RowAction(label: tr('Да, была'), onPressed: () => _answer(true)),
                RowAction(label: tr('Нет'), onPressed: () => _answer(false)),
              ],
            )
          : Wrap(
              spacing: 24,
              children: [
                RowAction(
                  label: _seen == null && !_isRefused ? tr('Проверить') : tr('Проверить снова'),
                  onPressed: _checkPhone,
                ),
                // There the live notifications may be switched off for the app.
                if (_seen != true && (_status?['settings'] ?? false))
                  RowAction(label: tr('Открыть настройки'), onPressed: WidgetLaunchService.openPhoneIslandSettings),
              ],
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
                tr('Когда оплата из банка записалась, у камеры появится сумма. Нажмите, чтобы раскрыть, смахните вверх, чтобы убрать. Если место у камеры занято музыкой или звонком, он ненадолго появится ниже.'),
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
                  if (_isOn && !_isPhoneUsed && !_needsPermission) _buildFitting(),
                  if (_isOn)
                    SurfaceRow(
                      icon: Icons.content_copy_rounded,
                      title: tr('Островок ведёт себя не так'),
                      subtitle: tr('Пришлите отчёт разработчику. В нём модель телефона и размеры выреза, операций и сумм нет'),
                      action: RowAction(label: tr('Скопировать отчёт'), onPressed: _copyReport),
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
