import 'package:flutter/foundation.dart';

/// The time of the phone. Tests and pictures put their own here: at night the
/// capybara sleeps, on a holiday the colours are different.
class Clock {
  Clock._();

  @visibleForTesting
  static DateTime Function()? forTests;

  static DateTime now() => (forTests ?? DateTime.now)();

  /// The hours the capybara sleeps.
  static bool get isBedtime {
    final hour = now().hour;
    return hour >= 23 || hour < 6;
  }
}
