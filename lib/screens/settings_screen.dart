import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/transaction_type.dart';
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
import 'mbank_sync_screen.dart';
import 'recurring_payments_screen.dart';
import 'splash_screen.dart';
import 'statement_screen.dart';
import 'appearance_screen.dart';
import 'archived_transactions_screen.dart';
import '../services/storage_service.dart';
import '../services/ai_roast_service.dart';
import '../services/widget_launch_service.dart';

class SettingsScreen extends StatelessWidget {
  final FinanceController controller;
  final NotificationController? notificationController;

  const SettingsScreen({
    super.key,
    required this.controller,
    this.notificationController,
  });

  @override
  Widget build(BuildContext context) {
    return GlassBackgroundScaffold(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text(
            'Настройки',
          ),
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: AppColors.textPrimary,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                children: [
                // 1. Official rates
                CurrencyRatesCard(controller: controller),
                const SizedBox(height: 20),

                SurfaceList(
                  children: [
                    SurfaceRow(
                      icon: Icons.palette_outlined,
                      title: 'Оформление',
                      subtitle: 'Фон, цвет, тыйыны и главный экран',
                      onTap: () => Navigator.of(context).push(
                        CupertinoPageRoute(builder: (_) => const AppearanceScreen()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // 2. Раздел: Виджеты на рабочий стол
                _buildSectionHeader('Рабочий стол'),
                const SizedBox(height: 8),
                SurfaceList(
                  children: [
                    SurfaceRow(
                      icon: Icons.widgets_rounded,
                      title: 'Виджеты на рабочий стол',
                      subtitle: 'Посмотреть и добавить на экран',
                      onTap: () => _showWidgetsModal(context),
                    ),
                    SurfaceRow(
                      icon: Icons.phone_iphone_rounded,
                      title: 'Как добавить вручную',
                      subtitle: 'Шаги для Android и iPhone',
                      onTap: () {
                        HapticFeedback.lightImpact();
                        WidgetInstallationGuideModal.show(context);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // 3. Раздел: Финансы и счета
                _buildSectionHeader('Финансы и счета'),
                const SizedBox(height: 8),
                SurfaceList(
                  children: [
                    SurfaceRow(
                      icon: Icons.account_balance_rounded,
                      title: 'Банки и счета',
                      subtitle: 'Счетов: ${controller.accounts.length}',
                      onTap: () => _showAccountsModal(context),
                    ),
                    SurfaceRow(
                      icon: Icons.category_rounded,
                      title: 'Категории расходов и доходов',
                      subtitle: 'Категорий расходов: ${controller.categories.where((c) => c.type == TransactionType.expense).length}',
                      onTap: () => _showCategoriesModal(context),
                    ),
                    SurfaceRow(
                      icon: Icons.autorenew_rounded,
                      title: 'Подписки и регулярные платежи',
                      subtitle: controller.recurringPayments.isEmpty ? 'Пока ничего не добавлено' : 'Всего: ${controller.recurringPayments.length}',
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => RecurringPaymentsScreen(controller: controller),
                          ),
                        );
                      },
                    ),
                    SurfaceRow(
                      icon: Icons.event_available_outlined,
                      title: 'День зарплаты',
                      subtitle: PayDaySheet.label(controller.payDays) ??
                          'До него считается, сколько можно тратить в день',
                      onTap: () => PayDaySheet.show(context, controller),
                    ),
                    SurfaceRow(
                      icon: Icons.receipt_long_outlined,
                      title: 'Загрузить выписку банка',
                      subtitle: 'Все операции из PDF сразу',
                      onTap: () => StatementScreen.pick(context, controller),
                    ),
                    SurfaceRow(
                      icon: Icons.sync_alt_rounded,
                      title: 'Синхронизация с банком',
                      subtitle: 'Платежи и баланс записываются сами',
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => MBankSyncScreen(controller: controller),
                          ),
                        );
                      },
                    ),
                    SurfaceRow(
                      icon: Icons.key_rounded,
                      title: 'Ключ Gemini',
                      subtitle: 'Для сканера чеков и прожарки трат',
                      onTap: () => _showApiKeyModal(context),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // 4. Раздел: Уведомления и интерфейс
                _buildSectionHeader('Уведомления и интерфейс'),
                const SizedBox(height: 8),
                SurfaceList(
                  children: [
                    SurfaceRow.toggle(
                      icon: Icons.pets_rounded,
                      title: 'Советы капибары',
                      subtitle: 'Подсказки о тратах при запуске',
                      value: controller.capybaraWidgetEnabled,
                      onChanged: (val) {
                        controller.toggleCapybaraWidget(val);
                      },
                    ),
                    SurfaceRow.toggle(
                      icon: Icons.savings_rounded,
                      title: 'Округление в копилку',
                      subtitle:
                          'Сдача до ${controller.smartRoundUpStep} сом с расходов, записанных вручную, уходит в первую копилку',
                      value: controller.smartRoundUpEnabled,
                      onChanged: controller.toggleSmartRoundUp,
                    ),
                    SurfaceRow(
                      icon: Icons.notifications_active_rounded,
                      title: 'Напоминания',
                      subtitle: 'Записать траты, отметить день, отложить на цель',
                      onTap: () => _showNotificationsModal(context),
                    ),
                    SurfaceRow(
                      icon: Icons.flash_on_rounded,
                      title: 'Заставка',
                      subtitle: 'Посмотреть ещё раз',
                      onTap: () {
                        HapticFeedback.heavyImpact();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => SplashScreen(controller: controller),
                          ),
                        );
                      },
                    ),
                    SurfaceRow(
                      icon: Icons.mark_chat_unread_rounded,
                      title: 'Доступ к уведомлениям Android',
                      subtitle: 'Чтобы записывать платежи по уведомлениям банка',
                      onTap: () async {
                        HapticFeedback.lightImpact();
                        await WidgetLaunchService.openNotificationListenerSettings();
                      },
                    ),
                    const _SocialBlockerSettingsTile(),
                  ],
                ),
                const SizedBox(height: 22),

                // 5. Раздел: Данные и система
                _buildSectionHeader('Данные'),
                const SizedBox(height: 8),
                SurfaceList(
                  children: [
                    SurfaceRow(
                      icon: Icons.cloud_download_rounded,
                      title: 'Создать резервную копию',
                      subtitle: 'Счета и история копируются в буфер обмена',
                      onTap: () => _showExportBackupModal(context),
                    ),
                    SurfaceRow(
                      icon: Icons.settings_backup_restore_rounded,
                      title: 'Восстановить из резервной копии',
                      subtitle: 'Вставить копию из буфера обмена',
                      onTap: () => _showImportBackupModal(context),
                    ),
                    SurfaceRow(
                      icon: Icons.inventory_2_rounded,
                      title: 'Архив удалённых операций',
                      subtitle: 'Операций: ${controller.archivedTransactions.length}',
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.of(context).push(
                          CupertinoPageRoute(
                            builder: (_) => ArchivedTransactionsScreen(controller: controller),
                          ),
                        );
                      },
                    ),
                    SurfaceRow(
                      icon: Icons.delete_outline_rounded,
                      title: 'Сбросить данные приложения',
                      subtitle: 'Операции, счета и цели будут удалены',
                      onTap: () => _confirmResetData(context),
                    ),
                  ],
                ),
                const SizedBox(height: 36),

                const Center(child: Capybara(size: 72)),
                const SizedBox(height: 8),
                Text(
                  'ARC Finance 2.4.0',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 80),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

  Widget _buildSectionHeader(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Text(
      title,
      style: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    ),
  );

  // --- Modals for organized subpages ---

  void _showWidgetsModal(BuildContext context) => SheetFrame.show(
    context,
    title: 'Виджеты',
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
                      'Банки и счета',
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
                              'Добавить счет',
                              style: TextStyle(
                                fontSize: 12,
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
                                  if (acc.lastDigits?.isNotEmpty ?? false) 'карта ${acc.lastDigits}',
                                ].join(', '),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          CurrencyFormatter.balance(acc.balance),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Изменить счёт ${acc.name}',
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () => EditAccountForm.show(context, controller, acc),
                        ),
                        if (controller.accounts.length > 1)
                          IconButton(
                            tooltip: 'Удалить счёт ${acc.name}',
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
        title: Text('Удалить счёт ${account.name}?'),
        content: Text(
          '${CurrencyFormatter.balance(account.balance)} уйдут из общего баланса. '
          'Операции останутся в истории.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Удалить',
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
                    'Категории трат',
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
                            'Создать',
                            style: TextStyle(
                              fontSize: 12,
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
                            fontSize: 12.5,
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

  void _showNotificationsModal(BuildContext context) {
    HapticFeedback.lightImpact();
    final notifCtrl = notificationController;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Напоминания',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildNotificationToggle(
                icon: Icons.access_time_filled_rounded,
                iconColor: AppColors.iosBlue,
                title: 'Записать траты',
                subtitle: 'Каждый час',
                value: notifCtrl?.hourlyReminderEnabled ?? true,
                onChanged: (val) {
                  notifCtrl?.toggleHourlyReminder(val);
                  setModalState(() {});
                },
              ),
              Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: AppColors.surfaceElevated),
              ),
              _buildNotificationToggle(
                icon: Icons.shield_rounded,
                iconColor: AppColors.accentText,
                title: 'Отметить день',
                subtitle: 'В 21:00, если день ещё не отмечен',
                value: notifCtrl?.winterArcReminderEnabled ?? true,
                onChanged: (val) {
                  notifCtrl?.toggleWinterArcReminder(val);
                  setModalState(() {});
                },
              ),
              Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: AppColors.surfaceElevated),
              ),
              _buildNotificationToggle(
                icon: Icons.star_rounded,
                iconColor: AppColors.iosGreen,
                title: 'Отложить на цель',
                subtitle: 'В 19:00',
                value: notifCtrl?.dreamSavingsReminderEnabled ?? true,
                onChanged: (val) {
                  notifCtrl?.toggleDreamSavingsReminder(val);
                  setModalState(() {});
                },
              ),
              const SizedBox(height: 18),
              InkWell(
                onTap: () async {
                  HapticFeedback.lightImpact();
                  await notifCtrl?.requestSystemPermission();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Готово'),
                      ),
                    );
                  }
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Text(
                      'Разрешить уведомления',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onHoney,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationToggle({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        Switch.adaptive(
          value: value,
          onChanged: (val) {
            HapticFeedback.selectionClick();
            onChanged?.call(val);
          },
          activeTrackColor: AppColors.income,
        ),
      ],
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
          'Сбросить все данные?',
          style: TextStyle(color: AppColors.textPrimary, fontSize: 16),
        ),
        content: Text(
          'Операции, счета, цели и серия будут удалены. Вернуть их можно только из резервной копии.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Отмена', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              controller.resetAllData();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Данные удалены'),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.iosRed,
              foregroundColor: AppColors.onTone,
            ),
            child: const Text('Сбросить'),
          ),
        ],
      ),
    );
  }

  void _showExportBackupModal(BuildContext context) async {
    HapticFeedback.mediumImpact();
    final backupJson = await StorageService.exportBackup();
    await Clipboard.setData(ClipboardData(text: backupJson));

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.iosGreen.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.check_circle_rounded, color: AppColors.iosGreen, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Резервная копия создана',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Скопирована в буфер обмена',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.iosGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'В копии счета, операции с комментариями и серия, но без фото. Сохраните её там, где не потеряется: в заметках или в «Избранном» Telegram.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildStatChip(Icons.account_balance_rounded, 'Счетов: ${controller.accounts.length}'),
                _buildStatChip(Icons.receipt_long_rounded, 'Операций: ${controller.transactions.length}'),
                _buildStatChip(Icons.ac_unit_rounded, streakLabel(controller.noSpendStreak)),
                _buildStatChip(Icons.storage_rounded, 'SQLite WAL v2'),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Clipboard.setData(ClipboardData(text: backupJson));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Скопировано'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    icon: Icon(Icons.copy_rounded, size: 16, color: AppColors.textPrimary),
                    label: Text('Скопировать', style: TextStyle(color: AppColors.textPrimary)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.2)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    child: const Text('Готово', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showImportBackupModal(BuildContext context) {
    HapticFeedback.mediumImpact();
    final textController = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Восстановление',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      final data = await Clipboard.getData(Clipboard.kTextPlain);
                      if (data?.text != null && data!.text!.isNotEmpty) {
                        textController.text = data.text!;
                      }
                    },
                    icon: Icon(Icons.paste_rounded, size: 15, color: AppColors.iosBlue),
                    label: Text(
                      'Вставить из буфера',
                      style: TextStyle(fontSize: 12.5, color: AppColors.iosBlue, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Вставьте текст резервной копии. Текущие записи заменятся данными из неё.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.35),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: textController,
                maxLines: 5,
                style: TextStyle(fontSize: 12, color: AppColors.textPrimary, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: '{\n  "version": "2.4.0",\n  "transactions": [...]\n}',
                  hintStyle: TextStyle(color: AppColors.textPrimary.withValues(alpha: 0.25)),
                  filled: true,
                  fillColor: AppColors.surfaceElevated,
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.1)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.1)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppColors.iosBlue, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () async {
                  final text = textController.text.trim();
                  if (text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Вставьте текст резервной копии в поле'),
                      ),
                    );
                    return;
                  }

                  HapticFeedback.heavyImpact();
                  final success = await StorageService.importBackup(text);
                  if (success) {
                    await controller.loadFromStorage();
                    if (context.mounted) {
                      Navigator.of(ctx).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Данные восстановлены'),
                        ),
                      );
                    }
                  } else {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Это не похоже на резервную копию. Проверьте, что текст вставлен целиком.'),
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.income,
                  foregroundColor: AppColors.onTone,
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                child: const Text(
                  'Восстановить данные',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.accentText),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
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
              'С ним работают сканер чеков и прожарка трат. Ключ хранится только на этом телефоне.',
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
                    const SnackBar(content: Text('Ключ удалён')),
                  );
                }
              },
              child: const Text('Удалить', style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Отмена', style: TextStyle(color: AppColors.textSecondary)),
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
                      key.isNotEmpty ? 'Ключ сохранён' : 'Ключ удалён',
                      style: TextStyle(color: AppColors.iosGreen),
                    ),
                  ),
                );
              }
            },
            child: const Text('Сохранить', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class _SocialBlockerSettingsTile extends StatefulWidget {
  const _SocialBlockerSettingsTile();

  @override
  State<_SocialBlockerSettingsTile> createState() => _SocialBlockerSettingsTileState();
}

class _SocialBlockerSettingsTileState extends State<_SocialBlockerSettingsTile> {
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _enabled = prefs.getString('arc_social_blocker_mode') == 'always';
      });
    }
  }

  Future<void> _toggle(bool val) async {
    HapticFeedback.lightImpact();
    setState(() => _enabled = val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('arc_social_blocker_mode', val ? 'always' : 'off');
    await WidgetLaunchService.syncSocialBlocker(hasPenalty: false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            val
                ? 'Пауза в соцсетях включена'
                : 'Пауза в соцсетях выключена',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SurfaceRow.toggle(
      icon: Icons.timer_outlined,
      title: 'Пауза в соцсетях',
      subtitle: 'Instagram, TikTok, YouTube, X',
      value: _enabled,
      onChanged: _toggle,
    );
  }
}
