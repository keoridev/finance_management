import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Photos of transactions: one file per transaction, named after its id. The
/// picked file is copied, because the system may clear the original.
class AttachmentService {
  static Directory? _dir;
  static final Map<String, String> _paths = {};

  @visibleForTesting
  static Directory? testDirectory;

  static Future<Directory> _directory() async {
    final known = _dir;
    if (known != null) return known;
    final base = testDirectory ?? await getApplicationDocumentsDirectory();
    return _dir = await Directory(p.join(base.path, 'attachments')).create(recursive: true);
  }

  /// Finds the saved photos.
  static Future<void> init() async {
    _paths.clear();
    _dir = null;
    if (kIsWeb) return;
    try {
      final files = (await (await _directory()).list().toList()).whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      // The newest wins if the app was closed while replacing a photo.
      for (final file in files) {
        _paths[p.basename(file.path).split('~').first] = file.path;
      }
    } catch (e) {
      debugPrint('[AttachmentService] Photos are not available: $e');
    }
  }

  static String _key(String id) => id.replaceAll(RegExp('[^A-Za-z0-9_-]'), '_');

  static String? pathOf(String transactionId) => _paths[_key(transactionId)];

  static Future<bool> save(String transactionId, String sourcePath) async {
    try {
      final key = _key(transactionId);
      final extension = p.extension(sourcePath);
      // A new name on every change, or the old picture would stay in the cache.
      final name = '$key~${DateTime.now().microsecondsSinceEpoch}$extension';
      final file = await File(sourcePath).copy(p.join((await _directory()).path, name));
      final old = _paths[key];
      _paths[key] = file.path;
      if (old != null) await _delete(old);
      return true;
    } catch (e) {
      debugPrint('[AttachmentService] Photo not saved: $e');
      return false;
    }
  }

  static Future<void> remove(String transactionId) async {
    final path = _paths.remove(_key(transactionId));
    if (path != null) await _delete(path);
  }

  static Future<void> clear() async {
    final paths = _paths.values.toList();
    _paths.clear();
    for (final path in paths) {
      await _delete(path);
    }
  }

  static Future<void> _delete(String path) async {
    try {
      await File(path).delete();
    } catch (e) {
      debugPrint('[AttachmentService] Photo not deleted: $e');
    }
  }
}
