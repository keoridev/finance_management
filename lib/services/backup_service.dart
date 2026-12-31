import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../state/appearance_settings.dart';
import '../state/debt_book.dart';
import '../state/envelope_book.dart';
import '../state/finance_controller.dart';
import 'merchant_memory_service.dart';
import 'payment_warnings.dart';
import 'storage_service.dart';

/// What is inside a copy, to show before it replaces the records.
class BackupSummary {
  final String text;
  final DateTime? date;
  final int accounts;
  final int transactions;

  const BackupSummary(this.text, this.date, this.accounts, this.transactions);

  /// Null when [text] is not a copy.
  static BackupSummary? of(String text) {
    try {
      final data = jsonDecode(text) as Map<String, dynamic>;
      final accounts = data['accounts'] as List, transactions = data['transactions'] as List;
      if (accounts.isEmpty) return null;
      return BackupSummary(
        text,
        DateTime.tryParse('${data['exported_at']}'),
        accounts.length,
        transactions.length,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Copies of everything that is written down, as files.
class BackupService extends ChangeNotifier {
  BackupService._();
  static final BackupService instance = BackupService._();

  static const MethodChannel _channel = MethodChannel('com.example.finance_management/widget');
  static const String _everyKey = 'arc_backup_every_days';
  static const String _folderKey = 'arc_backup_folder_name';
  static const String _lastKey = 'arc_backup_last';
  static const String _failedKey = 'arc_backup_failed';

  /// Of the copies made by themselves. Those saved by hand are never deleted.
  static const int kept = 5;

  /// Settings that go to the copy. Keys of paid services do not.
  static const List<String> _settings = [
    DebtBook.storageKey,
    EnvelopeBook.storageKey,
    'arc_pay_days',
    PaymentWarnings.isOnKey,
    'arc_ignored_subscriptions',
    'arc_told_subscriptions',
    'arc_learned_merchants_v2',
    'arc_hidden_bank_accounts',
    'arc_joined_bank_events',
    'arc_card_accounts',
    'arc_accent',
    'arc_second',
    'arc_ground',
    'arc_home_order',
    'arc_home_hidden',
    'arc_show_tyiyn',
    'arc_language',
    'arc_scene',
    'arc_clothes',
    'arc_person_name',
    AppearanceSettings.patternKey,
    AppearanceSettings.liveSceneKey,
    AppearanceSettings.swipeKey,
    AppearanceSettings.headerKey,
    AppearanceSettings.softKey,
    AppearanceSettings.tintedKey,
    AppearanceSettings.blackKey,
    AppearanceSettings.furKey,
    AppearanceSettings.earnedKey,
    AppearanceSettings.holidaysKey,
    AppearanceSettings.ownColorKey,
  ];

  int _every = 0;
  String? _folder;
  DateTime? _last;
  bool _hasFailed = false;
  bool _isRunning = false;

  /// Days between the copies that are made by themselves. 0: never.
  int get every => _every;
  String? get folder => _folder;
  DateTime? get last => _last;

  /// The last copy could not be written: the folder was moved or deleted.
  bool get hasFailed => _hasFailed;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _every = prefs.getInt(_everyKey) ?? 0;
    _folder = prefs.getString(_folderKey);
    _last = DateTime.tryParse(prefs.getString(_lastKey) ?? '');
    _hasFailed = prefs.getBool(_failedKey) ?? false;
    notifyListeners();
  }

  Future<String> export(FinanceController controller) async {
    await controller.saveToStorage();
    final data = jsonDecode(await StorageService.exportBackup()) as Map<String, dynamic>;
    final prefs = await SharedPreferences.getInstance();
    data['settings'] = {
      for (final key in _settings)
        if (prefs.get(key) case final value?) key: value,
    };
    return jsonEncode(data);
  }

  Future<bool> restore(BackupSummary copy, FinanceController controller) async {
    // A change made a moment ago is written with a delay. Later it would land on
    // top of the copy and wipe it.
    await controller.saveToStorage();
    if (!await StorageService.importBackup(copy.text)) return false;
    final settings = (jsonDecode(copy.text) as Map<String, dynamic>)['settings'];
    // An old copy knows nothing about them: then they stay as they are.
    if (settings is Map) {
      final prefs = await SharedPreferences.getInstance();
      for (final key in _settings) {
        final value = settings[key];
        await switch (value) {
          final String v => prefs.setString(key, v),
          final bool v => prefs.setBool(key, v),
          final int v => prefs.setInt(key, v),
          final List v => prefs.setStringList(key, [for (final e in v) '$e']),
          _ => prefs.remove(key),
        };
      }
    }
    controller.debts.forgetReminders();
    await controller.loadFromStorage();
    controller.debts.setReminders();
    MerchantMemoryService.reset();
    await MerchantMemoryService.init();
    await AppearanceSettings.instance.load();
    return true;
  }

  static String _two(int n) => '$n'.padLeft(2, '0');
  static String _day(DateTime t) => 'arc-finance-${t.year}-${_two(t.month)}-${_two(t.day)}';

  /// Asks where to put the file. Null when the window was closed.
  Future<bool?> saveToFile(FinanceController controller) async {
    final now = DateTime.now();
    final text = await export(controller);
    bool? isSaved;
    try {
      isSaved = await _channel.invokeMethod<bool>('saveFile', {'name': '${_day(now)}.json', 'text': text});
    } catch (_) {
      isSaved = false;
    }
    if (isSaved == true) await _remember(now, hasFailed: _hasFailed);
    return isSaved;
  }

  /// The text of the file the person picks, null when the window was closed.
  /// Throws [PlatformException] when it cannot be read.
  Future<String?> pickFile() => _channel.invokeMethod<String>('pickTextFile');

  /// Asks for the folder of the regular copies. False when none was chosen.
  Future<bool> chooseFolder() async {
    try {
      final name = await _channel.invokeMethod<String>('pickBackupFolder');
      if (name == null) return false;
      _folder = name;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_folderKey, name);
      await _remember(_last, hasFailed: false);
      return true;
    } catch (e) {
      debugPrint('[BackupService] No folder: $e');
      return false;
    }
  }

  Future<void> setEvery(int days) async {
    _every = days;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_everyKey, days);
  }

  bool isDue(DateTime now) {
    if (_every == 0 || _folder == null) return false;
    final last = _last;
    if (last == null) return true;
    // By calendar days: a copy of yesterday evening is old this morning.
    return DateTime.utc(now.year, now.month, now.day)
            .difference(DateTime.utc(last.year, last.month, last.day))
            .inDays >=
        _every;
  }

  /// Makes the regular copy when its day has come, or right away with [isForced].
  Future<bool> runIfDue(FinanceController controller, {bool isForced = false}) async {
    final now = DateTime.now();
    if (_isRunning || !controller.isStorageLoaded || !(isForced || isDue(now))) return false;
    _isRunning = true;
    try {
      final isDone =
          await _channel.invokeMethod<bool>('writeBackup', {
            'name': '${_day(now)}-${_two(now.hour)}${_two(now.minute)}.json',
            'text': await export(controller),
            'keep': kept,
          }) ??
          false;
      await _remember(isDone ? now : _last, hasFailed: !isDone);
      return isDone;
    } catch (e) {
      debugPrint('[BackupService] Copy failed: $e');
      await _remember(_last, hasFailed: true);
      return false;
    } finally {
      _isRunning = false;
    }
  }

  Future<void> _remember(DateTime? last, {required bool hasFailed}) async {
    _last = last;
    _hasFailed = hasFailed;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (last != null) await prefs.setString(_lastKey, last.toIso8601String());
    await prefs.setBool(_failedKey, hasFailed);
  }
}
