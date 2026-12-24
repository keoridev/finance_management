import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/account_card.dart';
import '../widgets/add_bank_account_modal.dart';
import '../widgets/balance_card.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/glass_skeleton.dart';
import '../widgets/transaction_group.dart';
import '../widgets/quick_shortcuts_section.dart';
import 'killer_features_screen.dart';
import 'mbank_sync_screen.dart';
import 'receipt_scanner_screen.dart';
import 'recurring_payments_screen.dart';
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

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _cascadeController;
  late final Animation<double> _balanceAnimation;
  late final Animation<double> _shortcutsAnimation;
  late final Animation<double> _accountsAnimation;
  late final Animation<double> _recentAnimation;

  @override
  void initState() {
    super.initState();
    _cascadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _balanceAnimation = CurvedAnimation(
      parent: _cascadeController,
      curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
    );

    _shortcutsAnimation = CurvedAnimation(
      parent: _cascadeController,
      curve: const Interval(0.12, 0.70, curve: Curves.easeOutCubic),
    );

    _accountsAnimation = CurvedAnimation(
      parent: _cascadeController,
      curve: const Interval(0.22, 0.82, curve: Curves.easeOutCubic),
    );

    _recentAnimation = CurvedAnimation(
      parent: _cascadeController,
      curve: const Interval(0.32, 1.0, curve: Curves.easeOutCubic),
    );

    _cascadeController.forward();
  }

  @override
  void dispose() {
    _cascadeController.dispose();
    super.dispose();
  }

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
    final recentTransactions = widget.controller.transactions.take(5).toList();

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
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Финансы',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    monthName,
                    style: const TextStyle(
                      fontFamily: 'GolosText',
                      letterSpacing: 0,
                      fontSize: 13,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),

        actions: [
          // Subscriptions icon button - dedicated page for recurring payments
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            tooltip: 'Подписки и регулярные платежи',
            icon: const Icon(
              Icons.autorenew_rounded,
              color: AppColors.textLight,
              size: 22,
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) =>
                      RecurringPaymentsScreen(controller: widget.controller),
                ),
              );
            },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            tooltip: 'Сканер чеков',
            icon: const Icon(
              Icons.document_scanner_rounded,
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
            tooltip: 'Капибара и Winter Arc',
            icon: const Icon(
              Icons.bolt_rounded,
              color: AppColors.textLight,
              size: 22,
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).push(
                CupertinoPageRoute(
                  builder: (_) => KillerFeaturesScreen(
                    controller: widget.controller,
                    notificationController: widget.notificationController,
                  ),
                ),
              );
            },
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            tooltip: 'Настройки и виджеты',
            icon: const Icon(Icons.tune_rounded, color: AppColors.textLight, size: 22),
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
        color: Colors.white,
        backgroundColor: const Color(0xFF17353C),
        onRefresh: () async {
          HapticFeedback.lightImpact();
          await widget.controller.simulateLoading();
        },
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            // 1. Главный верхний блок: Общий баланс (Каскадное появление)
            AnimatedBuilder(
              animation: _balanceAnimation,
              builder: (context, child) {
                final v = _balanceAnimation.value;
                return Transform.translate(
                  offset: Offset(0, (1.0 - v) * 20),
                  child: Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: child,
                  ),
                );
              },
              child: BalanceCard(
                title: widget.controller.activeAccountLabel,
                totalBalance: widget.controller.activeBalance,
                periodIncome: widget.controller.periodIncome,
                periodExpense: widget.controller.periodExpense,
                periodLabel: widget.controller.selectedAccountId != null
                    ? '${widget.controller.activeAccountLabel} • ${widget.controller.selectedPeriod.label}'
                    : widget.controller.selectedPeriod.label,
              ),
            ),
            const SizedBox(height: 16),

            // 2. Быстрые платежи в 1 тап (Маршрутка, Кофе, Обед...) (Плавный взлет)
            AnimatedBuilder(
              animation: _shortcutsAnimation,
              builder: (context, child) {
                final v = _shortcutsAnimation.value;
                return Transform.translate(
                  offset: Offset(0, (1.0 - v) * 18),
                  child: Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: child,
                  ),
                );
              },
              child: QuickShortcutsSection(controller: widget.controller),
            ),
            const SizedBox(height: 18),

            // 3. Счета и Банки (Синхронный каскадный слайд)
            AnimatedBuilder(
              animation: _accountsAnimation,
              builder: (context, child) {
                final v = _accountsAnimation.value;
                return Transform.translate(
                  offset: Offset(0, (1.0 - v) * 16),
                  child: Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: child,
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Мои банки и счета',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(context).push(
                                CupertinoPageRoute(
                                  builder: (_) => MBankSyncScreen(controller: widget.controller),
                                ),
                              );
                            },
                            child: const Text('Импорт MBank'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 120,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.controller.accounts.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        if (index == widget.controller.accounts.length) {
                          return InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              AddBankAccountModal.show(context, widget.controller);
                            },
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              width: 110,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_card_rounded,
                                    color: Colors.white.withValues(alpha: 0.8),
                                    size: 24,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Добавить',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(alpha: 0.8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final account = widget.controller.accounts[index];
                        final isSelected = widget.controller.selectedAccountId == account.id;
                        return AccountCard(
                          account: account,
                          isSelected: isSelected,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            if (isSelected) {
                              widget.controller.setSelectedAccount(null);
                            } else {
                              widget.controller.setSelectedAccount(account.id);
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 5. Последние операции (Смягчённый восходящий каскад)
            AnimatedBuilder(
              animation: _recentAnimation,
              builder: (context, child) {
                final v = _recentAnimation.value;
                return Transform.translate(
                  offset: Offset(0, (1.0 - v) * 14),
                  child: Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: child,
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Последние операции',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          widget.onSeeAllTransactions();
                        },
                        child: const Text('Все операции'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (recentTransactions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: EmptyStateView(
                        icon: Icons.receipt_long_rounded,
                        title: 'Пока нет операций',
                        subtitle:
                            'Нажмите кнопку «+» внизу, чтобы добавить первую транзакцию',
                      ),
                    )
                  else
                    TransactionGroup(
                      controller: widget.controller,
                      transactions: recentTransactions,
                      showDate: true,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 110),
          ],
        ),
      ),
    );
  }
}
