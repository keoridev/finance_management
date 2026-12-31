import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../models/daily_allowance.dart';
import '../models/money_left.dart';
import '../models/quick_payment_shortcut.dart';
import '../models/transaction_type.dart';
import '../utils/formatters.dart';

typedef QuickActionCallback = void Function(TransactionType type);
typedef BankNotificationCallback = void Function(Map<String, dynamic> notification);
typedef BankBalanceScrapedCallback = void Function(Map<String, dynamic> balanceData);
typedef QuickShortcutCallback = void Function(String shortcutKey);

class WidgetLaunchService {
  static const MethodChannel _channel = MethodChannel('com.example.finance_management/widget');
  static QuickActionCallback? onQuickAction;
  static VoidCallback? onWinterCheckin;
  static VoidCallback? onDepositDream;
  static VoidCallback? onWorkoutPenalty;
  static VoidCallback? onOpenDebts;
  static VoidCallback? onOpenPayments;
  static BankNotificationCallback? onBankNotification;
  static BankBalanceScrapedCallback? onBankBalanceScraped;
  static QuickShortcutCallback? onQuickShortcut;

  static String? _cachedInitialAction;

  /// Check and cache if there is an initial widget action before navigation
  static Future<bool> hasPendingWidgetAction() async {
    try {
      final action = await _channel.invokeMethod<String>('getInitialQuickAction');
      if (action != null && action.isNotEmpty) {
        _cachedInitialAction = action;
        return true;
      }
    } catch (_) {}
    return false;
  }

  /// Something was shared into the app while it was open.
  static VoidCallback? onShared;

  /// The app «Команды» of an iPhone.
  static Future<void> openShortcuts() async {
    try {
      await _channel.invokeMethod('openShortcuts');
    } catch (_) {}
  }

  /// The icon on the home screen. Null where it cannot be changed.
  static Future<String?> appIcon() async {
    try {
      return await _channel.invokeMethod<String>('getAppIcon');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> setAppIcon(String name) async {
    try {
      return await _channel.invokeMethod<bool>('setAppIcon', {'name': name}) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> hasShared() async {
    try {
      return await _channel.invokeMethod<bool>('hasShared') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Reads what was shared. Null when there is nothing; throws when the file
  /// cannot be read.
  static Future<Map<String, dynamic>?> readShared() async =>
      _channel.invokeMapMethod<String, dynamic>('readShared');

  /// The QR code on a photo. Null when there is none.
  static Future<String?> readReceiptQr(String path) =>
      _channel.invokeMethod<String>('readReceiptQr', {'path': path});

  /// The letters on a photo of a receipt, read on the phone. Takes seconds.
  static Future<String?> readReceiptText(String path) =>
      _channel.invokeMethod<String>('readReceiptText', {'path': path});

  /// Lets the person pick a PDF and reads it like [readShared]. Null when
  /// nothing was picked.
  static Future<Map<String, dynamic>?> pickStatement() async =>
      _channel.invokeMapMethod<String, dynamic>('pickStatement');

  /// Initialize channel listener for home screen widget clicks and bank notifications
  static Future<void> initialize({
    required QuickActionCallback onAddTransaction,
    VoidCallback? onWinterCheckinAction,
    VoidCallback? onDepositDreamAction,
    VoidCallback? onWorkoutPenaltyAction,
    BankNotificationCallback? onBankNotificationAction,
    BankBalanceScrapedCallback? onBankBalanceScrapedAction,
    QuickShortcutCallback? onQuickShortcutAction,
  }) async {
    onQuickAction = onAddTransaction;
    onWinterCheckin = onWinterCheckinAction;
    onDepositDream = onDepositDreamAction;
    onWorkoutPenalty = onWorkoutPenaltyAction;
    onBankNotification = onBankNotificationAction;
    onBankBalanceScraped = onBankBalanceScrapedAction;
    onQuickShortcut = onQuickShortcutAction;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onShared') {
        onShared?.call();
      } else if (call.method == 'onQuickAction') {
        final action = call.arguments as String?;
        _dispatchAction(action);
      } else if (call.method == 'onBankNotificationReceived') {
        final args = call.arguments;
        if (args is Map) {
          onBankNotification?.call(Map<String, dynamic>.from(args));
        }
      } else if (call.method == 'onBankBalanceScraped') {
        final args = call.arguments;
        if (args is Map) {
          onBankBalanceScraped?.call(Map<String, dynamic>.from(args));
        }
      }
    });

    // Notify native side that Dart handler is active and ready
    try {
      await _channel.invokeMethod('clientReady');
    } catch (_) {}

    // Check if the app was launched by tapping widget button while closed
    await _checkInitialAction();
  }

  static Future<void> _checkInitialAction() async {
    if (_cachedInitialAction != null) {
      final action = _cachedInitialAction;
      _cachedInitialAction = null;
      _dispatchAction(action);
      return;
    }
    try {
      final initialAction = await _channel.invokeMethod<String>('getInitialQuickAction');
      if (initialAction != null) {
        _dispatchAction(initialAction);
      }
    } catch (_) {}
  }

  static void _dispatchAction(String? action) {
    if (action == 'add_expense') {
      onQuickAction?.call(TransactionType.expense);
    } else if (action == 'add_income') {
      onQuickAction?.call(TransactionType.income);
    } else if (action == 'winter_checkin') {
      onWinterCheckin?.call();
    } else if (action == 'deposit_dream') {
      onDepositDream?.call();
    } else if (action == 'workout_penalty') {
      onWorkoutPenalty?.call();
    } else if (action == 'open_debts') {
      onOpenDebts?.call();
    } else if (action == 'open_payments') {
      onOpenPayments?.call();
    } else if (action != null && action.startsWith('debt_reminder:')) {
      onQuickShortcut?.call(action);
    } else if (action != null && action.startsWith('shortcut_dynamic:')) {
      onQuickShortcut?.call(action);
    } else if (action != null && action.startsWith('shortcut:')) {
      final key = action.substring('shortcut:'.length);
      onQuickShortcut?.call(key);
    }
  }

  /// Days since 1970-01-01 of the calendar, as in WidgetStore.kt. The widget
  /// divides the money by the days itself, so it is right without the app.
  static int _dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(1970)).inDays;

  /// Syncs current active balance and Winter Arc streak to Android SharedPreferences and AppWidget providers
  static Future<void> syncBalanceToWidget(
    double balance, {
    int streak = 0,
    bool isWinterChecked = false,
    DateTime? lastWinterCheckIn,
    String? accountName,
    String? todaySpent,
    double spentToday = 0,
    List<QuickPaymentShortcut>? quickButtons,
    DailyAllowance? allowance,
    MoneyLeft? left,
  }) async {
    final formatted = CurrencyFormatter.shownBalance(balance);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('arc_widget_balance_display', formatted);
      await prefs.setInt('arc_widget_winter_streak', streak);
      await prefs.setBool('arc_widget_winter_checked', isWinterChecked);
      if (accountName != null) {
        await prefs.setString('arc_widget_account_name', accountName);
      }
      if (todaySpent != null) {
        await prefs.setString('arc_widget_today_spent', todaySpent);
      }
      if (left != null) await prefs.setString(MoneyLeft.storageKey, left.encode());
      if (allowance != null) {
        await prefs.setInt('arc_widget_free', allowance.free.floor());
        await prefs.setInt('arc_widget_until', _dayNumber(allowance.until));
        await prefs.setBool('arc_widget_to_salary', allowance.isToSalary);
      }
      if (quickButtons != null) {
        for (int i = 0; i < 4; i++) {
          if (i < quickButtons.length) {
            final b = quickButtons[i];
            await prefs.setString('arc_widget_btn_${i}_title', b.title);
            await prefs.setDouble('arc_widget_btn_${i}_amount', b.amount);
            await prefs.setString('arc_widget_btn_${i}_cat', b.categoryId);
          }
        }
      }
    } catch (_) {}

    try {
      await _channel.invokeMethod('syncWidgetData', {
        'balance': formatted,
        'total': balance,
        'spentToday': spentToday,
        'isHidden': CurrencyFormatter.isHidden,
        'streak': streak,
        'isWinterChecked': isWinterChecked,
        'lastCheckIn': lastWinterCheckIn?.millisecondsSinceEpoch,
        'accountName': accountName ?? tr('Общий баланс'),
        'todaySpent': todaySpent ?? tr('Сегодня без трат'),
        if (allowance != null) ...{'free': allowance.free.floor(), 'until': _dayNumber(allowance.until), 'toSalary': allowance.isToSalary},
        if (quickButtons != null)
          'quickButtons': quickButtons.take(4).map((b) => {
            'title': b.title,
            'amount': b.amount,
            'categoryId': b.categoryId,
          }).toList(),
      });
    } catch (_) {}
  }

  /// «app» when ours is on the watch, «watch» when only the watch is there, or «none».
  static Future<String> watchStatus() async {
    try {
      return await _channel.invokeMethod<String>('watchStatus') ?? 'none';
    } catch (_) {
      return 'none';
    }
  }

  /// Request system launcher to pin widget to Android home screen (Android 8.0+)
  static Future<bool> requestPinWidget(String widgetType) async {
    try {
      final res = await _channel.invokeMethod<bool>('pinWidget', {'type': widgetType});
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Null where it is not known.
  static Future<bool?> hasNotificationPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasNotificationPermission');
    } catch (_) {
      return null;
    }
  }

  /// Requests runtime notification permission on Android 13+ (POST_NOTIFICATIONS)
  static Future<bool> requestNotificationPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('requestNotificationPermission');
      return granted ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Sends native system tray notification on Android
  static Future<void> showNativeNotification(String title, String body) async {
    try {
      await _channel.invokeMethod('showNativeNotification', {
        'title': title,
        'body': body,
      });
    } catch (_) {}
  }

  /// Schedule background notification via Android AlarmManager (fires even when app is killed)
  static Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required int delaySeconds,
  }) async {
    try {
      await _channel.invokeMethod('scheduleNotification', {
        'id': id,
        'title': title,
        'body': body,
        'delaySeconds': delaySeconds,
      });
    } catch (_) {}
  }

  /// Opens the speech window of the phone. Null when it was closed; throws when
  /// there is none.
  static Future<String?> listen() => _channel.invokeMethod<String>('listen', {
    'language': AppLanguage.current == AppLanguage.ky ? 'ky-KG' : 'ru-RU',
    'prompt': tr('Например: такси 200'),
  });

  /// Asks Android to put «Записать трату» among the buttons in the shade.
  /// False when the phone cannot be asked and the person has to do it.
  static Future<bool> offerQuickTile() async {
    try {
      return await _channel.invokeMethod<bool>('offerQuickTile') ?? false;
    } catch (_) {
      return false;
    }
  }

  static const String quickLineKey = 'arc_quick_line';

  /// The line in the shade that can be answered with a phrase.
  static Future<void> setQuickLine(bool isOn) async {
    try {
      await _channel.invokeMethod('setQuickLine', isOn);
    } catch (_) {}
  }

  /// The payment told at the camera, see Island.kt.
  static const String islandKey = 'arc_island';

  /// Whether the person has seen a sum in the island of the phone. Absent until
  /// it is checked.
  static const String seenIslandKey = 'arc_island_seen';

  /// `phone`: the island of the phone is used; `open`: Android lets the app into
  /// it; `refused`: it did not take the last sum; `canDraw`: the app may draw its
  /// own; `settings`: the phone has a page for live notifications.
  static Future<Map<String, bool>> islandStatus() async {
    try {
      return await _channel.invokeMapMethod<String, bool>('islandStatus') ?? const {};
    } catch (_) {
      return const {};
    }
  }

  /// The hole for the camera set by hand, in dp, when the phone tells a wrong
  /// one: its size, 0 for what the phone says, and how much lower it is.
  static const String islandHoleKey = 'arc_island_hole';
  static const String islandShiftKey = 'arc_island_shift';

  /// What the phone says about its camera and island, to be sent to support.
  static Future<String?> islandReport() async {
    try {
      return await _channel.invokeMethod<String>('islandReport');
    } catch (_) {
      return null;
    }
  }

  /// Shows a sample. False when the island has nowhere to appear.
  static Future<bool> tryIsland() async {
    try {
      return await _channel.invokeMethod<bool>('tryIsland') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shows a sample of that question in the island.
  static Future<bool> tryCategoryQuestion() async {
    try {
      return await _channel.invokeMethod<bool>('tryCategoryQuestion') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Sends a sample to the island of the phone in four seconds.
  static Future<bool> checkPhoneIsland() async {
    try {
      return await _channel.invokeMethod<bool>('checkPhoneIsland') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openPhoneIslandSettings() async {
    try {
      await _channel.invokeMethod('openPhoneIslandSettings');
    } catch (_) {}
  }

  static Future<void> openQuickRecord() async {
    try {
      await _channel.invokeMethod('openQuickRecord');
    } catch (_) {}
  }

  /// One reminder at the given moment. It survives a restart of the phone. A tap
  /// opens the app with [action].
  static Future<void> scheduleAt({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    String? action,
  }) async {
    try {
      await _channel.invokeMethod('scheduleAt', {
        'id': id,
        'at': at.millisecondsSinceEpoch,
        'title': title,
        'body': body,
        'action': action,
      });
    } catch (_) {}
  }

  /// Cancel background scheduled alarm notification
  static Future<void> cancelScheduledNotification(int id) async {
    try {
      await _channel.invokeMethod('cancelScheduledNotification', {'id': id});
    } catch (_) {}
  }

  /// Check if Android Notification Listener Service permission is granted for MBank push parsing
  static Future<bool> isNotificationListenerEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isNotificationListenerEnabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Open Android system settings to enable notification access for this app
  static Future<void> openNotificationListenerSettings() async {
    try {
      await _channel.invokeMethod('openNotificationListenerSettings');
    } catch (_) {}
  }

  /// Open Android system app notification settings (or listener settings as fallback)
  static Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {
      await openNotificationListenerSettings();
    }
  }

  /// Check if Android Accessibility Service is enabled for direct screen-level receipt reading
  static Future<bool> isAccessibilityServiceEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isAccessibilityServiceEnabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// "on", "off", or "stuck" when it is switched on but Android did not start it.
  static Future<String> getAccessibilityState() async {
    try {
      return await _channel.invokeMethod<String>('getAccessibilityState') ?? 'off';
    } catch (_) {
      return 'off';
    }
  }

  /// The last bank screens and what was read from them, newest first. All
  /// digits in the texts are replaced with zeros.
  static Future<List<Map<String, dynamic>>> getBankScreenLog() async {
    try {
      final raw = await _channel.invokeMethod<String>('getBankScreenLog');
      final list = jsonDecode(raw ?? '[]') as List;
      return [for (final e in list.whereType<Map>()) Map<String, dynamic>.from(e)];
    } catch (_) {
      return const [];
    }
  }

  /// Notifications of banks with a sum but without a word on whether it came or
  /// went, newest first. They are events for FinanceController.importBankEvent
  /// that lack `isIncome`.
  static Future<List<Map<String, dynamic>>> getMissedNotes() async {
    try {
      final list = jsonDecode(await _channel.invokeMethod<String>('getMissedNotes') ?? '[]') as List;
      return [for (final e in list.whereType<Map>()) Map<String, dynamic>.from(e)];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> forgetMissedNote(String eventId) async {
    try {
      await _channel.invokeMethod('forgetMissedNote', {'eventId': eventId});
    } catch (_) {}
  }

  /// Remembers that the balance of [bank] stands between these two texts.
  static Future<bool> teachBalance(String bank, String above, String below) async {
    try {
      return await _channel.invokeMethod<bool>('teachBalance', {
            'bank': bank,
            'above': above,
            'below': below,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> forgetBalance(String bank) async {
    try {
      await _channel.invokeMethod('forgetBalance', {'bank': bank});
    } catch (_) {}
  }

  static Future<Set<String>> getTaughtBanks() async {
    try {
      return (await _channel.invokeListMethod<String>('getTaughtBanks') ?? const []).toSet();
    } catch (_) {
      return const {};
    }
  }

  /// Open Android system Accessibility settings so user can activate screen receipt scanning
  static Future<void> openAccessibilitySettings() async {
    try {
      await _channel.invokeMethod('openAccessibilitySettings');
    } catch (_) {}
  }

  /// Read queued bank notifications captured while app was closed or backgrounded
  /// The queue of Android, see TransactionDeduplicationManager.kt.
  static const String pendingKey = 'arc_pending_bank_notifications';

  static Future<String> getPendingBankNotifications() async {
    try {
      final res = await _channel.invokeMethod<String>('getPendingBankNotifications');
      return res ?? '[]';
    } catch (_) {
      return '[]';
    }
  }

  /// Clear the queue of captured bank notifications
  static Future<void> clearPendingBankNotifications() async {
    try {
      await _channel.invokeMethod('clearPendingBankNotifications');
    } catch (_) {}
  }

  /// Check if SYSTEM_ALERT_WINDOW (display over other apps) permission is granted
  static Future<bool> canDrawOverlays() async {
    try {
      final res = await _channel.invokeMethod<bool>('canDrawOverlays');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Open system settings to grant SYSTEM_ALERT_WINDOW for Capybara filter
  static Future<void> requestOverlayPermission() async {
    try {
      await _channel.invokeMethod('requestOverlayPermission');
    } catch (_) {}
  }

  /// Get shadow scraped bank balance JSON string
  static Future<String> getPendingScrapedBalances() async {
    try {
      final res = await _channel.invokeMethod<String>('getPendingScrapedBalances');
      return res ?? '{}';
    } catch (_) {
      return '{}';
    }
  }

  /// Clear shadow scraped balance
  static Future<void> clearPendingScrapedBalances() async {
    try {
      await _channel.invokeMethod('clearPendingScrapedBalances');
    } catch (_) {}
  }

  /// Synchronize Capybara pre-transaction filter settings to Android SharedPreferences
  static Future<void> syncCapybaraFilterConfig({
    required bool enabled,
    required double threshold,
    required String dreamGoal,
    required double remainingGoal,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('arc_capybara_filter_enabled', enabled);
      await prefs.setDouble('arc_capybara_filter_threshold', threshold);
      await prefs.setString('arc_active_dream_goal', dreamGoal);
      await prefs.setDouble('arc_active_dream_remaining', remainingGoal);
    } catch (_) {}
  }

  /// Synchronize Floating Capy chat-head state to Android SharedPreferences & native service
  static Future<void> syncFloatingCapyConfig({required bool enabled}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('arc_floating_capy_enabled', enabled);
    } catch (_) {}

    try {
      await _channel.invokeMethod('syncFloatingCapy', {'enabled': enabled});
    } catch (_) {}
  }

  /// Pushes the social media blocker state to the Android service.
  ///
  /// The switch in settings (`always` / `off`) wins. While the user has not
  /// touched it, the blocker is only active during a workout penalty.
  static Future<void> syncSocialBlocker({
    required bool hasPenalty,
    String? dreamGoal,
    int pullupsRequired = 20,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // The overlay can switch the blocker off from the Android side.
      await prefs.reload();
      final mode = prefs.getString('arc_social_blocker_mode');
      final isActive = mode == 'always' || (mode != 'off' && hasPenalty);
      await prefs.setBool('arc_social_blocker_enabled', isActive);
      await prefs.setBool('arc_social_blocker_active', isActive);
      await prefs.setInt('arc_blocker_pullups_required', pullupsRequired);
      if (dreamGoal != null) {
        await prefs.setString('arc_blocker_dream_goal', dreamGoal);
      }
    } catch (_) {}
  }

  /// Schedules a reminder that repeats and survives app restarts and reboots:
  /// every hour in the daytime, or daily at [hour]:00.
  static Future<void> scheduleRepeatingReminder({
    required int id,
    required String title,
    required String body,
    int? hour,
    bool skipIfWinterChecked = false,
    bool canReply = false,
  }) async {
    try {
      await _channel.invokeMethod('scheduleRepeatingReminder', {
        'canReply': canReply,
        'id': id,
        'title': title,
        'body': body,
        'hour': hour,
        'skipIfWinterChecked': skipIfWinterChecked,
      });
    } catch (_) {}
  }

  /// Open battery optimization / background restrictions settings (for Xiaomi / Vivo / HyperOS)
  static Future<void> openBatterySettings() async {
    try {
      await _channel.invokeMethod('openBatterySettings');
    } catch (_) {}
  }
}
