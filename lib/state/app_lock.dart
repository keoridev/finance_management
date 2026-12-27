import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../services/phone_lock.dart';
import '../utils/clock.dart';

/// How long the app may be left before it asks for the code again.
enum LockDelay {
  none(Duration.zero, 'Сразу'),
  minute(Duration(minutes: 1), 'Через минуту'),
  five(Duration(minutes: 5), 'Через 5 минут');

  final Duration time;
  final String _title;

  const LockDelay(this.time, this._title);

  String get title => tr(_title);
}

/// The code of the app. It is off until the person sets one. It keeps other
/// people away from the screen; the data on the phone is not encrypted by it.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  AppLock({this.phone = const PhoneLock()});

  static AppLock instance = AppLock();

  final PhoneLock phone;

  static const int codeLength = 4;

  /// Wrong codes in a row before the first pause.
  static const int _freeMisses = 5;
  static const List<Duration> _pauses = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  static const _hashKey = 'arc_lock_hash';
  static const _saltKey = 'arc_lock_salt';
  static const _biometricsKey = 'arc_lock_biometrics';
  static const _delayKey = 'arc_lock_delay';
  static const _missesKey = 'arc_lock_misses';
  static const _missedAtKey = 'arc_lock_missed_at';
  static const _recoverKey = 'arc_lock_can_recover';

  String? _hash;
  String _salt = '';
  bool _usesBiometrics = false;
  LockDelay _delay = LockDelay.minute;
  int _misses = 0;
  DateTime? _missedAt;
  bool _canRecover = false;

  bool _isLocked = false;
  bool _isAway = false;
  bool _isAsking = false;
  DateTime? _leftAt;

  bool get isOn => _hash != null;
  bool get isLocked => _isLocked;
  bool get usesBiometrics => isOn && _usesBiometrics;
  LockDelay get delay => _delay;

  /// The screen lock of the phone can replace a forgotten code. It has to have
  /// been there while the owner was in: otherwise anyone could add one.
  bool get canRecover => _canRecover;

  /// The app is in the list of recent apps, and its picture must be empty.
  bool get isCovered => isOn && !_isLocked && _isAway;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _hash = prefs.getString(_hashKey);
    _salt = prefs.getString(_saltKey) ?? '';
    _usesBiometrics = prefs.getBool(_biometricsKey) ?? false;
    _delay = LockDelay.values.asNameMap()[prefs.getString(_delayKey)] ?? LockDelay.minute;
    _misses = prefs.getInt(_missesKey) ?? 0;
    _missedAt = DateTime.tryParse(prefs.getString(_missedAtKey) ?? '');
    _canRecover = prefs.getBool(_recoverKey) ?? false;
    _isLocked = isOn;
    if (isOn) phone.hideInRecents(true);
    notifyListeners();
  }

  static String _hashOf(String code, String salt) {
    final mac = Hmac(sha256, utf8.encode(salt));
    var bytes = utf8.encode(code) as List<int>;
    for (var i = 0; i < 2000; i++) {
      bytes = mac.convert(bytes).bytes;
    }
    return base64Encode(bytes);
  }

  Future<void> setCode(String code) async {
    final random = math.Random.secure();
    _salt = base64Encode([for (var i = 0; i < 16; i++) random.nextInt(256)]);
    _hash = _hashOf(code, _salt);
    _forgetMisses();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_saltKey, _salt);
    await prefs.setString(_hashKey, _hash!);
    await phone.hideInRecents(true);
    notifyListeners();
    await _checkRecovery();
  }

  Future<void> turnOff() async {
    _hash = null;
    _usesBiometrics = false;
    _isLocked = false;
    _forgetMisses();
    final prefs = await SharedPreferences.getInstance();
    for (final key in [_hashKey, _saltKey, _biometricsKey, _recoverKey]) {
      await prefs.remove(key);
    }
    await phone.hideInRecents(false);
    notifyListeners();
  }

  void setDelay(LockDelay delay) {
    _delay = delay;
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) => prefs.setString(_delayKey, delay.name));
  }

  /// Turning it on asks for the finger once, to be sure that it works.
  Future<bool> setBiometrics(bool isOn) async {
    if (isOn && !await _asked(phone.askBiometrics)) return false;
    _usesBiometrics = isOn;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool(_biometricsKey, isOn);
    return true;
  }

  /// How long to wait before the next try, zero when there is no need to.
  Duration get pause {
    final missedAt = _missedAt;
    if (_misses < _freeMisses || missedAt == null) return Duration.zero;
    final all = _pauses[math.min(_misses - _freeMisses, _pauses.length - 1)];
    final passed = Clock.now().difference(missedAt);
    // The clock was moved back.
    if (passed.isNegative) return all;
    return passed >= all ? Duration.zero : all - passed;
  }

  /// Checks [code] and counts the wrong ones.
  bool check(String code) {
    if (pause > Duration.zero) return false;
    if (_hashOf(code, _salt) == _hash) {
      _forgetMisses();
      return true;
    }
    _misses++;
    _missedAt = Clock.now();
    _saveMisses();
    notifyListeners();
    return false;
  }

  bool unlock(String code) {
    if (!check(code)) return false;
    _open();
    return true;
  }

  Future<bool> unlockWithBiometrics() async {
    if (!usesBiometrics || _isAsking || !await _asked(phone.askBiometrics)) return false;
    _open();
    return true;
  }

  /// The code is forgotten: the lock of the phone proves the owner, and the
  /// code is turned off.
  Future<bool> recover() async {
    if (!_canRecover || _isAsking || !await _asked(phone.askScreenLock)) return false;
    await turnOff();
    return true;
  }

  void _open() {
    _isLocked = false;
    _forgetMisses();
    notifyListeners();
    _checkRecovery();
  }

  Future<void> _checkRecovery() async {
    _canRecover = await phone.hasScreenLock();
    (await SharedPreferences.getInstance()).setBool(_recoverKey, _canRecover);
  }

  /// A window of the phone over the app is not leaving the app.
  Future<bool> _asked(Future<bool> Function() ask) async {
    _isAsking = true;
    try {
      return await ask();
    } finally {
      _isAsking = false;
      _leftAt = null;
    }
  }

  void _forgetMisses() {
    if (_misses == 0) return;
    _misses = 0;
    _missedAt = null;
    _saveMisses();
  }

  Future<void> _saveMisses() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_missesKey, _misses);
    await prefs.setString(_missedAtKey, _missedAt?.toIso8601String() ?? '');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!isOn || _isAsking) return;
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      _leftAt ??= Clock.now();
    }
    if (state == AppLifecycleState.resumed) {
      final leftAt = _leftAt;
      _leftAt = null;
      if (leftAt != null && !_isLocked) {
        final gone = Clock.now().difference(leftAt);
        // A negative time: the clock was moved back.
        if (gone.isNegative || gone >= _delay.time) _isLocked = true;
      }
    }
    // Android empties the picture itself; there the app also loses the focus
    // under the notifications, which is no reason to blink.
    _isAway = state != AppLifecycleState.resumed && defaultTargetPlatform == TargetPlatform.iOS;
    notifyListeners();
  }

  /// Back must not close a screen under the lock. Added before the app is
  /// started, so it is asked first.
  @override
  Future<bool> didPopRoute() async {
    if (!_isLocked) return false;
    unawaited(SystemNavigator.pop());
    return true;
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) => _isLocked;
}
