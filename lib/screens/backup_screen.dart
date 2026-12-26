import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/backup_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/glass_container.dart';
import '../widgets/surface_list.dart';

/// Copies of the records: a file, a schedule, bringing them back.
class BackupScreen extends StatelessWidget {
  final FinanceController controller;

  const BackupScreen({super.key, required this.controller});

  static final BackupService _service = BackupService.instance;

  static Future<void> open(BuildContext context, FinanceController controller) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => BackupScreen(controller: controller)));

  static void _say(ScaffoldMessengerState messenger, String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));

  static String when(DateTime? last) => last == null
      ? 'Копии пока нет'
      : 'Последняя копия ${AppDateFormatter.formatDayMonth(last)} в ${AppDateFormatter.formatTime(last)}';

  Future<void> _save(BuildContext context) async {
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    final isSaved = await _service.saveToFile(controller);
    if (isSaved == true) _say(messenger, 'Копия сохранена');
    if (isSaved == false) _say(messenger, 'Файл не записался. Выберите другую папку');
  }

  Future<void> _copyText(BuildContext context) async {
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: await _service.export(controller)));
    _say(messenger, 'Копия в буфере обмена. Вставьте её туда, где она не потеряется');
  }

  Future<void> _pick(BuildContext context) async {
    HapticFeedback.lightImpact();
    String? text;
    try {
      text = await _service.pickFile();
    } catch (_) {
      text = '';
    }
    if (text != null && context.mounted) await _confirm(context, text);
  }

  Future<void> _paste(BuildContext context) async {
    HapticFeedback.lightImpact();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (context.mounted) await _confirm(context, data?.text ?? '');
  }

  Future<void> _confirm(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final copy = BackupSummary.of(text);
    if (copy == null) return _say(messenger, 'Это не похоже на резервную копию ARC Finance');
    final isAgreed = await SheetFrame.show<bool>(
      context,
      title: 'Заменить записи?',
      child: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _compare(
              copy.date == null ? 'В копии' : 'В копии от ${AppDateFormatter.formatFullDate(copy.date!)}',
              copy.accounts,
              copy.transactions,
            ),
            _compare('Сейчас', controller.accounts.length, controller.transactions.length),
            const SizedBox(height: 8),
            Text(
              'Всё, что записано сейчас, заменится тем, что в копии. Фото к операциям в копию не входят.',
              style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 18),
            ElevatedButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Заменить')),
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Оставить как есть')),
          ],
        ),
      ),
    );
    if (isAgreed != true) return;
    HapticFeedback.mediumImpact();
    final isDone = await _service.restore(copy, controller);
    _say(messenger, isDone ? 'Записи восстановлены' : 'Копия повреждена. Записи остались как были');
  }

  static Widget _compare(String title, int accounts, int transactions) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        Text(
          '$transactions ${plural(transactions, 'операция', 'операции', 'операций')}, '
          '$accounts ${plural(accounts, 'счёт', 'счёта', 'счетов')}',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
      ],
    ),
  );

  Future<void> _setEvery(BuildContext context, int days) async {
    HapticFeedback.selectionClick();
    if (days > 0 && _service.folder == null && !await _service.chooseFolder()) return;
    await _service.setEvery(days);
    if (days > 0) await _service.runIfDue(controller);
  }

  Future<void> _changeFolder() async {
    HapticFeedback.lightImpact();
    if (await _service.chooseFolder()) await _service.runIfDue(controller, isForced: true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _service,
    builder: (context, _) => GlassBackgroundScaffold(
      appBar: AppBar(title: const Text('Резервная копия')),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Text(
                when(_service.last),
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                'В копии счета, операции, долги, подписки, цели и настройки. Фото к операциям в неё не входят. '
                'Файл не зашифрован: кладите его туда, куда заглядываете только вы.',
                style: TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 18),
              ElevatedButton(onPressed: () => _save(context), child: const Text('Сохранить в файл')),
              TextButton(onPressed: () => _pick(context), child: const Text('Восстановить из файла')),
              const SectionTitle('По расписанию'),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final (days, label) in const [(0, 'Не сохранять'), (1, 'Каждый день'), (7, 'Раз в неделю')])
                    ChoiceChip(
                      label: Text(label),
                      selected: _service.every == days,
                      onSelected: (_) => _setEvery(context, days),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (_service.hasFailed && _service.every > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'Копия не записалась: папку переместили, удалили или она недоступна. Выберите её заново.',
                    style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.expense),
                  ),
                ),
              if (_service.every > 0)
                SurfaceRow(
                  icon: Icons.folder_outlined,
                  title: 'Папка',
                  subtitle: _service.folder ?? 'Не выбрана',
                  onTap: _changeFolder,
                ),
              const SizedBox(height: 6),
              Text(
                'Копия пишется, когда вы открываете приложение и её день подошёл. '
                'В папке остаются ${BackupService.kept} последних. '
                'Чтобы она пережила потерю телефона, выберите папку в облаке, если она есть в списке.',
                style: TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary),
              ),
              const SectionTitle('Текстом'),
              SurfaceList(
                children: [
                  SurfaceRow(
                    icon: Icons.copy_rounded,
                    title: 'Скопировать в буфер обмена',
                    onTap: () => _copyText(context),
                  ),
                  SurfaceRow(
                    icon: Icons.content_paste_rounded,
                    title: 'Восстановить из буфера обмена',
                    onTap: () => _paste(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
