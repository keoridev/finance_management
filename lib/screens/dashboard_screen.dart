import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/debt.dart';
import '../state/appearance_settings.dart';
import '../widgets/holiday_garland.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/account_carousel.dart';
import '../widgets/balance_card.dart';
import '../widgets/budget_limits_section.dart';
import '../widgets/dashboard_subscriptions_card.dart';
import '../widgets/daily_allowance_row.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/envelopes_section.dart';
import '../widgets/glass_skeleton.dart';
import '../widgets/transaction_group.dart';
import '../widgets/pay_day_sheet.dart';
import '../widgets/phrase_sheet.dart';
import '../widgets/quick_shortcuts_section.dart';
import '../widgets/savings_goals_card.dart';
import '../widgets/shyrdak_rows.dart';
import 'debts_screen.dart';
import 'mbank_sync_screen.dart';
import 'receipt_scanner_screen.dart';
import 'settings_screen.dart';
import '../l10n/tr.dart';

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
    return tr(months[month - 1]);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monthName = '${_getMonthName(now.month)} ${now.year}';
    if (widget.controller.isLoading) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            tr('Загрузка...'),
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
            tooltip: tr('Сканер чеков'),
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
            tooltip: tr('Настройки'),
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
            if (AppearanceSettings.instance.holiday case final holiday?) ...[
              if (holiday.isNow)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    holiday.greeting,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                ),
              HolidayGarland(holiday: holiday),
              const SizedBox(height: 10),
            ],
            BalanceCard(
                title: widget.controller.activeAccountLabel,
                totalBalance: widget.controller.activeBalance,
                periodIncome: widget.controller.periodIncome,
                periodExpense: widget.controller.periodExpense,
                periodLabel: widget.controller.selectedAccountId != null
                    ? '${widget.controller.activeAccountLabel}, ${widget.controller.selectedPeriod.label.toLowerCase()}'
                    : widget.controller.selectedPeriod.label,
                onToggleSums: () {
                  HapticFeedback.selectionClick();
                  AppearanceSettings.instance.toggleSums();
                },
              ),
            if (widget.controller.activeBalance > 0) ...[
              const SizedBox(height: 18),
              DailyAllowanceRow(
                allowance: widget.controller.dailyAllowance,
                forecast: widget.controller.selectedAccountId == null ? widget.controller.forecast : null,
                onPayDay: () => PayDaySheet.show(context, widget.controller),
              ),
            ],
            if (widget.controller.newSalary case final salary?) ...[
              const SizedBox(height: 12),
              NewSalaryRow(controller: widget.controller, salary: salary),
            ],
            if (widget.controller.finishedRug case final month?) ...[
              const SizedBox(height: 12),
              FinishedRugRow(controller: widget.controller, month: month),
            ],
            const SizedBox(height: 28),

            for (final block in AppearanceSettings.instance.order)
              if (AppearanceSettings.instance.isVisible(block) &&
                  (block != HomeBlock.debts || _openDebts.isNotEmpty) &&
                  (block != HomeBlock.envelopes || widget.controller.envelopes.plan != null)) ...[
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
    HomeBlock.envelopes => EnvelopesSection(controller: widget.controller),
    HomeBlock.recent => _buildRecent(),
    HomeBlock.debts => _buildDebts(),
    HomeBlock.limits => BudgetLimitsSection(controller: widget.controller),
    HomeBlock.goals => SavingsGoalsCard(controller: widget.controller),
    HomeBlock.subscriptions => DashboardSubscriptionsCard(controller: widget.controller),
  };

  List<Debt> get _openDebts => [
    for (final isMine in [false, true]) ...widget.controller.debts.open(isMine: isMine),
  ];

  Widget _buildDebts() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _buildTitle(tr('Долги'), tr('Все долги'), () => DebtsScreen.open(context, widget.controller)),
      for (final (isMine, label) in [(false, tr('Вам должны')), (true, tr('Вы должны'))])
        if (widget.controller.debts.total(isMine: isMine) case final total when total > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '$label: ${widget.controller.debts.open(isMine: isMine).map((d) => d.person).toSet().join(', ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, color: AppColors.textPrimary),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  CurrencyFormatter.shown(total),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isMine ? AppColors.expense : AppColors.income,
                  ),
                ),
              ],
            ),
          ),
    ],
  );

  Widget _buildShortcuts() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PhraseField(controller: widget.controller),
      const SizedBox(height: 20),
      QuickShortcutsSection(controller: widget.controller),
    ],
  );

  Widget _buildAccounts() {
    final controller = widget.controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle(tr('Счета'), tr('Чтение банков'), () {
          Navigator.of(context).push(
            CupertinoPageRoute(builder: (_) => MBankSyncScreen(controller: controller)),
          );
        }),
        const SizedBox(height: 8),
        AccountCarousel(controller: controller),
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
    final account = widget.controller.selectedAccountId;
    final recentTransactions = widget.controller.transactions
        .where((t) => account == null || t.accountId == account || t.toAccountId == account)
        .take(5)
        .toList();
    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTitle(tr('Последние операции'), tr('Все операции'), widget.onSeeAllTransactions),
          if (recentTransactions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: EmptyStateView(
                icon: Icons.receipt_long_rounded,
                title: tr('Пока нет операций'),
                subtitle:
                    tr('Нажмите кнопку «+» внизу, чтобы добавить первую операцию'),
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
