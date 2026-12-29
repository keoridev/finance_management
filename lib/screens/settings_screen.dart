import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../models/transaction_type.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/pay_day_sheet.dart';
import '../widgets/add_bank_account_modal.dart';
import '../widgets/create_category_modal.dart';
import '../widgets/currency_rates_card.dart';
import '../widgets/capybara.dart';
import '../widgets/glass_container.dart';
import '../widgets/edit_account_modal.dart';
import '../widgets/surface_list.dart';
import '../widgets/ios_home_widget_preview.dart';
import '../widgets/widget_installation_guide_modal.dart';
import '../state/app_lock.dart';
import '../widgets/export_sheet.dart';
import 'help_screen.dart';
import 'island_screen.dart';
import 'killer_features_screen.dart';
import 'mbank_sync_screen.dart';
import 'quick_entry_screen.dart';
import 'receipt_scanner_screen.dart';
import 'security_screen.dart';
import 'recurring_payments_screen.dart';
import 'backup_screen.dart';
import 'splash_screen.dart';
import 'statement_screen.dart';
import 'appearance_screen.dart';
import 'archived_transactions_screen.dart';
import '../services/backup_service.dart';
import '../services/ai_roast_service.dart';
import '../services/merchant_memory_service.dart';
import '../services/smart_categories.dart';
import '../services/widget_launch_service.dart';
import '../l10n/tr.dart';

/// One line of the settings: opens something, or is a switch.
class _Item {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool? value;
  final ValueChanged<bool>? onChanged;

  /// Other words people may look for it by, in both languages. Never shown.
  final String words;

  const _Item({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.value,
    this.onChanged,
    this.words = '',
  });

  Widget row() => value == null
      ? SurfaceRow(icon: icon, title: title, subtitle: subtitle, onTap: onTap)
      : SurfaceRow.toggle(icon: icon, title: title, subtitle: subtitle, value: value!, onChanged: onChanged);

  bool matches(List<String> query) {
    final all = _plain('$title $subtitle $words');
    return query.every(all.contains);
  }

  static String _plain(String text) => text.toLowerCase().replaceAll('ё', 'е');
}

class _Group {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<_Item> items;

  /// The group has a screen of its own; [items] are only for the search.
  final VoidCallback? open;

  const _Group({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.items,
    this.open,
  });
}

/// A short list of groups, each on its own page, and a search over all of them.
class SettingsScreen extends StatefulWidget {
  final FinanceController controller;
  final NotificationController? notificationController;

  const SettingsScreen({
    super.key,
    required this.controller,
    this.notificationController,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  final TextEditingController _search = TextEditingController();

  /// Null while it is not known.
  final ValueNotifier<bool?> _canNotify = ValueNotifier(null);
  final ValueNotifier<bool?> _readsBanks = ValueNotifier(null);

  FinanceController get controller => widget.controller;
  NotificationController? get _reminders => widget.notificationController;

  late final Listenable _changes = Listenable.merge([
    controller,
    AppearanceSettings.instance,
    AppLock.instance,
    BackupService.instance,
    _reminders,
    _canNotify,
    _readsBanks,
    _search,
  ]);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    _canNotify.dispose();
    _readsBanks.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permissions are given in the settings of the phone.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final canNotify = await WidgetLaunchService.hasNotificationPermission();
    final reads =
        await WidgetLaunchService.isNotificationListenerEnabled() ||
        await WidgetLaunchService.isAccessibilityServiceEnabled();
    if (!mounted) return;
    _canNotify.value = canNotify;
    _readsBanks.value = reads;
  }

  List<_Group> _groups(BuildContext context) {
    void open(Widget screen) => Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => screen));
    final isIphone = defaultTargetPlatform == TargetPlatform.iOS;
    final reminders = _reminders;
    final lastCopy = BackupService.instance.last;
    return [
      _Group(
        icon: Icons.lock_outline_rounded,
        title: tr('Вход и защита'),
        subtitle: SecurityScreen.state,
        open: () => SecurityScreen.open(context),
        items: [
          _Item(
            icon: Icons.lock_outline_rounded,
            title: tr('Код для входа'),
            subtitle: SecurityScreen.state,
            words: 'пароль пин pin замок блокировка отпечаток палец лицо face id сырсөз кулпу манжа жүз',
            onTap: () => SecurityScreen.open(context),
          ),
          _Item(
            icon: Icons.visibility_off_outlined,
            title: tr('Скрыть суммы'),
            subtitle: tr('Вместо денег звёздочки: в приложении, на виджетах и в напоминаниях'),
            value: AppearanceSettings.instance.areSumsHidden,
            onChanged: (_) => AppearanceSettings.instance.toggleSums(),
          ),
        ],
      ),
      _Group(
        icon: Icons.account_balance_rounded,
        title: tr('Банки и счета'),
        subtitle: tr('Остатки, запись платежей из банка, выписка'),
        items: [
          _Item(
            icon: Icons.credit_card_rounded,
            title: tr('Мои счета'),
            subtitle: tr('Добавить, переименовать или исправить остаток. Сейчас: {0}', [controller.accounts.length]),
            words: 'карта наличные баланс удалить счёт накталай калдык',
            onTap: () => _showAccountsModal(context),
          ),
          _Item(
            icon: Icons.sync_alt_rounded,
            title: tr('Запись платежей из банка'),
            subtitle: isIphone
                ? tr('Через «Команды»: касание по крышке, Apple Pay, SMS')
                : _readsBanks.value ?? false
                ? tr('Включена. Оплаты и остаток записываются сами')
                : tr('Выключена. Включите, чтобы не записывать оплаты руками'),
            words: 'синхронизация чтение mbank bakai optima simbank уведомления чек билдирме',
            onTap: () => open(MBankSyncScreen(controller: controller)),
          ),
          _Item(
            icon: Icons.receipt_long_outlined,
            title: tr('Загрузить выписку банка'),
            subtitle: tr('Файл PDF из приложения банка: добавятся все операции сразу'),
            onTap: () => StatementScreen.pick(context, controller),
          ),
        ],
      ),
      _Group(
        icon: Icons.payments_outlined,
        title: tr('Деньги и планы'),
        subtitle: tr('Категории, день зарплаты, подписки, курсы валют'),
        items: [
          _Item(
            icon: Icons.category_rounded,
            title: tr('Категории'),
            subtitle: tr('На что вы тратите: еда, дорога, свои. Сейчас: {0}', [
              controller.categories.where((c) => c.type == TransactionType.expense).length,
            ]),
            onTap: () => _showCategoriesModal(context),
          ),
          _Item(
            icon: Icons.storefront_outlined,
            title: tr('Угадывать категорию'),
            subtitle: tr('Даже для незнакомого магазина, по названию. Ваши исправления запоминаются. Магазинов выучено: {0}', [
              MerchantMemoryService.learnedCount,
            ]),
            words: 'умные автоматически акылдуу',
            value: SmartCategories.isOn,
            onChanged: (v) async {
              await MerchantMemoryService.setSmart(v);
              if (mounted) setState(() {});
            },
          ),
          _Item(
            icon: Icons.event_available_outlined,
            title: tr('День зарплаты'),
            subtitle: PayDaySheet.label(controller.payDays) ?? tr('До него считается, сколько можно тратить в день'),
            words: 'аванс айлык маяна',
            onTap: () => PayDaySheet.show(context, controller),
          ),
          _Item(
            icon: Icons.autorenew_rounded,
            title: tr('Подписки и регулярные платежи'),
            subtitle: controller.recurringPayments.isEmpty
                ? tr('Интернет, связь, аренда, кредит. Приложение напомнит заранее')
                : tr('Всего: {0}', [controller.recurringPayments.length]),
            words: 'кредит аренда интернет насыя ижара',
            onTap: () => RecurringPaymentsScreen.open(context, controller),
          ),
          _Item(
            icon: Icons.savings_outlined,
            title: tr('Округление в копилку'),
            subtitle: tr('Записали трату 430 сом, ещё 70 уйдёт в первую копилку. Только для трат, записанных вручную'),
            words: 'сдача кайтарым',
            value: controller.smartRoundUpEnabled,
            onChanged: controller.toggleSmartRoundUp,
          ),
          _Item(
            icon: Icons.currency_exchange_rounded,
            title: tr('Курсы валют'),
            subtitle: tr('Официальные курсы НБКР и перевод в сомы'),
            words: 'доллар рубль евро тенге конвертер сом которуу',
            onTap: () => SheetFrame.show<void>(
              context,
              title: tr('Курсы валют'),
              child: CurrencyRatesCard(controller: controller),
            ),
          ),
        ],
      ),
      _Group(
        icon: Icons.notifications_none_rounded,
        title: tr('Напоминания'),
        subtitle: tr('О чём и когда напоминать'),
        items: [
          if (_canNotify.value == false)
            _Item(
              icon: Icons.notifications_off_outlined,
              title: tr('Разрешите уведомления'),
              subtitle: tr('Сейчас телефон их не показывает, поэтому напоминания не приходят'),
              onTap: () async {
                await WidgetLaunchService.requestNotificationPermission();
                await _refresh();
              },
            ),
          if (reminders != null) ...[
            _Item(
              icon: Icons.edit_note_rounded,
              title: tr('Записать траты'),
              subtitle: tr('Каждый час спросит, не забыли ли вы что-то записать'),
              value: reminders.hourlyReminderEnabled,
              onChanged: reminders.toggleHourlyReminder,
            ),
            _Item(
              icon: Icons.grid_view_rounded,
              title: tr('Отметить день без лишних трат'),
              subtitle: tr('В 21:00, если день ещё не отмечен'),
              value: reminders.winterArcReminderEnabled,
              onChanged: reminders.toggleWinterArcReminder,
            ),
            _Item(
              icon: Icons.star_outline_rounded,
              title: tr('Отложить на цель'),
              subtitle: tr('Каждый день в 19:00'),
              value: reminders.dreamSavingsReminderEnabled,
              onChanged: reminders.toggleDreamSavingsReminder,
            ),
          ],
          _Item(
            icon: Icons.event_repeat_rounded,
            title: tr('Скорое списание'),
            subtitle: tr('Заранее скажет о подписке или платеже'),
            value: controller.paymentWarnings.isOn,
            onChanged: (isOn) {
              if (isOn) WidgetLaunchService.requestNotificationPermission();
              controller.warnAboutPayments(isOn);
            },
          ),
          _Item(
            icon: Icons.pets_rounded,
            title: tr('Советы капибары'),
            subtitle: tr('Короткая подсказка о деньгах при открытии приложения'),
            value: controller.capybaraWidgetEnabled,
            onChanged: controller.toggleCapybaraWidget,
          ),
        ],
      ),
      _Group(
        icon: Icons.palette_outlined,
        title: tr('Вид приложения'),
        subtitle: tr('Цвета, язык, виджеты на рабочем столе'),
        items: [
          _Item(
            icon: Icons.palette_outlined,
            title: tr('Оформление'),
            subtitle: tr('Готовые темы, цвета, узор, шапка, порядок на главном экране'),
            words: 'тёмная тема иконка тыйын фон караңгы түс белги',
            onTap: () => open(const AppearanceScreen()),
          ),
          // In both languages, to be found by anyone.
          _Item(
            icon: Icons.translate_rounded,
            title: 'Тил / Язык',
            subtitle: AppearanceSettings.instance.language.label,
            onTap: () => _chooseLanguage(context),
          ),
          _Item(
            icon: Icons.widgets_outlined,
            title: tr('Виджеты на рабочий стол'),
            subtitle: tr('Баланс и быстрые траты, не открывая приложение'),
            onTap: () => _showWidgetsModal(context),
          ),
          _Item(
            icon: Icons.add_to_home_screen_rounded,
            title: tr('Как поставить виджет'),
            subtitle: tr('Шаги для Android и iPhone'),
            onTap: () => WidgetInstallationGuideModal.show(context),
          ),
          _Item(
            icon: Icons.play_circle_outline_rounded,
            title: tr('Посмотреть заставку'),
            subtitle: tr('Капибара и мандарин, как при запуске'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => SplashScreen(controller: controller)),
            ),
          ),
        ],
      ),
      _Group(
        icon: Icons.tune_rounded,
        title: tr('Помощники'),
        subtitle: tr('Быстрая запись, сканер чеков, пауза перед тратой'),
        items: [
          _Item(
            icon: Icons.bolt_rounded,
            title: tr('Быстрая запись'),
            subtitle: tr('Голосом или из шторки, не открывая приложение'),
            words: 'siri шторка голос микрофон уведомление плитка үн айтуу',
            onTap: () => QuickEntryScreen.open(context, reminders: reminders),
          ),
          if (!isIphone)
            _Item(
              icon: Icons.camera_front_rounded,
              title: tr('Островок у камеры'),
              subtitle: tr('Показывает оплату вокруг камеры и спрашивает категорию'),
              words: 'dynamic island динамический остров камера вырез шторка категория аралча',
              onTap: () => IslandScreen.open(context),
            )
          else
            _Item(
              icon: Icons.help_outline_rounded,
              title: tr('Спрашивать категорию'),
              subtitle: tr('Если не ясно, на что ушли деньги, выберите в Dynamic Island или на заблокированном экране'),
              words: 'dynamic island динамический остров долг разделить счёт аралча',
              value: AppearanceSettings.instance.asksCategory,
              onChanged: AppearanceSettings.instance.setAsksCategory,
            ),
          _Item(
            icon: Icons.swipe_rounded,
            title: tr('Спрашивать при свайпе'),
            subtitle: tr('Перед тем как удалить операцию свайпом влево или повторить свайпом вправо'),
            words: 'подтверждение смахнуть удалить повторить ырастоо',
            value: AppearanceSettings.instance.asksOnSwipe,
            onChanged: AppearanceSettings.instance.setAsksOnSwipe,
          ),
          _Item(
            icon: Icons.tune_rounded,
            title: tr('Паузы и кнопка поверх банка'),
            subtitle: tr('Пауза перед переводом и в соцсетях, прожарка трат'),
            words: 'instagram tiktok youtube блокировка поверх окон тыныгуу',
            onTap: () => open(KillerFeaturesScreen(controller: controller, notificationController: reminders)),
          ),
          _Item(
            icon: Icons.document_scanner_outlined,
            title: tr('Сканер чеков'),
            subtitle: tr('Снимите чек, и покупки запишутся сами. Работает без интернета'),
            words: 'камера фото сүрөт',
            onTap: () => open(ReceiptScannerScreen(controller: controller)),
          ),
          _Item(
            icon: Icons.key_rounded,
            title: tr('Ключ Gemini'),
            subtitle: tr('Нужен только «Прожарке трат». Всё остальное работает без него'),
            words: 'api google ии',
            onTap: () => _showApiKeyModal(context),
          ),
        ],
      ),
      _Group(
        icon: Icons.save_outlined,
        title: tr('Копия и данные'),
        subtitle: lastCopy == null ? tr('Копии пока нет. Без неё записи не вернуть') : BackupScreen.when(lastCopy),
        items: [
          _Item(
            icon: Icons.save_outlined,
            title: tr('Резервная копия'),
            subtitle: BackupScreen.when(lastCopy),
            words: 'восстановить перенести новый телефон backup калыбына келтирүү көчүрмө',
            onTap: () => BackupScreen.open(context, controller),
          ),
          _Item(
            icon: Icons.table_chart_outlined,
            title: tr('Выгрузить в Excel'),
            subtitle: tr('Операции, месяцы и категории одной таблицей'),
            onTap: () => ExportSheet.show(context, controller),
          ),
          _Item(
            icon: Icons.inventory_2_outlined,
            title: tr('Удалённые операции'),
            subtitle: tr('Здесь их можно вернуть. Сейчас: {0}', [controller.archivedTransactions.length]),
            words: 'архив корзина жок кылынган',
            onTap: () => open(ArchivedTransactionsScreen(controller: controller)),
          ),
          _Item(
            icon: Icons.delete_outline_rounded,
            title: tr('Удалить все записи'),
            subtitle: tr('Операции, счета и цели. Перед этим приложение переспросит'),
            words: 'сбросить очистить тазалоо өчүрүү',
            onTap: () => _confirmResetData(context),
          ),
        ],
      ),
    ];
  }

  void _openGroup(BuildContext context, int index) {
    final own = _groups(context)[index].open;
    if (own != null) return own();
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: _changes,
          builder: (context, _) {
            final group = _groups(context)[index];
            return GlassBackgroundScaffold(
              appBar: AppBar(title: Text(group.title)),
              child: _page([
                SurfaceList(children: [for (final item in group.items) item.row()]),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _page(List<Widget> children) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 580),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: children,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) {
      final groups = _groups(context);
      final query = _Item._plain(_search.text).split(' ').where((word) => word.isNotEmpty).toList();
      final found = query.isEmpty
          ? const <_Item>[]
          : [
              for (final group in groups)
                for (final item in group.items)
                  if (item.matches(query)) item,
            ];
      return GlassBackgroundScaffold(
        appBar: AppBar(title: Text(tr('Настройки'))),
        child: _page([
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            style: TextStyle(fontSize: 16, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: tr('Найти настройку'),
              prefixIcon: Icon(Icons.search_rounded, color: AppColors.textSecondary),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: tr('Стереть'),
                      icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
                      onPressed: _search.clear,
                    ),
            ),
          ),
          const SizedBox(height: 10),
          if (query.isEmpty) ...[
            SurfaceList(
              children: [
                SurfaceRow(
                  icon: Icons.help_outline_rounded,
                  title: tr('Как всё работает'),
                  subtitle: tr('Коротко и простыми словами: остаток, конверты, копилка'),
                  onTap: () => HelpScreen.open(context, controller),
                ),
                for (final (i, group) in groups.indexed)
                  SurfaceRow(
                    icon: group.icon,
                    title: group.title,
                    subtitle: group.subtitle,
                    onTap: () => _openGroup(context, i),
                  ),
              ],
            ),
            const SizedBox(height: 30),
            Center(child: Capybara(size: 72, clothes: AppearanceSettings.instance.clothes)),
            const SizedBox(height: 8),
            Text(
              'ARC Finance 2.4.0',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ] else if (found.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                tr('Такого нет. Попробуйте другое слово, например «язык» или «копия».'),
                style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.textSecondary),
              ),
            )
          else
            SurfaceList(children: [for (final item in found) item.row()]),
        ]),
      );
    },
  );

  // --- Modals for organized subpages ---

  void _chooseLanguage(BuildContext context) => SheetFrame.show<void>(
    context,
    title: 'Тил / Язык',
    child: Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final language in AppLanguage.values)
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  language.label,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
                trailing: language == AppearanceSettings.instance.language
                    ? Icon(Icons.check_rounded, color: AppColors.accentText)
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  AppearanceSettings.instance.setLanguage(language);
                  Navigator.of(context).pop();
                },
              ),
            ),
        ],
      ),
    ),
  );

  void _showWidgetsModal(BuildContext context) => SheetFrame.show(
    context,
    title: tr('Виджеты'),
    child: IosHomeWidgetPreview(controller: controller),
  );

  void _showAccountsModal(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          minChildSize: 0.45,
          builder: (_, scrollController) => Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            padding: const EdgeInsets.all(18),
            child: ListView(
              controller: scrollController,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tr('Банки и счета'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(ctx).pop();
                        AddBankAccountModal.show(context, controller);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.add_rounded, size: 14, color: AppColors.accentText),
                            SizedBox(width: 4),
                            Text(
                              tr('Добавить счет'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.accentText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ...controller.accounts.map((acc) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: acc.color.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(acc.type.icon, size: 20, color: AppColors.ink(acc.color)),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                acc.name,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                [
                                  acc.bankName,
                                  if (acc.lastDigits?.isNotEmpty ?? false) tr('карта {0}', [acc.lastDigits]),
                                ].join(', '),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          CurrencyFormatter.shownBalance(acc.balance),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        IconButton(
                          tooltip: tr('Изменить счёт {0}', [acc.name]),
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () => EditAccountForm.show(context, controller, acc),
                        ),
                        if (controller.accounts.length > 1)
                          IconButton(
                            tooltip: tr('Удалить счёт {0}', [acc.name]),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                            onPressed: () => _confirmDeleteAccount(context, acc),
                          ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context, Account account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: Text(tr('Удалить счёт {0}?', [account.name])),
        content: Text(
          tr('{0} уйдут из общего баланса. '
          'Операции останутся в истории.', [CurrencyFormatter.shownBalance(account.balance)]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Отмена')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              tr('Удалить'),
              style: TextStyle(color: AppColors.expense),
            ),
          ),
        ],
      ),
    );
    if (confirmed ?? false) controller.deleteAccount(account.id);
  }

  void _showCategoriesModal(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        builder: (_, scrollController) => Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.all(18),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr('Категории трат'),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(ctx).pop();
                      CreateCategoryModal.show(context, controller);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.add_rounded, size: 14, color: AppColors.accentText),
                          SizedBox(width: 4),
                          Text(
                            tr('Создать'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.accentText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: controller.categories
                    .where((c) => c.type == TransactionType.expense)
                    .map((c) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.textPrimary.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(c.icon, size: 14, color: AppColors.ink(c.color)),
                        const SizedBox(width: 7),
                        Text(
                          c.name,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmResetData(BuildContext context) {
    HapticFeedback.heavyImpact();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.iosRed, width: 1),
        ),
        title: Text(
          tr('Удалить все записи?'),
          style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
        ),
        content: Text(
          tr('Операции, счета, цели и серия будут удалены. Вернуть их можно только из резервной копии.'),
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('Отмена'), style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              controller.resetAllData();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(tr('Записи удалены')),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.iosRed,
              foregroundColor: AppColors.onTone,
            ),
            child: Text(tr('Удалить')),
          ),
        ],
      ),
    );
  }

  void _showApiKeyModal(BuildContext context) async {
    final currentKey = await AIRoastService.getApiKey() ?? '';
    if (!context.mounted) return;

    final textController = TextEditingController(text: currentKey);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.12)),
        ),
        title: Row(
          children: [
            Icon(Icons.vpn_key_rounded, color: AppColors.iosBlue, size: 22),
            SizedBox(width: 10),
            Text(
              'Gemini / Google AI Studio',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('С ним работает прожарка трат, а чеки можно перечитать точнее. Ключ хранится только на этом телефоне.'),
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.3),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: textController,
              style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'AIzaSy...',
                hintStyle: TextStyle(color: AppColors.textMuted),
                filled: true,
                fillColor: AppColors.surfaceElevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (currentKey.isNotEmpty)
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await AIRoastService.saveApiKey('');
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('Ключ удалён'))),
                  );
                }
              },
              child: Text(tr('Удалить'), style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr('Отмена'), style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.iosBlue,
              foregroundColor: AppColors.onTone,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              final key = textController.text.trim();
              Navigator.of(ctx).pop();
              await AIRoastService.saveApiKey(key);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      key.isNotEmpty ? tr('Ключ сохранён') : tr('Ключ удалён'),
                      style: TextStyle(color: AppColors.iosGreen),
                    ),
                  ),
                );
              }
            },
            child: Text(tr('Сохранить'), style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
