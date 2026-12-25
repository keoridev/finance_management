import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/account_card.dart';
import '../widgets/add_bank_account_modal.dart';
import '../widgets/balance_card.dart';
import '../widgets/budget_limits_section.dart';
import '../widgets/dashboard_subscriptions_card.dart';
import '../widgets/edit_account_modal.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/glass_skeleton.dart';
import '../widgets/transaction_group.dart';
import '../widgets/quick_shortcuts_section.dart';
import '../widgets/savings_goals_card.dart';
import 'mbank_sync_screen.dart';
import 'receipt_scanner_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  final FinanceController controller;
  final VoidCallback onSeeAllTransactions;
  final NotificationController? notificationController;

  const DashboardScreen({
    super.key,
    required this.controller,
    required this.onSeeAllTransactions,
    this.notificationController,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _getMonthName(int month) {
    const months = [
      'Январь',
      'Февраль',
      'Март',
      'Апрель',
      'Май',
      'Июнь',
      'Июль',
      'Август',
      'Сентябрь',
      'Октябрь',
      'Ноябрь',
      'Декабрь',
    ];
    return months[month - 1];
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthName = '${_getMonthName(now.month)} ${now.year}';
    if (widget.controller.isLoading) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text(
            'Загрузка...',
          ),
        ),
        body: const DashboardSkeleton(),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        titleSpacing: 16,
        title: Text(monthName),
        actions: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            tooltip: 'Сканер чеков',
            icon: Icon(
              Icons.document_scanner_outlined,
              color: AppColors.textLight,
              size: 22,
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => ReceiptScannerScreen(controller: widget.controller),
                ),
              );
            },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            tooltip: 'Настройки',
            icon: Icon(Icons.settings_outlined, color: AppColors.textLight, size: 22),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => SettingsScreen(
                    controller: widget.controller,
                    notificationController: widget.notificationController,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.textPrimary,
        backgroundColor: AppColors.surface,
        onRefresh: () async {
          HapticFeedback.lightImpact();
          await widget.controller.simulateLoading();
        },
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            BalanceCard(
                title: widget.controller.activeAccountLabel,
                totalBalance: widget.controller.activeBalance,
                periodIncome: widget.controller.periodIncome,
                periodExpense: widget.controller.periodExpense,
                periodLabel: widget.controller.selectedAccountId != null
                    ? '${widget.controller.activeAccountLabel}, ${widget.controller.selectedPeriod.label.toLowerCase()}'
                    : widget.controller.selectedPeriod.label,
              ),
            const SizedBox(height: 28),

            for (final block in AppearanceSettings.instance.order)
              if (AppearanceSettings.instance.isVisible(block)) ...[
                KeyedSubtree(key: ValueKey(block), child: _buildBlock(block)),
                const SizedBox(height: 28),
              ],
            const SizedBox(height: 90),
          ],
        ),
      ),
    );
  }

  Widget _buildBlock(HomeBlock block) => switch (block) {
    HomeBlock.shortcuts => _buildShortcuts(),
    HomeBlock.accounts => _buildAccounts(),
    HomeBlock.recent => _buildRecent(),
    HomeBlock.limits => BudgetLimitsSection(controller: widget.controller),
    HomeBlock.goals => SavingsGoalsCard(controller: widget.controller),
    HomeBlock.subscriptions => DashboardSubscriptionsCard(controller: widget.controller),
  };

  Widget _buildShortcuts() => QuickShortcutsSection(controller: widget.controller);

  Widget _buildAccounts() {
    final controller = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle('Счета', 'Чтение банков', () {
          Navigator.of(context).push(
            CupertinoPageRoute(builder: (_) => MBankSyncScreen(controller: controller)),
          );
        }),
        for (final account in controller.accounts)
          AccountCard(
            account: account,
            isSelected: controller.selectedAccountId == account.id,
            onTap: () {
              HapticFeedback.selectionClick();
              controller.setSelectedAccount(
                controller.selectedAccountId == account.id ? null : account.id,
              );
            },
            onEdit: () => EditAccountForm.show(context, controller, account),
          ),
        TextButton.icon(
          onPressed: () => AddBankAccountModal.show(context, controller),
          style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 2)),
          icon: const Icon(Icons.add_rounded, size: 22),
          label: const Padding(
            padding: EdgeInsets.only(left: 6),
            child: Text('Добавить счёт'),
          ),
        ),
      ],
    );
  }

  Widget _buildTitle(String title, String action, VoidCallback onPressed) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      TextButton(
        onPressed: () {
          HapticFeedback.selectionClick();
          onPressed();
        },
        style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 8)),
        child: Text(action),
      ),
    ],
  );

  Widget _buildRecent() {
    final recentTransactions = widget.controller.transactions.take(5).toList();
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTitle('Последние операции', 'Все операции', widget.onSeeAllTransactions),
          if (recentTransactions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: EmptyStateView(
                icon: Icons.receipt_long_rounded,
                title: 'Пока нет операций',
                subtitle:
                    'Нажмите кнопку «+» внизу, чтобы добавить первую операцию',
              ),
            )
          else
            TransactionGroup(
              controller: widget.controller,
              transactions: recentTransactions,
              showDate: true,
            ),
        ],
    );
  }
}
