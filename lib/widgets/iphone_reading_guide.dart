import 'package:flutter/material.dart';
import '../services/widget_launch_service.dart';
import '../theme/app_colors.dart';
import '../l10n/tr.dart';

/// How payments get into the app on an iPhone, where no app may look at the
/// screen of another: through «Команды», which the person sets up once.
class IphoneReadingGuide extends StatefulWidget {
  const IphoneReadingGuide({super.key});

  @override
  State<IphoneReadingGuide> createState() => _IphoneReadingGuideState();
}

class _IphoneReadingGuideState extends State<IphoneReadingGuide> {
  static const _ways = [
    (
      name: 'По крышке',
      about:
          'Откройте чек или главный экран банка и дважды постучите по задней крышке. '
          'iPhone сделает снимок, приложение найдёт в нём сумму и покажет запись в Dynamic Island. '
          'Там же её можно отменить.',
      steps: [
        'В «Командах» нажмите «+» и добавьте действие «Сделать снимок экрана».',
        'Следом добавьте действие ARC Finance «Прочитать экран банка».',
        'Назовите команду «Записать» и сохраните.',
        'Откройте Настройки, Универсальный доступ, Касание, Касание задней панели.',
        'Выберите «Двойное касание» и команду «Записать».',
      ],
      note: 'Нужен iPhone 8 или новее. Снимок читается на телефоне и никуда не отправляется.',
    ),
    (
      name: 'Apple Pay',
      about:
          'Каждая оплата телефоном записывается сама: сумму и магазин передаёт Wallet. '
          'Карта банка должна быть добавлена в Apple Pay.',
      steps: [
        'В «Командах» откройте вкладку «Автоматизация» и нажмите «+».',
        'Выберите «Транзакция» (на новых iOS это «Wallet») и отметьте свои карты.',
        'Включите «Немедленный запуск».',
        'Добавьте действие ARC Finance «Записать оплату Apple Pay».',
        'В поля «Сумма», «Продавец» и «Карта» подставьте такие же поля из «Входные данные команды».',
      ],
      note: 'Оплата по QR и переводы сюда не попадают, для них есть касание по крышке.',
    ),
    (
      name: 'SMS',
      about: 'Если банк присылает SMS об оплатах, они записываются сами. Коды и реклама пропускаются.',
      steps: [
        'В «Командах» откройте «Автоматизация», нажмите «+» и выберите «Сообщение».',
        'В «Отправитель» укажите банк, а в «Сообщение содержит» слово «сом» или «KGS».',
        'Включите «Немедленный запуск».',
        'Добавьте действие ARC Finance «Прочитать сообщение банка».',
        'В поле «Текст» подставьте «Входные данные команды».',
      ],
      note: 'Push-уведомления банков iPhone другим приложениям не передаёт, только SMS.',
    ),
  ];

  int _way = 0;

  @override
  Widget build(BuildContext context) {
    final way = _ways[_way];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final (i, w) in _ways.indexed) ButtonSegment(value: i, label: Text(tr(w.name))),
          ],
          selected: {_way},
          onSelectionChanged: (value) => setState(() => _way = value.first),
        ),
        const SizedBox(height: 20),
        Text(tr(way.about), style: TextStyle(fontSize: 16, height: 1.45, color: AppColors.textPrimary)),
        const SizedBox(height: 20),
        for (final (i, step) in way.steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 17,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: AppColors.secondaryText,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    tr(step),
                    style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        ElevatedButton(
          onPressed: WidgetLaunchService.openShortcuts,
          child: Text(tr('Открыть «Команды»')),
        ),
        const SizedBox(height: 14),
        Text(
          tr('{0} Действия появляются в «Командах» на iOS 17 и новее.', [tr(way.note)]),
          style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
