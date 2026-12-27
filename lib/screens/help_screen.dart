import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../models/help_topic.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../widgets/glass_container.dart';
import '../widgets/help.dart';
import '../widgets/pay_day_sheet.dart';
import '../widgets/split_salary_sheet.dart';
import 'backup_screen.dart';
import 'mbank_sync_screen.dart';
import 'security_screen.dart';
import 'statement_screen.dart';

/// Questions and answers, each with a way to the thing it is about.
class HelpScreen extends StatelessWidget {
  final FinanceController controller;

  /// The one that is open from the start.
  final HelpTopic? topic;

  const HelpScreen({super.key, required this.controller, this.topic});

  static void open(BuildContext context, FinanceController controller, {HelpTopic? topic}) =>
      Navigator.of(context).push(
        CupertinoPageRoute<void>(builder: (_) => HelpScreen(controller: controller, topic: topic)),
      );

  (String, VoidCallback)? _action(BuildContext context, HelpTopic topic) {
    void openBanks() => Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => MBankSyncScreen(controller: controller)),
    );
    return switch (topic) {
      HelpTopic.start || HelpTopic.banks => (tr('Включить запись платежей'), openBanks),
      HelpTopic.balance => (tr('Загрузить выписку банка'), () => StatementScreen.pick(context, controller)),
      HelpTopic.allowance => (tr('Указать день зарплаты'), () => PayDaySheet.show(context, controller)),
      HelpTopic.envelopes => (
        tr('Разложить деньги по конвертам'),
        () => SplitSalarySheet.show(context, controller, salary: controller.newSalary),
      ),
      HelpTopic.privacy => (tr('Вход и защита'), () => SecurityScreen.open(context)),
      HelpTopic.backup => (tr('Настроить резервную копию'), () => BackupScreen.open(context, controller)),
      HelpTopic.goals || HelpTopic.streak || HelpTopic.rug => null,
    };
  }

  @override
  Widget build(BuildContext context) => GlassBackgroundScaffold(
    appBar: AppBar(title: Text(tr('Как всё работает'))),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            for (final each in HelpTopic.values)
              Theme(
                // The tile draws lines above and below itself.
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: Material(
                  type: MaterialType.transparency,
                  child: ExpansionTile(
                    initiallyExpanded: each == (topic ?? HelpTopic.start),
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(left: 40, bottom: 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    leading: Icon(each.icon, size: 22),
                    minTileHeight: 58,
                    iconColor: AppColors.accentText,
                    collapsedIconColor: AppColors.textSecondary,
                    title: Text(
                      each.title,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    children: [
                      HelpText(each),
                      if (_action(context, each) case (final label, final onPressed))
                        TextButton(
                          onPressed: onPressed,
                          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 8)),
                          child: Text(label),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
