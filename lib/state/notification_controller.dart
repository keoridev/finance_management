import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_notification.dart';
import '../models/capybara_tips.dart';
import '../services/widget_launch_service.dart';
import '../utils/browser_notifications.dart';
import '../utils/formatters.dart';
import 'appearance_settings.dart';
import 'finance_controller.dart';
import '../l10n/tr.dart';

/// A short remark about the person's own finances, with one thing to do.
class CapybaraInsight {
  final String title;
  final String body;
  final String actionLabel;

  const CapybaraInsight({
    required this.title,
    required this.body,
    required this.actionLabel,
  });
}

class NotificationController extends ChangeNotifier {
  bool _hourlyReminderEnabled = true;
  bool _winterArcReminderEnabled = true;
  bool _dreamSavingsReminderEnabled = true;
  bool _hasSystemPermission = false;

  AppNotification? _activeBannerNotification;
  Timer? _dismissTimer;
  Timer? _hourlyTimer;
  Timer? _initialEntranceTimer;
  final List<AppNotification> _history = [];
  static int _zenIndex = 0;

  NotificationController() {
    _hasSystemPermission = BrowserNotifications.hasPermission();
    _startSchedules();
    _restoreSettings();
    AppearanceSettings.instance.addListener(_languageChanged);
  }

  static const String _hourlyKey = 'arc_reminder_hourly_enabled';
  static const String _winterKey = 'arc_reminder_winter_enabled';
  static const String _dreamKey = 'arc_reminder_dream_enabled';
  bool _isDisposed = false;

  /// The alarms are registered only after the saved switches are known,
  /// otherwise a disabled reminder would come back on every launch.
  Future<void> _restoreSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _hourlyReminderEnabled = prefs.getBool(_hourlyKey) ?? true;
      _winterArcReminderEnabled = prefs.getBool(_winterKey) ?? true;
      _dreamSavingsReminderEnabled = prefs.getBool(_dreamKey) ?? true;
    } catch (_) {}
    if (_isDisposed) return;
    _scheduleNativeAlarms();
    notifyListeners();
  }

  Future<void> _saveSetting(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  // Getters
  bool get hourlyReminderEnabled => _hourlyReminderEnabled;
  bool get winterArcReminderEnabled => _winterArcReminderEnabled;
  bool get dreamSavingsReminderEnabled => _dreamSavingsReminderEnabled;
  bool get hasSystemPermission => _hasSystemPermission;
  AppNotification? get activeBannerNotification => _activeBannerNotification;
  List<AppNotification> get history => List.unmodifiable(_history);
  String get permissionStatus => BrowserNotifications.getPermissionStatus();

  void toggleHourlyReminder(bool value) {
    _hourlyReminderEnabled = value;
    _saveSetting(_hourlyKey, value);
    _scheduleNativeAlarms();
    notifyListeners();
  }

  void toggleWinterArcReminder(bool value) {
    _winterArcReminderEnabled = value;
    _saveSetting(_winterKey, value);
    _scheduleNativeAlarms();
    notifyListeners();
  }

  void toggleDreamSavingsReminder(bool value) {
    _dreamSavingsReminderEnabled = value;
    _saveSetting(_dreamKey, value);
    _scheduleNativeAlarms();
    notifyListeners();
  }

  Future<void> requestSystemPermission() async {
    final browserGranted = await BrowserNotifications.requestPermission();
    final androidGranted =
        await WidgetLaunchService.requestNotificationPermission();
    _hasSystemPermission = browserGranted || androidGranted;
    notifyListeners();
  }

  AppLanguage _language = AppLanguage.current;

  void _languageChanged() {
    if (_language == AppLanguage.current) return;
    _language = AppLanguage.current;
    _scheduleNativeAlarms();
  }

  /// Android repeats these reminders on its own, even when the app is closed.
  void _scheduleNativeAlarms() {
    _syncReminder(
      isEnabled: _hourlyReminderEnabled,
      id: 201,
      title: tr('Ничего не забыли записать?'),
      body:
          tr('Кофе, такси, продукты: запишите, пока помните сумму.'),
      canReply: true,
    );
    _syncReminder(
      isEnabled: _winterArcReminderEnabled,
      id: 202,
      title: tr('День ещё не отмечен'),
      body:
          tr('Если обошлось без импульсивных трат, отметьте день, чтобы серия не прервалась.'),
      hour: 21,
      skipIfWinterChecked: true,
    );
    _syncReminder(
      isEnabled: _dreamSavingsReminderEnabled,
      id: 203,
      title: tr('Отложить на цель?'),
      body: tr('Даже 100 сом сегодня приближают её.'),
      hour: 19,
    );
  }

  void _syncReminder({
    required bool isEnabled,
    required int id,
    required String title,
    required String body,
    int? hour,
    bool skipIfWinterChecked = false,
    bool canReply = false,
  }) {
    if (!isEnabled) {
      WidgetLaunchService.cancelScheduledNotification(id);
      return;
    }
    WidgetLaunchService.scheduleRepeatingReminder(
      id: id,
      title: title,
      body: body,
      hour: hour,
      skipIfWinterChecked: skipIfWinterChecked,
      canReply: canReply,
    );
  }

  void _startSchedules() {
    _initialEntranceTimer?.cancel();
    _hourlyTimer?.cancel();

    _initialEntranceTimer = Timer(const Duration(seconds: 3), _showTip);
    _hourlyTimer = Timer.periodic(const Duration(minutes: 25), (_) {
      if (_hourlyReminderEnabled) _showTip();
    });
  }

  /// The person can switch the tips off in the settings.
  Future<void> _showTip() async {
    var isEnabled = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      isEnabled = prefs.getBool('arc_capybara_widget_enabled') ?? true;
    } catch (_) {}
    if (!isEnabled || _isDisposed || _activeBannerNotification != null) return;
    triggerCapybaraZenNotification(financeController: financeController);
  }

  /// The source of the numbers for the remarks.
  FinanceController? financeController;

  /// Shows an in-app banner and, unless [inSystemTray] is false, a system
  /// notification.
  void showNotification(
    AppNotification notification, {
    bool inSystemTray = true,
  }) {
    _dismissTimer?.cancel();
    _activeBannerNotification = notification;
    _history.insert(0, notification);
    if (_history.length > 50) _history.removeLast();

    // Trigger platform haptic
    HapticFeedback.mediumImpact();

    if (inSystemTray) {
      WidgetLaunchService.showNativeNotification(
        notification.title,
        notification.body,
      );
      BrowserNotifications.showNotification(
        notification.title,
        body: notification.body,
        icon: 'icons/Icon-192.png',
      );
    }

    notifyListeners();

    // Auto dismiss in-app banner after 7 seconds
    _dismissTimer = Timer(const Duration(milliseconds: 7000), () {
      dismissActiveNotification();
    });
  }

  VoidCallback? onOpenAddModal;
  VoidCallback? onWinterCheckIn;
  VoidCallback? onDepositDream;

  void dismissActiveNotification() {
    _dismissTimer?.cancel();
    _activeBannerNotification = null;
    notifyListeners();
  }

  static String get _addAction => tr('Записать трату');
  static String get _checkInAction => tr('Отметить день');
  static String get _depositAction => tr('Отложить');

  /// Remarks that follow from the numbers in [controller], then general tips.
  static List<CapybaraInsight> getAllInsightsPool(
    FinanceController? controller,
  ) {
    String money(double amount) => CurrencyFormatter.shown(amount);
    final pool = <CapybaraInsight>[];

    if (controller != null) {
      for (final budget in controller.budgets) {
        final spent = controller.getMonthSpending(budget.categoryId);
        if (budget.monthlyLimit > 0 && spent > budget.monthlyLimit) {
          final name = controller.getCategoryById(budget.categoryId)?.name;
          pool.add(
            CapybaraInsight(
              title: tr('Лимит превышен'),
              body:
                  tr('{0}: {1} '
                  'при лимите {2}.', [name ?? tr('Категория'), money(spent), money(budget.monthlyLimit)]),
              actionLabel: _addAction,
            ),
          );
        }
      }

      if (!controller.isWinterCheckedToday && controller.noSpendStreak > 0) {
        pool.add(
          CapybaraInsight(
            title: tr('День ещё не отмечен'),
            body:
                tr('Сейчас {0}. '
                'Отметьте сегодняшний, чтобы не прервать серию.', [streakLabel(controller.noSpendStreak)]),
            actionLabel: _checkInAction,
          ),
        );
      }

      final income = controller.periodIncome;
      final expense = controller.periodExpense;
      if (expense > income && expense > 0) {
        pool.add(
          CapybaraInsight(
            title: tr('Расходы больше доходов'),
            body: tr('За период разница {0}.', [money(expense - income)]),
            actionLabel: _addAction,
          ),
        );
      } else if (income > expense) {
        pool.add(
          CapybaraInsight(
            title: tr('Доходов больше, чем расходов'),
            body:
                tr('За период осталось {0}. '
                'Часть можно отложить.', [money(income - expense)]),
            actionLabel: _depositAction,
          ),
        );
      }

      if (controller.savingsGoals.isNotEmpty) {
        final goal = controller.savingsGoals.first;
        final left = goal.targetAmount - goal.currentAmount;
        if (left > 0) {
          pool.add(
            CapybaraInsight(
              title: goal.title,
              body:
                  tr('Собрано {0}, '
                  'осталось {1}.', [money(goal.currentAmount), money(left)]),
              actionLabel: _depositAction,
            ),
          );
        }
      }
    }

    for (final tip in capybaraTips) {
      pool.add(
        CapybaraInsight(
          title: tr('Совет капибары'),
          body: tip,
          actionLabel: _addAction,
        ),
      );
    }
    return pool;
  }

  static CapybaraInsight getDynamicInsight(
    FinanceController? controller, {
    int offset = 0,
  }) {
    final pool = getAllInsightsPool(controller);
    return pool[offset.abs() % pool.length];
  }

  /// Shows the next remark or tip inside the app.
  void triggerCapybaraZenNotification({
    FinanceController? financeController,
    VoidCallback? onOpenAddModal,
    VoidCallback? onWinterCheckIn,
    VoidCallback? onDepositDream,
  }) {
    final insight = getDynamicInsight(financeController, offset: _zenIndex++);
    final actionLabel = insight.actionLabel;

    VoidCallback actionCallback;
    if (actionLabel == _addAction) {
      actionCallback = () {
        dismissActiveNotification();
        final action = onOpenAddModal ?? this.onOpenAddModal;
        action?.call();
      };
    } else if (actionLabel == _checkInAction) {
      actionCallback = () {
        dismissActiveNotification();
        final action = onWinterCheckIn ?? this.onWinterCheckIn;
        action?.call();
      };
    } else {
      actionCallback = () {
        dismissActiveNotification();
        final action = onDepositDream ?? this.onDepositDream;
        action?.call();
      };
    }

    showNotification(
      AppNotification(
        id: 'capy_${DateTime.now().millisecondsSinceEpoch}',
        type: NotificationType.capybaraZen,
        title: insight.title,
        body: insight.body,
        actionLabel: actionLabel,
        onAction: actionCallback,
      ),
      inSystemTray: false,
    );
  }

  /// Schedules push directly into the OS / Android notification shade
  /// so it appears when user is in another app (Telegram, Browser, etc.) or when app is closed
  void scheduleBackgroundShadePush(
    int seconds,
    String title,
    String body, {
    int id = 101,
  }) {
    BrowserNotifications.scheduleBackgroundPush(seconds, title, body: body);
    WidgetLaunchService.scheduleNotification(
      id: id,
      title: title,
      body: body,
      delaySeconds: seconds,
    );
  }

  /// 1. Hourly Expense Reminder ("каждый 1 час пусть напоминает ничего не забыли написать что потрачено")
  void triggerHourlyExpenseReminder({VoidCallback? onOpenAddModal}) {
    showNotification(
      AppNotification(
        id: 'hourly_${DateTime.now().millisecondsSinceEpoch}',
        type: NotificationType.hourlyExpense,
        title: tr('Ничего не забыли записать?'),
        body:
            tr('Кофе, такси, продукты: запишите, пока помните сумму.'),
        actionLabel: _addAction,
        onAction: () {
          dismissActiveNotification();
          final action = onOpenAddModal ?? this.onOpenAddModal;
          action?.call();
        },
      ),
    );
  }

  /// 2. Winter Arc Check-in Reminder ("если забываю там отметить день на winter будет уведомление")
  void triggerWinterArcReminder({VoidCallback? onCheckIn}) {
    showNotification(
      AppNotification(
        id: 'winter_${DateTime.now().millisecondsSinceEpoch}',
        type: NotificationType.winterArc,
        title: tr('День ещё не отмечен'),
        body:
            tr('Если обошлось без импульсивных трат, отметьте день, чтобы серия не прервалась.'),
        actionLabel: _checkInAction,
        onAction: () {
          dismissActiveNotification();
          final action = onCheckIn ?? onWinterCheckIn;
          action?.call();
        },
      ),
    );
  }

  /// 3. Dream Savings Reminder ("пусть напоминает думаю пора заложить деньги на мечту")
  void triggerDreamSavingsReminder({VoidCallback? onDeposit}) {
    showNotification(
      AppNotification(
        id: 'dream_${DateTime.now().millisecondsSinceEpoch}',
        type: NotificationType.dreamSavings,
        title: tr('Отложить на цель?'),
        body:
            tr('Даже 100 сом сегодня приближают её.'),
        actionLabel: _depositAction,
        onAction: () {
          dismissActiveNotification();
          final action = onDeposit ?? onDepositDream;
          action?.call();
        },
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    AppearanceSettings.instance.removeListener(_languageChanged);
    _initialEntranceTimer?.cancel();
    _dismissTimer?.cancel();
    _hourlyTimer?.cancel();
    super.dispose();
  }
}
