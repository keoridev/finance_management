import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/widget_launch_service.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

/// Tells for every bank whether its screens are being read and, if not, why.
class BankReadingCheck extends StatelessWidget {
  /// "on", "off" or "stuck", see WidgetLaunchService.getAccessibilityState.
  final String state;

  /// The last screens, newest first.
  final List<Map<String, dynamic>> log;

  /// Notifications that could not be understood.
  final List<Map<String, dynamic>> missed;

  /// Banks of the accounts in the app.
  final Set<String> ownBanks;

  /// Banks where the person has pointed to the balance.
  final Set<String> taughtBanks;
  final VoidCallback? onChanged;

  /// Opens the account of the bank to enter its balance by hand.
  final void Function(String bank)? onEnterBalance;

  const BankReadingCheck({
    super.key,
    required this.state,
    required this.log,
    this.missed = const [],
    this.ownBanks = const {},
    this.taughtBanks = const {},
    this.onChanged,
    this.onEnterBalance,
  });

  /// Why nothing is read at all, or null when the reading is on.
  static String? explainState(String state) => switch (state) {
    'on' => null,
    'stuck' =>
      tr('Доступ включён, но Android не запустил чтение. Выключите ARC Finance '
          'в специальных возможностях и включите снова.'),
    _ =>
      tr('Чтение экрана выключено. Если переключатель в настройках серый, '
          'откройте «О приложении» ARC Finance, нажмите три точки вверху и '
          'выберите «Разрешить ограниченные настройки».'),
  };

  /// What happened with the screens of one bank, newest first.
  static String explainBank(List<Map<String, dynamic>> screens) {
    if (screens.isEmpty) {
      return tr('Экран ещё не видели. Откройте банк, подождите пару секунд на '
          'главном экране и вернитесь сюда.');
    }
    // The way back to the app may pass other screens of the bank.
    final last = screens.firstWhere((e) => e['result'] == 'balance', orElse: () => screens.first);
    return switch (last['result']) {
      'balance' => tr('Баланс прочитан.'),
      'receipt' => tr('Прочитан чек. Для баланса откройте главный экран банка.'),
      'hidden' => tr('Суммы скрыты. Покажите баланс в самом банке, обычно это значок глаза.'),
      'empty' =>
        tr('Банк закрыл этот экран от других приложений, прочитать его нельзя. '
            'Впишите баланс один раз: дальше его меняют уведомления банка и ваши записи.'),
      'no_balance' => tr('Экран прочитан, но где на нём баланс, непонятно. Покажите сами.'),
      _ => tr('Экран прочитан, но это не похоже на главный. Если это был он, покажите, где баланс.'),
    };
  }

  static bool _isRead(List<Map<String, dynamic>> screens) =>
      screens.any((e) => e['result'] == 'balance');

  /// The places of a screen that may hold the balance: (above, sum, below).
  static List<(String, String, String)> placesOf(Map<String, dynamic> screen) {
    final texts = (screen['texts'] as List? ?? const []).cast<String>();
    String at(int i) => i >= 0 && i < texts.length ? texts[i] : '';
    final isSum = RegExp(r'^[^\d•*]{0,24}\d[\d .,]*(?:сом|kgs|som|⃀|[сc])?\.?$', caseSensitive: false);
    return [
      for (var i = 0; i < texts.length; i++)
        if (isSum.hasMatch(texts[i].trim())) (at(i - 1), texts[i], at(i + 1)),
    ];
  }

  Future<void> _teach(BuildContext context, String bank, List<Map<String, dynamic>> screens) async {
    final screen = screens.firstWhere((e) => placesOf(e).isNotEmpty);
    final place = await SheetFrame.show<(String, String, String)>(
      context,
      title: tr('Где баланс {0}?', [bank]),
      child: Builder(
        builder: (sheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Это суммы с последнего экрана банка по порядку, сверху вниз. Вместо цифр '
              'нули: сами суммы приложение здесь не хранит. Нажмите ту, что стоит на '
              'месте баланса.'),
              style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            for (final place in placesOf(screen))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(sheet).pop(place),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (place.$1.isNotEmpty) _neighbour(place.$1),
                          Text(
                            place.$2,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (place.$3.isNotEmpty) _neighbour(place.$3),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (place == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final isSaved = await WidgetLaunchService.teachBalance(bank, place.$1, place.$3);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          isSaved
              ? tr('Запомнили. Откройте {0} ещё раз, баланс обновится', [bank])
              : tr('Не удалось запомнить. Попробуйте ещё раз'),
        ),
      ),
    );
    onChanged?.call();
  }

  static Widget _neighbour(String text) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
  );

  static String report(String state, List<Map<String, dynamic>> log, [List<Map<String, dynamic>> missed = const []]) => [
    tr('Чтение экрана: {0}', [state]),
    for (final e in log) ...[
      '',
      '${e['bank']} (${e['package']}): ${e['result']}',
      ...(e['texts'] as List? ?? const []).map((t) => '| $t'),
    ],
    for (final e in missed) ...['', tr('Уведомление {0}', ['${e['bank']}']), '| ${'${e['body']}'.replaceAll(RegExp(r'\d'), '0')}'],
  ].join('\n');

  Future<void> _showReport(BuildContext context) {
    final text = report(state, log, missed);
    return showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr('Отчёт о чтении')),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Все цифры заменены нулями. Имена и названия остались: проверьте текст, '
                'прежде чем отправлять.'),
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Text(text, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(tr('Закрыть')),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.of(dialog).pop();
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(content: Text(tr('Отчёт скопирован'))),
              );
            },
            child: Text(tr('Скопировать')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final problem = explainState(state);
    final banks = {...ownBanks, for (final e in log) e['bank'] as String};

    return GlassContainer(
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Что прочитано'),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          if (problem != null) ...[
            const SizedBox(height: 8),
            Text(
              problem,
              style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.expense),
            ),
          ],
          for (final bank in banks)
            _buildBank(context, bank, [
              for (final e in log)
                if (e['bank'] == bank) e,
            ]),
          if (log.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _showReport(context),
              child: Text(tr('Посмотреть отчёт')),
            ),
        ],
      ),
    );
  }

  Widget _buildBank(BuildContext context, String bank, List<Map<String, dynamic>> screens) {
    final isRead = _isRead(screens);
    final time = (screens.firstOrNull?['timestamp'] as num?)?.toInt();
    final at = time == null ? null : DateTime.fromMillisecondsSinceEpoch(time);
    final isTaught = taughtBanks.contains(bank);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  bank,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isRead ? AppColors.income : AppColors.iosYellow,
                  ),
                ),
              ),
              if (at != null)
                Text(
                  '${AppDateFormatter.formatShortDate(at)}, ${AppDateFormatter.formatTime(at)}',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            explainBank(screens),
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textPrimary),
          ),
          Wrap(
            spacing: 12,
            children: [
              if (screens.any((e) => placesOf(e).isNotEmpty))
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => _teach(context, bank, screens),
                  child: Text(isRead ? tr('Баланс неверный') : tr('Показать, где баланс')),
                ),
              if (!isRead && onEnterBalance != null)
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => onEnterBalance!(bank),
                  child: Text(tr('Вписать баланс')),
                ),
              if (isTaught)
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () async {
                    await WidgetLaunchService.forgetBalance(bank);
                    onChanged?.call();
                  },
                  child: Text(tr('Забыть моё место')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
