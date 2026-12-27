import 'package:flutter/services.dart';
import '../l10n/tr.dart';

/// What the phone has for recognising its owner.
enum Biometrics {
  /// No sensor, or the system is too old for its window.
  none,

  /// There is a sensor, but no finger or face is added in the phone settings.
  empty,

  ready,
}

/// The fingerprint, the face and the screen lock of the phone. The phone itself
/// checks them; the app only gets a yes or a no.
class PhoneLock {
  const PhoneLock();

  static const MethodChannel _channel = MethodChannel('com.example.finance_management/widget');

  Future<Biometrics> biometrics() async {
    try {
      final name = await _channel.invokeMethod<String>('biometrics');
      return Biometrics.values.asNameMap()[name] ?? Biometrics.none;
    } catch (_) {
      return Biometrics.none;
    }
  }

  Future<bool> askBiometrics() => _ask('askBiometrics', {
    'title': tr('Вход в ARC Finance'),
    'cancel': tr('Ввести код'),
  });

  /// Whether the phone itself is locked with a code, a pattern or a password.
  Future<bool> hasScreenLock() => _ask('hasScreenLock');

  Future<bool> askScreenLock() => _ask('askScreenLock', {'title': tr('Подтвердите, что телефон ваш')});

  /// Keeps the sums out of the list of recent apps.
  Future<void> hideInRecents(bool isHidden) async {
    await _ask('hideInRecents', {'isHidden': isHidden});
  }

  Future<bool> _ask(String method, [Map<String, Object?>? arguments]) async {
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } catch (_) {
      return false;
    }
  }
}
