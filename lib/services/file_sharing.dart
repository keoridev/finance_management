import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Gives a file made here to other apps or to a folder of the person.
abstract final class FileSharing {
  static const _channel = MethodChannel('com.example.finance_management/widget');

  /// Opens the system window «Поделиться». False when there is none.
  static Future<bool> share(Uint8List bytes, {required String name, required String type}) async {
    try {
      return await _channel.invokeMethod<bool>('shareFile', {'name': name, 'type': type, 'bytes': bytes}) ?? false;
    } catch (e) {
      debugPrint('[FileSharing] $e');
      return false;
    }
  }

  /// Asks where to put it. Null when the window was closed, false on failure.
  static Future<bool?> save(Uint8List bytes, {required String name, required String type}) async {
    try {
      return await _channel.invokeMethod<bool>('saveFile', {'name': name, 'type': type, 'bytes': bytes});
    } catch (e) {
      debugPrint('[FileSharing] $e');
      return false;
    }
  }
}
