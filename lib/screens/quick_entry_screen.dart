import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../services/widget_launch_service.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/glass_container.dart';
import '../widgets/shade_preview.dart';
import '../widgets/surface_list.dart';

/// Ways to write a purchase down without opening the app.
class QuickEntryScreen extends StatefulWidget {
  final NotificationController? reminders;

  const QuickEntryScreen({super.key, this.reminders});

  static void open(BuildContext context, {NotificationController? reminders}) => Navigator.of(context).push(
    CupertinoPageRoute<void>(builder: (_) => QuickEntryScreen(reminders: reminders)),
  );

  @override
  State<QuickEntryScreen> createState() => _QuickEntryScreenState();
}

class _QuickEntryScreenState extends State<QuickEntryScreen> {
  bool _hasLine = false;
  String _watch = 'none';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _hasLine = prefs.getBool(WidgetLaunchService.quickLineKey) ?? false);
    });
    WidgetLaunchService.watchStatus().then((status) {
      if (mounted) setState(() => _watch = status);
    });
  }

  Future<void> _addTile() async {
    final isAdded = await WidgetLaunchService.offerQuickTile();
    if (!mounted) return;
    if (isAdded) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(persist: false, content: Text(tr('Кнопка в шторке. Опустите её и попробуйте'))),
      );
      return;
    }
    SheetFrame.show<void>(
      context,
      title: tr('Как добавить кнопку'),
      child: Text(
        tr('Опустите шторку до конца и нажмите карандаш. Внизу найдите «Записать трату» и перетащите к остальным кнопкам.'),
        style: TextStyle(fontSize: 16, height: 1.45, color: AppColors.textPrimary),
      ),
    );
  }

  Future<void> _setLine(bool isOn) async {
    if (isOn) await WidgetLaunchService.requestNotificationPermission();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(WidgetLaunchService.quickLineKey, isOn);
    await WidgetLaunchService.setQuickLine(isOn);
    if (mounted) setState(() => _hasLine = isOn);
  }

  @override
  Widget build(BuildContext context) {
    final isIphone = defaultTargetPlatform == TargetPlatform.iOS;
    return GlassBackgroundScaffold(
      appBar: AppBar(title: Text(tr('Быстрая запись'))),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              const ShadePreview(),
              const SizedBox(height: 14),
              Text(
                tr('Приложение открывать не нужно. Категория и счёт определятся сами, запись можно сразу отменить.'),
                style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              SurfaceList(children: [...isIphone ? _iphone() : _android(), if (_watch != 'none') _watchRow()]),
            ],
          ),
        ),
      ),
    );
  }

  /// Shown only to those who have a watch.
  Widget _watchRow() => SurfaceRow(
    icon: Icons.watch_outlined,
    title: tr('Часы'),
    subtitle: _watch == 'app'
        ? tr('Связаны с телефоном. На руке видно, сколько можно в день, и трату можно сказать часам')
        : tr('Часы рядом, но ARC Finance на них ещё не установлено'),
  );

  List<Widget> _android() {
    final reminders = widget.reminders;
    return [
      SurfaceRow(
        icon: Icons.mic_none_rounded,
        title: tr('Кнопка в шторке'),
        subtitle: tr('Стоит рядом с Wi-Fi. Нажмите её и скажите: такси 200'),
        action: Wrap(
          spacing: 18,
          children: [
            RowAction(label: tr('Добавить кнопку'), onPressed: _addTile),
            RowAction(label: tr('Попробовать'), onPressed: WidgetLaunchService.openQuickRecord),
          ],
        ),
      ),
      SurfaceRow.toggle(
        icon: Icons.short_text_rounded,
        title: tr('Строка в шторке'),
        subtitle: tr('Уведомление без звука, которое не исчезает. Нажмите «Написать» и ответьте прямо в нём'),
        value: _hasLine,
        onChanged: _setLine,
      ),
      if (reminders != null)
        ListenableBuilder(
          listenable: reminders,
          builder: (context, _) => SurfaceRow.toggle(
            icon: Icons.edit_note_rounded,
            title: tr('Ответ на напоминание'),
            subtitle: tr('Каждый час спросит, не забыли ли вы что-то записать. Ответить можно в самом уведомлении'),
            value: reminders.hourlyReminderEnabled,
            onChanged: reminders.toggleHourlyReminder,
          ),
        ),
    ];
  }

  List<Widget> _iphone() => [
    SurfaceRow(
      icon: Icons.mic_none_rounded,
      title: 'Siri',
      subtitle: tr('Скажите: «Привет, Siri, запиши трату в ARC Finance». Siri спросит, на что, ответьте: такси 200'),
    ),
    SurfaceRow(
      icon: Icons.touch_app_outlined,
      title: tr('Кнопка действия'),
      subtitle: tr('Настройки, Кнопка действия, Быстрая команда, «Записать трату». Есть на iPhone 15 Pro и новее'),
    ),
    SurfaceRow(
      icon: Icons.phone_iphone_rounded,
      title: tr('Касание по крышке'),
      subtitle: tr('В «Командах» создайте команду с действием «Записать трату», затем выберите её в Настройках: Универсальный доступ, Касание, Касание задней панели'),
      action: RowAction(label: tr('Открыть «Команды»'), onPressed: WidgetLaunchService.openShortcuts),
    ),
  ];
}
