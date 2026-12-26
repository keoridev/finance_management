import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../theme/app_colors.dart';
import '../l10n/tr.dart';

/// The photo of a transaction, or the buttons to add one.
class PhotoAttachment extends StatelessWidget {
  final String? path;
  final ValueChanged<String> onPicked;
  final VoidCallback onRemoved;

  const PhotoAttachment({
    super.key,
    required this.path,
    required this.onPicked,
    required this.onRemoved,
  });

  Future<void> _pick(BuildContext context, ImageSource source) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (photo != null) onPicked(photo.path);
    } on PlatformException {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            source == ImageSource.camera
                ? tr('Камера недоступна. Разрешите доступ к ней в настройках телефона')
                : tr('Не удалось открыть галерею'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    final photo = path;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (photo != null) ...[
          Semantics(
            button: true,
            label: tr('Открыть фото'),
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => _PhotoScreen(path: photo)),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.file(
                  File(photo),
                  height: 170,
                  fit: BoxFit.cover,
                  cacheWidth: 1000,
                  errorBuilder: (_, _, _) => SizedBox(
                    height: 60,
                    child: Center(child: Text(tr('Фото не открывается'))),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
        ],
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: () => _pick(context, ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined, size: 20),
              label: Text(photo == null ? tr('Сфотографировать') : tr('Переснять')),
            ),
            TextButton.icon(
              onPressed: () => _pick(context, ImageSource.gallery),
              icon: const Icon(Icons.image_outlined, size: 20),
              label: Text(tr('Из галереи')),
            ),
            if (photo != null)
              TextButton(
                onPressed: onRemoved,
                child: Text(
                  tr('Убрать фото'),
                  style: TextStyle(color: AppColors.expense),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PhotoScreen extends StatelessWidget {
  final String path;

  const _PhotoScreen({required this.path});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      title: Text(tr('Фото'), style: TextStyle(color: Colors.white)),
    ),
    body: SafeArea(
      child: InteractiveViewer(
        maxScale: 5,
        child: Center(child: Image.file(File(path))),
      ),
    ),
  );
}
