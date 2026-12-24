import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'surface_list.dart';

/// Steps for putting the app or its widgets on the home screen by hand.
class WidgetInstallationGuideModal extends StatefulWidget {
  const WidgetInstallationGuideModal({super.key});

  static Future<void> show(BuildContext context) => SheetFrame.show(
    context,
    title: 'Как добавить на экран',
    child: const WidgetInstallationGuideModal(),
  );

  @override
  State<WidgetInstallationGuideModal> createState() =>
      _WidgetInstallationGuideModalState();
}

class _WidgetInstallationGuideModalState
    extends State<WidgetInstallationGuideModal> {
  static const _androidSteps = [
    'Удерживайте палец на пустом месте рабочего стола.',
    'Нажмите «Виджеты».',
    'Найдите ARC Finance: там пять виджетов.',
    'Удерживайте нужный и перетащите его на экран.',
  ];

  static const _iosSteps = [
    'Откройте сайт приложения в Safari.',
    'Нажмите «Поделиться» — квадрат со стрелкой вверх.',
    'Выберите «На экран „Домой“».',
    'Нажмите «Добавить»: на экране появится значок ARC Finance.',
  ];

  bool _isIos = defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final steps = _isIos ? _iosSteps : _androidSteps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Android')),
            ButtonSegment(value: true, label: Text('iPhone')),
          ],
          selected: {_isIos},
          onSelectionChanged: (value) => setState(() => _isIos = value.first),
        ),
        const SizedBox(height: 20),
        for (final (i, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    step,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_isIos)
          const Padding(
            padding: EdgeInsets.only(bottom: 16),
            child: Text(
              'Виджеты с балансом есть только на Android.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Понятно'),
        ),
      ],
    );
  }
}
