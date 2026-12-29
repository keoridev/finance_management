import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_notification.dart';
import '../models/quick_payment_shortcut.dart';
import '../models/debt.dart';
import '../models/transaction_type.dart';
import '../models/workout_penalty.dart';
import '../services/backup_service.dart';
import '../services/clipboard_parser_service.dart';
import '../services/geoshame_service.dart';
import '../services/mbank_parser_service.dart';
import '../services/widget_launch_service.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/add_transaction_modal.dart';
import '../widgets/capybara.dart';
import '../widgets/capybara_reaction_stage.dart';
import '../widgets/glass_container.dart';
import '../widgets/ios_push_banner.dart';
import '../widgets/workout_penalty_modal.dart';
import 'analytics_screen.dart';
import 'dashboard_screen.dart';
import 'debts_screen.dart';
import 'recurring_payments_screen.dart';
import 'profile_screen.dart';
import 'statement_screen.dart';
import 'transactions_screen.dart';
import '../l10n/tr.dart';

class MainNavigationScreen extends StatefulWidget {
  final FinanceController controller;

  const MainNavigationScreen({super.key, required this.controller});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _tab = ValueNotifier(0);
  late final PageController _pageController;
  late final NotificationController _notificationController;
  late final AnimationController _entranceController;
  late final Animation<double> _dockSlideAnimation;
  late final Animation<double> _dockFadeAnimation;
  late final Animation<double> _contentFadeAnimation;
  late final Animation<double> _fabScaleAnimation;
  Timer? _clipboardTimer;
  Timer? _permissionTimer;
  String? _shownPenaltyId;

  /// Events already handled live; they are still in the native queue.
  final Set<String> _handledBankEvents = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pageController = PageController(initialPage: _tab.value);
    _notificationController = NotificationController()
      ..financeController = widget.controller;

    // Opening entrance animation controller (snappy, delightful spring emergence)
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );

    _contentFadeAnimation = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOutCubic),
    );

    // Dock slides up IMMEDIATELY from 75px with zero artificial lag (no dead interval)
    _dockSlideAnimation = Tween<double>(begin: 75.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.90, curve: Curves.easeOutCubic),
      ),
    );

    // Dock springs from 0.90 to 1.0 for dynamic physical pop-out
    _dockFadeAnimation = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.60, curve: Curves.easeOut),
    );

    _fabScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.12, 0.85, curve: Curves.easeOutBack),
      ),
    );

    _entranceController.forward();
    _notificationController.onOpenAddModal = () {
      if (mounted) {
        AddTransactionModal.show(context, widget.controller);
      }
    };
    _notificationController.onWinterCheckIn = () {
      widget.controller.checkInWinterDay();
    };
    _notificationController.onDepositDream = () {
      widget.controller.depositToDreamGoal(100);
    };

    WidgetLaunchService.onShared = _openShared;
    WidgetLaunchService.onOpenDebts = () => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) DebtsScreen.open(context, widget.controller);
    });
    WidgetLaunchService.onOpenPayments = () => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) RecurringPaymentsScreen.open(context, widget.controller);
    });

    // Initialize Home Screen Widget handler for Android launcher and MBank push receiver
    WidgetLaunchService.initialize(
      onAddTransaction: (type) {
        if (mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              AddTransactionModal.show(
                context,
                widget.controller,
                defaultType: type,
              );
            }
          });
        }
      },
      onWinterCheckinAction: () {
        widget.controller.checkInWinterDay();
      },
      onDepositDreamAction: () {
        widget.controller.depositToDreamGoal(100);
      },
      onWorkoutPenaltyAction: () {
        if (mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              final penalty =
                  widget.controller.activeWorkoutPenalty ??
                  WorkoutPenalty(
                    id: 'dictator_wp',
                    title: tr('20 подтягиваний'),
                    reps: 20,
                    exercise: tr('подтягиваний'),
                    reason: tr('Пауза в соцсетях'),
                    excessAmount: 0.0,
                    timestamp: DateTime.now(),
                  );
              WorkoutPenaltyModal.show(
                context,
                penalty: penalty,
                controller: widget.controller,
              );
            }
          });
        }
      },
      onBankNotificationAction: (notification) {
        if (mounted) {
          _handleIncomingBankNotification(notification);
        }
      },
      onBankBalanceScrapedAction: (balanceData) {
        if (mounted) {
          _handleIncomingScrapedBalance(balanceData);
        }
      },
      onQuickShortcutAction: (shortcutKey) {
        if (mounted) {
          _handleQuickShortcutExecution(shortcutKey);
        }
      },
    );

    if (widget.controller.isStorageLoaded) {
      WidgetLaunchService.syncBalanceToWidget(
        widget.controller.totalBalance,
        streak: widget.controller.noSpendStreak,
        isWinterChecked: widget.controller.isWinterCheckedToday,
        lastWinterCheckIn: widget.controller.lastWinterCheckInDate,
        accountName: widget.controller.activeAccountLabel,
        todaySpent: widget.controller.todaySpentLabel,
        quickButtons: widget.controller.quickButtonsForWidget,
        allowance: widget.controller.widgetAllowance,
      );
    }

    _wasStorageLoaded = widget.controller.isStorageLoaded;
    widget.controller.addListener(_onControllerChanged);
    widget.controller.reaction.addListener(_onReaction);
    widget.controller.gift.addListener(_onGift);
    GeoshameService.init();

    // Process any background MBank notifications, scraped balances, and clipboard expenses
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onGift();
      _importAndBackUp();
      _checkAndImportPendingScrapedBalances();
      _openShared();
      _clipboardTimer = Timer(const Duration(milliseconds: 150), () {
        if (mounted) _checkClipboardForExpense();
      });
      _permissionTimer = Timer(const Duration(milliseconds: 350), () {
        if (mounted) _checkNotificationListenerOnStartup();
      });
    });
  }

  /// Shows what was found in a receipt, a screenshot or a statement shared into
  /// the app.
  Future<void> _openShared() async {
    try {
      if (!await WidgetLaunchService.hasShared() || !mounted) return;
      await StatementScreen.read(context, widget.controller, WidgetLaunchService.readShared);
    } catch (_) {}
  }

  Future<void> _checkNotificationListenerOnStartup() async {
    // An iPhone has no such access.
    if (!mounted || defaultTargetPlatform == TargetPlatform.iOS) return;

    try {
      final isGranted =
          await WidgetLaunchService.isNotificationListenerEnabled();
      if (!isGranted && mounted) {
        final prefs = await SharedPreferences.getInstance();
        final lastPrompt = prefs.getInt('arc_listener_last_prompt_ms') ?? 0;
        final now = DateTime.now().millisecondsSinceEpoch;
        // Prompt at most once every 24 hours until enabled
        if (now - lastPrompt > 24 * 60 * 60 * 1000 && mounted) {
          await prefs.setInt('arc_listener_last_prompt_ms', now);
          if (mounted) {
            _showNotificationListenerBottomSheet();
          }
        }
      }
    } catch (e) {
      debugPrint(
        '[MainNavigationScreen] Notification listener startup check non-fatal error: $e',
      );
    }
  }

  void _showNotificationListenerBottomSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),

        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textPrimary.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [AppColors.iosBlue, Color(0xFF0072FF)],
                ),

              ),
              child: const Icon(
                Icons.notifications_active_rounded,
                size: 30,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('Записывать платежи автоматически'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Разрешите доступ к уведомлениям, и оплаты через MBank, Simbank, Bakai и Google Pay будут попадать в список операций сами.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: AppColors.textPrimary.withValues(alpha: 0.7),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.textPrimary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppColors.iosBlue,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('В открывшихся настройках найдите ARC Finance и включите переключатель'),
                      style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      tr('Позже'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await WidgetLaunchService.openNotificationListenerSettings();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.iosBlue,
                      foregroundColor: AppColors.onTone,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tr('Включить доступ'),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.arrow_forward_rounded, size: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _clipboardTimer?.cancel();
    _permissionTimer?.cancel();
    widget.controller.removeListener(_onControllerChanged);
    widget.controller.reaction.removeListener(_onReaction);
    widget.controller.gift.removeListener(_onGift);
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    _tab.dispose();
    _notificationController.dispose();
    super.dispose();
  }

  /// The capybara looks out from behind the dock, or from the edge of the screen
  /// that is open over it.
  void _onReaction() {
    if (widget.controller.reaction.value == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final reaction = widget.controller.reaction.value;
      if (reaction == null) return;
      widget.controller.reaction.value = null;
      final isOnTop = ModalRoute.of(context)?.isCurrent ?? true;
      CapybaraReactionStage.show(
        context,
        reaction,
        bottom: isOnTop ? _dockHeight + MediaQuery.paddingOf(context).bottom : 0,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// New clothes for the capybara, ready to put on.
  void _onGift() {
    final item = widget.controller.gift.value;
    if (item == null || !mounted) return;
    widget.controller.gift.value = null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(seconds: 7),
        content: Text(
          item == CapybaraItem.tebetey
              ? tr('30 дней без лишних трат. У капибары теперь есть тебетей.')
              : tr('Копилка собрана. У капибары теперь есть чапан.'),
        ),
        action: SnackBarAction(
          label: tr('Надеть'),
          onPressed: () {
            final settings = AppearanceSettings.instance;
            if (!settings.clothes.contains(item)) settings.toggleItem(item);
            _switchTab(3);
          },
        ),
      ),
    );
  }

  static const double _dockHeight = 64;

  bool _wasStorageLoaded = false;

  void _onControllerChanged() {
    if (!mounted) return;
    if (!_wasStorageLoaded && widget.controller.isStorageLoaded) {
      _wasStorageLoaded = true;
      _importAndBackUp();
      _checkAndImportPendingScrapedBalances();
    }

    // Check if a Streetlifting Workout Penalty was triggered
    final penalty = widget.controller.activeWorkoutPenalty;
    if (penalty != null &&
        !penalty.isCompleted &&
        penalty.id != _shownPenaltyId) {
      _shownPenaltyId = penalty.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.controller.activeWorkoutPenalty != null) {
          WorkoutPenaltyModal.show(
            context,
            penalty: penalty,
            controller: widget.controller,
          );
        }
      });
    }
  }

  Future<void> _checkClipboardForExpense() async {
    final parsed = await ClipboardParserService.checkClipboard();
    if (parsed == null || !mounted) return;

    _notificationController.showNotification(
      AppNotification(
        id: 'clip_${DateTime.now().millisecondsSinceEpoch}',
        type: NotificationType.hourlyExpense,
        title:
            tr('Добавить {0} в {1}?', [CurrencyFormatter.format(parsed.amount), parsed.categoryName]),
        body: '«${parsed.rawText}»',
        actionLabel: tr('Добавить'),
        onAction: () {
          _notificationController.dismissActiveNotification();
          final targetAccount = widget.controller.accounts.isNotEmpty
              ? widget.controller.accounts.first.id
              : 'acc_mbank';
          widget.controller.addTransaction(
            title: parsed.title,
            amount: parsed.amount,
            date: DateTime.now(),
            type: TransactionType.expense,
            categoryId: parsed.categoryId,
            accountId: targetAccount,
            note: tr('Из буфера: {0}', [parsed.rawText]),
          );
        },
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _importAndBackUp();
      _checkAndImportPendingScrapedBalances();
      // Android tells about it itself.
      if (defaultTargetPlatform == TargetPlatform.iOS) _openShared();
      _checkClipboardForExpense();
    } else if (state == AppLifecycleState.paused) {
      widget.controller.saveToStorage();
    }
  }

  static String _bankEventKey(Map<String, dynamic> event) =>
      '${event['eventId']}|${event['status']}';

  void _showBankBanner({
    required String title,
    required String body,
    String? actionLabel,
    int tab = 1,
    VoidCallback? onAction,
  }) {
    _notificationController.showNotification(
      AppNotification(
        id: 'mbank_${DateTime.now().millisecondsSinceEpoch}',
        type: NotificationType.mbankAutoSync,
        title: title,
        body: body,
        actionLabel: actionLabel ?? tr('К операциям'),
        onAction: () {
          _notificationController.dismissActiveNotification();
          onAction?.call();
          _switchTab(tab);
        },
      ),
      // The Android service has already posted its own notification.
      inSystemTray: false,
    );
  }

  void _handleIncomingBankNotification(Map<String, dynamic> event) {
    if (event['eventId'] != null) {
      _handledBankEvents.add(_bankEventKey(event));
    }

    final result = widget.controller.importBankEvent(event);
    final parsed = result.parsed;
    if (parsed == null) return;
    final bank = MBankParserService.detectBank(event)?.name;
    final amount = CurrencyFormatter.shown(parsed.amount);

    switch (result.outcome) {
      case BankEventOutcome.ignored:
      case BankEventOutcome.duplicate:
        return;
      case BankEventOutcome.balanceUpdated:
        _showBankBanner(
          title: tr('Баланс: {0}', [CurrencyFormatter.shown(parsed.balanceAfter!)]),
          body: bank == null ? tr('По уведомлению банка') : tr('По уведомлению {0}', [bank]),
          actionLabel: tr('Смотреть'),
          tab: 0,
        );
      case BankEventOutcome.verified:
        _showBankBanner(
          title: tr('Подтверждено банком: {0}', [parsed.title]),
          body: tr('{0}. Уже записано с экрана, второй раз не добавлено', [amount]),
        );
      case BankEventOutcome.unknownRate:
        _showUnknownRate(parsed);
      case BankEventOutcome.added when result.debt != null:
        _showSettled(result.debt!, amount);
      case BankEventOutcome.added:
        final sign = parsed.type == TransactionType.income ? '+' : '−';
        _showBankBanner(
          title: parsed.isSalary ? tr('Зарплата зачислена') : tr(parsed.title),
          body: parsed.type == TransactionType.transfer
              ? tr('{0} теперь в «Наличных», это не трата', [amount])
              : [?bank, '$sign$amount'].join(', '),
          actionLabel: tr('Смотреть'),
        );
    }
  }

  void _showSettled(Debt debt, String amount) {
    final sign = debt.isMine ? '−' : '+';
    _showBankBanner(
      title: debt.isOpen ? tr('Часть долга вернулась: {0}', [debt.person]) : tr('Долг закрыт: {0}', [debt.person]),
      body: debt.isOpen ? tr('{0}{1}, осталось {2}', [sign, amount, CurrencyFormatter.shown(debt.left)]) : '$sign$amount',
      actionLabel: tr('К долгам'),
      tab: 3,
      onAction: () => DebtsScreen.open(context, widget.controller),
    );
  }

  /// Without a rate the payment would be recorded with a wrong sum.
  void _showUnknownRate(ParsedMBankNotification parsed) {
    final sum = CurrencyFormatter.format(parsed.amount, currency: parsed.currency);
    _showBankBanner(
      title: tr('Не записано: {0}, {1}', [sum, parsed.title]),
      body: tr('Курс этой валюты неизвестен. Добавьте операцию вручную в сомах'),
    );
  }

  void _handleQuickShortcutExecution(String shortcutKey) {
    String title = tr('Платеж');
    double amount = 0.0;
    String categoryId = 'cat_restaurants';

    if (shortcutKey.startsWith('debt_reminder:')) {
      final parts = shortcutKey.split(':');
      final parsedAmount = parts.length > 1
          ? (double.tryParse(parts[1]) ?? 200.0)
          : 200.0;
      final parsedPhrase = parts.length > 2 ? parts[2] : 'скинь 200 сом';

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          AddTransactionModal.show(
            context,
            widget.controller,
            defaultType: TransactionType.income,
            initialAmount: parsedAmount,
            initialTitle: tr('Возврат долга / перевод'),
            initialNote: tr('Из переписки: «{0}»', [parsedPhrase]),
          );
        }
      });
      return;
    }

    if (shortcutKey.startsWith('shortcut_dynamic:')) {
      final parts = shortcutKey.split(':');
      if (parts.length >= 5) {
        final idx = int.tryParse(parts[1]);
        final parsedTitle = parts[2];
        final parsedAmount = double.tryParse(parts[3]) ?? 0.0;
        final parsedCat = parts[4];

        if (idx != null &&
            idx >= 0 &&
            idx < widget.controller.quickButtonsForWidget.length) {
          final btn = widget.controller.quickButtonsForWidget[idx];
          title = btn.title;
          amount = btn.amount;
          categoryId = btn.categoryId;
        } else if (parsedTitle.isNotEmpty && parsedAmount > 0) {
          title = parsedTitle;
          amount = parsedAmount;
          categoryId = parsedCat.isNotEmpty ? parsedCat : 'cat_restaurants';
        }
      }
    } else {
      switch (shortcutKey) {
        case 'marshrutka':
          title = tr('Маршрутка');
          amount = 25.0;
          categoryId = 'cat_transport';
          break;
        case 'coffee':
          title = tr('Кофе');
          amount = 150.0;
          categoryId = 'cat_restaurants';
          break;
        case 'lunch':
          title = tr('Обед');
          amount = 350.0;
          categoryId = 'cat_restaurants';
          break;
        case 'taxi':
          title = tr('Такси');
          amount = 180.0;
          categoryId = 'cat_transport';
          break;
        default:
          final match = widget.controller.quickShortcuts.firstWhere(
            (s) =>
                s.id == shortcutKey ||
                s.title.toLowerCase().contains(shortcutKey),
            orElse: () => widget.controller.quickShortcuts.isNotEmpty
                ? widget.controller.quickShortcuts.first
                : QuickPaymentShortcut(
                    id: 'q_default',
                    title: tr('Быстрый расход'),
                    amount: 50.0,
                    categoryId: 'cat_restaurants',
                    accountId: 'acc_mbank',
                    icon: Icons.bolt_rounded,
                    color: AppColors.primary,
                  ),
          );
          title = match.title;
          amount = match.amount;
          categoryId = match.categoryId;
          break;
      }
    }

    if (amount <= 0) return;

    HapticFeedback.heavyImpact();
    final targetAccount = widget.controller.accounts.isNotEmpty
        ? widget.controller.accounts.first.id
        : 'acc_mbank';

    widget.controller.addTransaction(
      title: title,
      amount: amount,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: categoryId,
      accountId: targetAccount,
      note: tr('Записано с виджета'),
    );

    _notificationController.showNotification(
      AppNotification(
        id: 'quick_widget_${DateTime.now().millisecondsSinceEpoch}',
        type: NotificationType.hourlyExpense,
        title: tr('Расход записан'),
        body: '$title, −${CurrencyFormatter.shown(amount)}',
        actionLabel: tr('К операциям'),
        onAction: () {
          _notificationController.dismissActiveNotification();
          _switchTab(1);
        },
      ),
    );
  }

  /// What the bank has sent meanwhile goes to the copy too.
  Future<void> _importAndBackUp() async {
    await _checkAndImportPendingBankNotifications();
    await BackupService.instance.runIfDue(widget.controller);
  }

  Future<void> _checkAndImportPendingBankNotifications() async {
    // Loading the storage would erase what is recorded before it.
    if (!widget.controller.isStorageLoaded) return;
    final rawPending = await WidgetLaunchService.getPendingBankNotifications();
    if (rawPending.isEmpty || rawPending == '[]') return _tellAboutSubscription();
    await WidgetLaunchService.clearPendingBankNotifications();

    List<dynamic> events;
    try {
      events = jsonDecode(rawPending) as List;
    } catch (e) {
      debugPrint('[BankImport] Unreadable queue: $e');
      return;
    }

    int importedCount = 0;
    final settled = <Debt>[];
    for (final raw in events.whereType<Map>()) {
      // One broken event must not lose the rest of the queue.
      try {
        final event = Map<String, dynamic>.from(raw);
        if (_handledBankEvents.contains(_bankEventKey(event))) continue;
        final result = widget.controller.importBankEvent(event);
        if (result.outcome == BankEventOutcome.added) importedCount++;
        if (result.debt case final debt?) settled.add(debt);
        if (result.outcome == BankEventOutcome.unknownRate && mounted) {
          _showUnknownRate(result.parsed!);
        }
      } catch (e) {
        debugPrint('[BankImport] Skipped an event: $e');
      }
    }

    if (importedCount > 0 && mounted) {
      _showBankBanner(
        title: tr('Операции из банков'),
        body: [
          tr('Записано: {0}', [importedCount]),
          if (settled.isNotEmpty) tr('возврат долга: {0}', [settled.map((d) => d.person).toSet().join(', ')]),
        ].join(', '),
      );
    }
  }

  /// Once for every subscription that is noticed.
  void _tellAboutSubscription() {
    final found = widget.controller.takeNewSubscription();
    if (found == null || !mounted) return;
    _showBankBanner(
      title: tr('Похоже на подписку: {0}', [found.title]),
      body: tr('{0} списывают каждый месяц', [CurrencyFormatter.shown(found.amount)]),
      actionLabel: tr('Смотреть'),
      tab: 3,
      onAction: () => RecurringPaymentsScreen.open(context, widget.controller),
    );
  }

  /// The balance of one account, read from the screen of the bank.
  void _handleIncomingScrapedBalance(Map<String, dynamic> data) {
    final bank = data['bank'] as String?;
    final balance = (data['balance'] as num?)?.toDouble();
    if (bank == null || balance == null) return;

    final digits = data['digits'] as String?;
    final time = (data['timestamp'] as num?)?.toInt();
    final updated = widget.controller.updateScrapedBankBalance(
      bank,
      balance,
      digits: digits,
      at: time == null ? null : DateTime.fromMillisecondsSinceEpoch(time),
    );
    if (updated && mounted) {
      _showBankBanner(
        title: digits == null ? bank : tr('{0}, карта {1}', [bank, digits]),
        body: tr('Баланс {0}', [CurrencyFormatter.shown(balance)]),
        actionLabel: tr('Смотреть'),
        tab: 0,
      );
    } else if (mounted && digits == null && widget.controller.isAccountUnclear(bank)) {
      _showBankBanner(
        title: '$bank: ${CurrencyFormatter.shown(balance)}',
        body: tr('Счетов {0} несколько, и непонятно, чей это баланс. Удалите лишний в «Банки и счета»', [bank]),
        actionLabel: tr('Смотреть'),
        tab: 0,
      );
    } else if (mounted && widget.controller.isRefusedAsDrop(balance)) {
      // Much less than before: a spent salary or a price read by mistake.
      _showBankBanner(
        title: tr('В {0} сейчас {1}?', [bank, CurrencyFormatter.format(balance)]),
        body: tr('Это намного меньше, чем записано в приложении'),
        actionLabel: tr('Да, обновить'),
        tab: 0,
        onAction: () => widget.controller.updateScrapedBankBalance(
          bank,
          balance,
          digits: digits,
          isTrusted: true,
        ),
      );
    }
  }

  Future<void> _checkAndImportPendingScrapedBalances() async {
    // Read again as soon as the accounts are loaded.
    if (!widget.controller.isStorageLoaded) return;
    final rawJson = await WidgetLaunchService.getPendingScrapedBalances();
    if (rawJson.isEmpty || rawJson == '{}') return;
    await WidgetLaunchService.clearPendingScrapedBalances();

    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return;
      for (final entry in decoded.values.whereType<Map>()) {
        _handleIncomingScrapedBalance(Map<String, dynamic>.from(entry));
      }
    } catch (e) {
      debugPrint('[BankImport] Unreadable balances: $e');
    }
  }

  /// Made once, so that nothing here builds all four again.
  late final List<Widget> _screens = [
    for (final (index, build) in <(int, WidgetBuilder)>[
      (
        0,
        (_) => DashboardScreen(
          controller: widget.controller,
          onSeeAllTransactions: () => _switchTab(1),
          notificationController: _notificationController,
        ),
      ),
      (1, (_) => TransactionsScreen(controller: widget.controller)),
      (2, (_) => AnalyticsScreen(controller: widget.controller)),
      (
        3,
        (_) => ProfileScreen(controller: widget.controller, notificationController: _notificationController),
      ),
    ])
      _TabPage(index: index, pages: _pageController, controller: widget.controller, builder: build),
  ];

  void _switchTab(int index) {
    if (_tab.value == index) return;
    HapticFeedback.selectionClick();
    final isNear = (_tab.value - index).abs() == 1;
    _tab.value = index;
    if (!_pageController.hasClients) return;
    // The tabs in between are not drawn on the way.
    if (!isNear) return _pageController.jumpToPage(index);
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int index) {
    if (_tab.value == index) return;
    HapticFeedback.selectionClick();
    _tab.value = index;
  }

  @override
  Widget build(BuildContext context) {
    return GlassBackgroundScaffold(
      hasTopInset: false,
      child: Stack(
        children: [
          // Screen contents centered with responsive max width for Web & Desktop
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: RepaintBoundary(
                child: FadeTransition(
                  opacity: _contentFadeAnimation,
                  child: PageView(
                    controller: _pageController,
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    onPageChanged: _onPageChanged,
                    children: _screens,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top,
            left: 0,
            right: 0,
            child: ListenableBuilder(
              listenable: _notificationController,
              builder: (context, _) => switch (_notificationController.activeBannerNotification) {
                null => const SizedBox.shrink(),
                final banner => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: IosPushBanner(
                      notification: banner,
                      onDismiss: () => _notificationController.dismissActiveNotification(),
                    ),
                  ),
                ),
              },
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _entranceController,
                builder: (context, child) => Transform.translate(
                  offset: Offset(0, _dockSlideAnimation.value),
                  child: Opacity(opacity: _dockFadeAnimation.value, child: child),
                ),
                child: ValueListenableBuilder(valueListenable: _tab, builder: (_, _, _) => _buildDock()),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDock() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.surfaceElevated)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: SizedBox(
              height: _dockHeight,
              child: Row(
                children: [
                  _buildNavItem(0, Icons.home_outlined, tr('Главная')),
                  _buildNavItem(1, Icons.list_rounded, tr('Операции')),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: ScaleTransition(
                      scale: _fabScaleAnimation,
                      child: FloatingActionButton(
                        heroTag: 'main_fab_add',
                        tooltip: tr('Добавить операцию'),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          AddTransactionModal.show(context, widget.controller);
                        },
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onHoney,
                        elevation: 0,
                        highlightElevation: 0,
                        shape: const CircleBorder(),
                        mini: true,
                        child: const Icon(Icons.add_rounded, size: 28),
                      ),
                    ),
                  ),
                  _buildNavItem(2, Icons.bar_chart_rounded, tr('Аналитика')),
                  _buildNavItem(3, Icons.person_outline_rounded, tr('Профиль')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final isActive = _tab.value == index;
    final color = isActive ? AppColors.textPrimary : AppColors.textMuted;

    return Expanded(
      child: Semantics(
        button: true,
        selected: isActive,
        child: InkResponse(
          onTap: () => _switchTab(index),
          radius: 40,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: color),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tab that stays alive but does nothing while it cannot be seen: it is built
/// again, with all that has changed, when its edge comes onto the screen.
class _TabPage extends StatefulWidget {
  final int index;
  final PageController pages;
  final FinanceController controller;
  final WidgetBuilder builder;

  const _TabPage({
    required this.index,
    required this.pages,
    required this.controller,
    required this.builder,
  });

  @override
  State<_TabPage> createState() => _TabPageState();
}

class _TabPageState extends State<_TabPage> with AutomaticKeepAliveClientMixin {
  late bool _isSeen = _isOnScreen;
  bool _isOnTop = true;
  bool _isStale = false;

  @override
  bool get wantKeepAlive => true;

  bool get _isOnScreen {
    final pages = widget.pages;
    final page = pages.hasClients && pages.position.hasContentDimensions
        ? pages.page ?? pages.initialPage.toDouble()
        : pages.initialPage.toDouble();
    return (page - widget.index).abs() < 0.999;
  }

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    widget.pages.addListener(_onMoved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // False while another screen covers the tabs.
    _isOnTop = TickerMode.valuesOf(context).enabled;
  }

  void _onChanged() {
    _isStale = true;
    if (_isSeen && _isOnTop) setState(() {});
  }

  void _onMoved() {
    final isSeen = _isOnScreen;
    if (isSeen == _isSeen) return;
    setState(() => _isSeen = isSeen);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    widget.pages.removeListener(_onMoved);
    super.dispose();
  }

  Widget? _content;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_content == null || _isStale && _isSeen && _isOnTop) {
      _content = widget.builder(context);
      _isStale = false;
    }
    return TickerMode(enabled: _isSeen, child: _content!);
  }
}
