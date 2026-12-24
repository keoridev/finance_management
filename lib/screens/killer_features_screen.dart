import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/glass_container.dart';
import '../widgets/surface_list.dart';
import 'ai_roast_screen.dart';
import 'receipt_scanner_screen.dart';

/// Helpers that work around the app: over the bank, over social networks,
/// with receipts and the clipboard.
class KillerFeaturesScreen extends StatefulWidget {
  final FinanceController controller;
  final NotificationController? notificationController;

  const KillerFeaturesScreen({
    super.key,
    required this.controller,
    this.notificationController,
  });

  @override
  State<KillerFeaturesScreen> createState() => _KillerFeaturesScreenState();
}

class _KillerFeaturesScreenState extends State<KillerFeaturesScreen>
    with WidgetsBindingObserver {
  bool _canDrawOverlays = false;
  bool _isScreenReadingEnabled = false;
  bool _socialBlockerEnabled = false;

  bool get _canShowOverlay => _canDrawOverlays || _isScreenReadingEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permissions are granted in the Android settings, outside the app
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final canDraw = await WidgetLaunchService.canDrawOverlays();
    final canRead = await WidgetLaunchService.isAccessibilityServiceEnabled();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _canDrawOverlays = canDraw;
      _isScreenReadingEnabled = canRead;
      _socialBlockerEnabled =
          prefs.getString('arc_social_blocker_mode') == 'always';
    });
  }

  /// Runs [change], or opens the permission screen when enabling without it.
  void _toggleOverlayFeature(bool enabled, void Function(bool) change) {
    if (enabled && !_canShowOverlay) {
      WidgetLaunchService.requestOverlayPermission();
      return;
    }
    change(enabled);
    setState(() {});
  }

  Future<void> _toggleSocialBlocker(bool enabled) async {
    if (enabled && !(_canDrawOverlays && _isScreenReadingEnabled)) {
      _showBlockerPermissions();
    }
    setState(() => _socialBlockerEnabled = enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('arc_social_blocker_mode', enabled ? 'always' : 'off');
    final goals = widget.controller.savingsGoals;
    await WidgetLaunchService.syncSocialBlocker(
      hasPenalty: widget.controller.isSocialBlockerActive,
      dreamGoal: goals.isEmpty
          ? FinanceController.noGoalTitle
          : goals.first.title,
      pullupsRequired: 20,
    );
  }

  void _showBlockerPermissions() {
    SheetFrame.show(
      context,
      title: 'Нужны разрешения',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Без них приложение не узнает, что открыта соцсеть, и не сможет '
            'показать паузу.',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          SurfaceList(
            children: [
              if (!_isScreenReadingEnabled)
                const SurfaceRow(
                  icon: Icons.accessibility_new_rounded,
                  title: 'Специальные возможности',
                  subtitle: 'Чтобы заметить запуск соцсети',
                  onTap: WidgetLaunchService.openAccessibilitySettings,
                ),
              if (!_canDrawOverlays)
                const SurfaceRow(
                  icon: Icons.layers_outlined,
                  title: 'Показ поверх других приложений',
                  subtitle: 'Чтобы показать окно с паузой',
                  onTap: WidgetLaunchService.requestOverlayPermission,
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _open(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return GlassBackgroundScaffold(
      appBar: AppBar(title: const Text('Помощники')),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            children: [
              const SectionTitle('Во время покупок'),
              if (!_canShowOverlay)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SurfaceList(
                    children: const [
                      SurfaceRow(
                        icon: Icons.layers_outlined,
                        iconColor: AppColors.primary,
                        title: 'Разрешите показ поверх приложений',
                        subtitle:
                            'Нужно для кнопки поверх банка и паузы перед переводом',
                        onTap: WidgetLaunchService.requestOverlayPermission,
                      ),
                    ],
                  ),
                ),
              SurfaceList(
                children: [
                  SurfaceRow.toggle(
                    icon: Icons.bubble_chart_outlined,
                    title: 'Кнопка поверх банка',
                    subtitle:
                        'Плавающая капибара в приложении банка: нажмите, чтобы '
                        'записать трату не выходя из банка',
                    value: controller.floatingCapyEnabled && _canShowOverlay,
                    onChanged: (enabled) => _toggleOverlayFeature(
                      enabled,
                      controller.toggleFloatingCapy,
                    ),
                  ),
                  SurfaceRow.toggle(
                    icon: Icons.pause_circle_outline_rounded,
                    title: 'Пауза перед переводом',
                    subtitle:
                        'При переводе от 50 сом приложение спросит, нужна ли '
                        'эта трата, и напомнит о цели',
                    value: controller.capybaraFilterEnabled && _canShowOverlay,
                    onChanged: (enabled) => _toggleOverlayFeature(
                      enabled,
                      controller.toggleCapybaraFilter,
                    ),
                  ),
                  SurfaceRow(
                    icon: Icons.receipt_long_outlined,
                    title: 'Сканер чеков',
                    subtitle: 'Снимите чек — позиции и сумма запишутся сами',
                    onTap: () =>
                        _open(ReceiptScannerScreen(controller: controller)),
                  ),
                  SurfaceRow(
                    icon: Icons.content_paste_rounded,
                    title: 'Сумма из сообщения',
                    subtitle:
                        'Скопируйте текст вроде «Закинь 1200 сом за обед» и '
                        'откройте приложение: оно предложит записать трату',
                    action: RowAction(
                      label: 'Скопировать пример',
                      onPressed: () {
                        Clipboard.setData(
                          const ClipboardData(text: 'Закинь 1200 сом за обед'),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Скопировано. Сверните приложение и откройте снова',
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SectionTitle('Дисциплина'),
              SurfaceList(
                children: [
                  SurfaceRow.toggle(
                    icon: Icons.timer_outlined,
                    title: 'Пауза в соцсетях',
                    subtitle:
                        'При открытии Instagram, TikTok, YouTube или X '
                        'появится напоминание о цели. Можно закрыть приложение '
                        'или взять ещё 15 минут',
                    value: _socialBlockerEnabled,
                    onChanged: _toggleSocialBlocker,
                  ),
                  const SurfaceRow(
                    icon: Icons.fitness_center_rounded,
                    title: 'Подтягивания за перерасход',
                    subtitle:
                        'Когда лимит на «Развлечения» превышен, приложение '
                        'предложит 25 подтягиваний, чтобы сохранить серию',
                  ),
                  SurfaceRow(
                    icon: Icons.local_fire_department_outlined,
                    title: 'Прожарка трат',
                    subtitle: 'Едкий разбор расходов за неделю',
                    onTap: () => _open(AIRoastScreen(controller: controller)),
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
