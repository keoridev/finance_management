import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'file_sharing.dart';

/// Makes a PNG of what stands under [picture] and gives it to other apps or
/// saves it. Null when the window was closed, false when it did not work.
Future<bool?> sharePicture(GlobalKey picture, {required String name, required bool isSaved}) async {
  try {
    final boundary = picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final bytes = data!.buffer.asUint8List();
    return isSaved
        ? await FileSharing.save(bytes, name: name, type: 'image/png')
        : await FileSharing.share(bytes, name: name, type: 'image/png');
  } catch (e) {
    debugPrint('[sharePicture] $e');
    return false;
  }
}
