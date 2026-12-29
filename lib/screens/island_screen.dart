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
  bool _isOwn = false;
  Map<String, bool>? _status;

  bool get _hasPhoneIsland => _status?['phone'] ?? false;
  bool get _isPhoneUsed => _hasPhoneIsland && !_isOwn;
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
      _isOwn = prefs.getBool(WidgetLaunchService.ownIslandKey) ?? false;
      _status = status;
    });
  }

  Future<void> _set(String key, bool value) async {
    setState(() => key == WidgetLaunchService.islandKey ? _isOn = value : _isOwn = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _try() async {
    if (_isPhoneUsed) await WidgetLaunchService.requestNotificationPermission();
    final isShown = await WidgetLaunchService.tryIsland();
    if (!mounted) return;
    if (!isShown) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(persist: false, content: Text(tr('Сначала разрешите показ поверх других приложений'))),
      );
    }
    // The phone may have refused meanwhile.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted) await _load();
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
                    onChanged: (value) => _set(WidgetLaunchService.islandKey, value),
                    action: _isOn && !_needsPermission ? RowAction(label: tr('Попробовать'), onPressed: _try) : null,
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
                  if (_isOn && _hasPhoneIsland)
                    SurfaceRow.toggle(
                      icon: Icons.brush_outlined,
                      title: tr('Рисовать свой'),
                      subtitle: tr('Включите, если в островке телефона ничего не появляется'),
                      value: _isOwn,
                      onChanged: (value) => _set(WidgetLaunchService.ownIslandKey, value),
                    ),
                  if (_isOn && !_hasPhoneIsland && (_status?['settings'] ?? false))
                    SurfaceRow(
                      icon: Icons.phone_android_rounded,
                      title: tr('Островок телефона'),
                      subtitle: tr('Если он есть, разрешите приложению живые уведомления'),
                      action: RowAction(
                        label: tr('Открыть настройки'),
                        onPressed: WidgetLaunchService.openPhoneIslandSettings,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
