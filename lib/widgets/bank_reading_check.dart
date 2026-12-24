import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';

/// Tells whether the screens of the banks are being read and, if not, why.
class BankReadingCheck extends StatelessWidget {
  /// "on", "off" or "stuck", see WidgetLaunchService.getAccessibilityState.
  final String state;

  /// The last screens, newest first.
  final List<Map<String, dynamic>> log;

  const BankReadingCheck({super.key, required this.state, required this.log});

  static String explain(String state, List<Map<String, dynamic>> log) {
    if (state == 'stuck') {
      return 'Доступ включён, но Android не запустил чтение. Выключите ARC Finance '
          'в специальных возможностях и включите снова.';
    }
    if (state != 'on') {
      return 'Чтение экрана выключено. Если переключатель в настройках серый, '
          'откройте «О приложении» ARC Finance, нажмите три точки вверху и '
          'выберите «Разрешить ограниченные настройки».';
    }
    if (log.isEmpty) {
      return 'Чтение включено, но ни одного экрана банка приложение ещё не видело. '
          'Откройте банк, подождите пару секунд на главном экране и вернитесь сюда.';
    }
    // The way back to this screen may pass other screens of the bank.
    final last = log.firstWhere((e) => e['result'] == 'balance', orElse: () => log.first);
    final bank = last['bank'];
    return switch (last['result']) {
      'balance' => 'Баланс $bank прочитан.',
      'receipt' => 'Последним в $bank прочитан чек. Для баланса откройте главный экран банка.',
      'hidden' => 'В $bank суммы скрыты. Покажите баланс в самом банке, обычно это значок глаза.',
      'empty' => '$bank не отдаёт текст экрана другим приложениям. Баланс можно получать '
          'из уведомлений или вписать самому.',
      'no_balance' => '$bank открыт, но баланс на экране не найден. Скопируйте отчёт и отправьте '
          'разработчику.',
      _ => '$bank прочитан, но это не похоже на главный экран. Если это был он, скопируйте '
          'отчёт и отправьте разработчику.',
    };
  }

  static String report(String state, List<Map<String, dynamic>> log) => [
    'Чтение экрана: $state',
    for (final e in log) ...[
      '',
      '${e['bank']} (${e['package']}): ${e['result']}',
      ...(e['texts'] as List? ?? const []).map((t) => '| $t'),
    ],
  ].join('\n');

  Future<void> _showReport(BuildContext context) {
    final text = report(state, log);
    return showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Отчёт о чтении'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Все цифры заменены нулями. Имена и названия остались: проверьте текст, '
                'прежде чем отправлять.',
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
            child: const Text('Закрыть'),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.of(dialog).pop();
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(content: Text('Отчёт скопирован')),
              );
            },
            child: const Text('Скопировать'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isRead = state == 'on' && log.any((e) => e['result'] == 'balance');
    final time = (log.firstOrNull?['timestamp'] as num?)?.toInt();
    final at = time == null ? null : DateTime.fromMillisecondsSinceEpoch(time);

    return GlassContainer(
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isRead ? 'Чтение работает' : 'Баланс пока не прочитан',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isRead ? AppColors.income : AppColors.primary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            explain(state, log),
            style: const TextStyle(fontSize: 14, height: 1.4, color: Colors.white),
          ),
          if (at != null) ...[
            const SizedBox(height: 6),
            Text(
              'Последний экран: ${AppDateFormatter.formatShortDate(at)}, ${AppDateFormatter.formatTime(at)}',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => _showReport(context),
              child: const Text('Посмотреть отчёт'),
            ),
          ],
        ],
      ),
    );
  }
}
