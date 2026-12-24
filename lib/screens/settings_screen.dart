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
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: Colors.white,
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
                      subtitle: 'Цвет, тыйыны и главный экран',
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
                const Text(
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
    padding: const EdgeInsets.only(left: 4, bottom: 2),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: Colors.white,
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
            decoration: const BoxDecoration(
              color: Color(0xFF132D33),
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
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Банки и счета',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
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
                          color: AppColors.capybaraAmber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.add_rounded, size: 14, color: AppColors.capybaraAmber),
                            SizedBox(width: 4),
                            Text(
                              'Добавить счет',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.capybaraAmber,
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
                      color: Colors.white.withValues(alpha: 0.05),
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
                          child: Icon(acc.type.icon, size: 20, color: acc.color),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                acc.name,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                [
                                  acc.bankName,
                                  if (acc.lastDigits?.isNotEmpty ?? false) 'карта ${acc.lastDigits}',
                                ].join(', '),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white.withValues(alpha: 0.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          CurrencyFormatter.format(acc.balance),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Изменить счёт ${acc.name}',
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          onPressed: () => EditAccountForm.show(context, controller, acc),
                        ),
                        if (controller.accounts.length > 1)
                          IconButton(
                            tooltip: 'Удалить счёт ${acc.name}',
                            icon: const Icon(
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
          '${CurrencyFormatter.format(account.balance)} уйдут из общего баланса. '
          'Операции останутся в истории.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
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
          decoration: const BoxDecoration(
            color: Color(0xFF132D33),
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
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Категории трат',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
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
                        color: AppColors.capybaraAmber.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.add_rounded, size: 14, color: AppColors.capybaraAmber),
                          SizedBox(width: 4),
                          Text(
                            'Создать',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.capybaraAmber,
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
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(c.icon, size: 14, color: c.color),
                        const SizedBox(width: 7),
                        Text(
                          c.name,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Colors.white,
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
          decoration: const BoxDecoration(
            color: Color(0xFF132D33),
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
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Напоминания',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildNotificationToggle(
                icon: Icons.access_time_filled_rounded,
                iconColor: const Color(0xFF7FC4CE),
                title: 'Записать траты',
                subtitle: 'Каждый час',
                value: notifCtrl?.hourlyReminderEnabled ?? true,
                onChanged: (val) {
                  notifCtrl?.toggleHourlyReminder(val);
                  setModalState(() {});
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: Colors.white12),
              ),
              _buildNotificationToggle(
                icon: Icons.shield_rounded,
                iconColor: AppColors.primary,
                title: 'Отметить день',
                subtitle: 'В 21:00, если день ещё не отмечен',
                value: notifCtrl?.winterArcReminderEnabled ?? true,
                onChanged: (val) {
                  notifCtrl?.toggleWinterArcReminder(val);
                  setModalState(() {});
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: Colors.white12),
              ),
              _buildNotificationToggle(
                icon: Icons.star_rounded,
                iconColor: const Color(0xFF8BD3A0),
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
                      const SnackBar(
                        content: Text('Готово'),
                        backgroundColor: AppColors.income,
                      ),
                    );
                  }
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.capybaraAmber,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Text(
                      'Разрешить уведомления',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0E2429),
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
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.5),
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
        backgroundColor: const Color(0xFF17353C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFEC7A68), width: 1),
        ),
        title: const Text(
          'Сбросить все данные?',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: const Text(
          'Операции, счета, цели и серия будут удалены. Вернуть их можно только из резервной копии.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Отмена', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              controller.resetAllData();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Данные удалены'),
                  backgroundColor: AppColors.income,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEC7A68),
              foregroundColor: Colors.white,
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
        decoration: const BoxDecoration(
          color: Color(0xFF132D33),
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
                  color: Colors.white24,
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
                    color: const Color(0xFF8BD3A0).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.check_circle_rounded, color: Color(0xFF8BD3A0), size: 26),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Резервная копия создана',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Скопирована в буфер обмена',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF8BD3A0),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'В копии счета, операции с комментариями и серия, но без фото. Сохраните её там, где не потеряется: в заметках или в «Избранном» Telegram.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.white70,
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
                        const SnackBar(
                          content: Text('Скопировано'),
                          duration: Duration(seconds: 2),
                          backgroundColor: Color(0xFF8BD3A0),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16, color: Colors.white),
                    label: const Text('Скопировать', style: TextStyle(color: Colors.white)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.capybaraAmber,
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
          decoration: const BoxDecoration(
            color: Color(0xFF132D33),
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
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Восстановление',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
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
                    icon: const Icon(Icons.paste_rounded, size: 15, color: AppColors.iosBlue),
                    label: const Text(
                      'Вставить из буфера',
                      style: TextStyle(fontSize: 12.5, color: AppColors.iosBlue, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Вставьте текст резервной копии. Текущие записи заменятся данными из неё.',
                style: TextStyle(fontSize: 12.5, color: Colors.white60, height: 1.35),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: textController,
                maxLines: 5,
                style: const TextStyle(fontSize: 12, color: Colors.white, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: '{\n  "version": "2.4.0",\n  "transactions": [...]\n}',
                  hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.25)),
                  filled: true,
                  fillColor: const Color(0xFF21454D),
                  contentPadding: const EdgeInsets.all(12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppColors.iosBlue, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () async {
                  final text = textController.text.trim();
                  if (text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Вставьте текст резервной копии в поле'),
                        backgroundColor: Color(0xFFEC7A68),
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
                        const SnackBar(
                          content: Text('Данные восстановлены'),
                          backgroundColor: Color(0xFF8BD3A0),
                        ),
                      );
                    }
                  } else {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Это не похоже на резервную копию. Проверьте, что текст вставлен целиком.'),
                          backgroundColor: Color(0xFFEC7A68),
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.income,
                  foregroundColor: Colors.white,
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
        color: const Color(0xFF17353C),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.capybaraAmber),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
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
        backgroundColor: const Color(0xFF17353C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        title: const Row(
          children: [
            Icon(Icons.vpn_key_rounded, color: Color(0xFF7FC4CE), size: 22),
            SizedBox(width: 10),
            Text(
              'Gemini / Google AI Studio',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'С ним работают сканер чеков и прожарка трат. Ключ хранится только на этом телефоне.',
              style: TextStyle(color: Color(0xFF9DB7BA), fontSize: 13, height: 1.3),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: textController,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'AIzaSy...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: const Color(0xFF21454D),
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
            child: const Text('Отмена', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7FC4CE),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              final key = textController.text.trim();
              Navigator.of(ctx).pop();
              await AIRoastService.saveApiKey(key);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: const Color(0xFF17353C),
                    content: Text(
                      key.isNotEmpty ? 'Ключ сохранён' : 'Ключ удалён',
                      style: const TextStyle(color: Color(0xFF00FF88)),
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
          backgroundColor: const Color(0xFF21454D),
          content: Text(
            val
                ? 'Пауза в соцсетях включена'
                : 'Пауза в соцсетях выключена',
            style: const TextStyle(color: Colors.white),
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
