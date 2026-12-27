import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../l10n/tr.dart';
import '../screens/help_screen.dart';
import '../screens/mbank_sync_screen.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import 'edit_account_modal.dart';
import 'phrase_sheet.dart';
import 'surface_list.dart';

/// What to do in an empty app. Goes away with the first record or the cross.
class FirstSteps extends StatefulWidget {
  final FinanceController controller;

  const FirstSteps({super.key, required this.controller});

  static const closedKey = 'arc_first_steps_closed';

  @override
  State<FirstSteps> createState() => _FirstStepsState();
}

class _FirstStepsState extends State<FirstSteps> {
  /// Until the answer is read nothing is shown, so that it does not blink.
  bool _isClosed = true;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _isClosed = prefs.getBool(FirstSteps.closedKey) ?? false);
    });
  }

  Future<void> _close() async {
    setState(() => _isClosed = true);
    (await SharedPreferences.getInstance()).setBool(FirstSteps.closedKey, true);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (_isClosed || controller.transactions.isNotEmpty || controller.accounts.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('С чего начать'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ),
              IconButton(
                tooltip: tr('Убрать подсказки'),
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary),
                onPressed: _close,
              ),
            ],
          ),
          SurfaceList(
            children: [
              SurfaceRow(
                icon: controller.totalBalance == 0
                    ? Icons.account_balance_wallet_outlined
                    : Icons.check_circle_rounded,
                iconColor: controller.totalBalance == 0 ? null : AppColors.income,
                title: tr('Впишите, сколько денег сейчас'),
                subtitle: tr('На карте, на счёте или наличными'),
                onTap: () => EditAccountForm.show(context, controller, controller.accounts.first),
              ),
              SurfaceRow(
                icon: Icons.edit_note_rounded,
                title: tr('Запишите первую трату'),
                subtitle: tr('Просто напишите: такси 200'),
                onTap: () => PhraseSheet.show(context, controller),
              ),
              SurfaceRow(
                icon: Icons.sync_alt_rounded,
                title: tr('Включите запись платежей из банка'),
                subtitle: tr('Тогда оплаты картой не нужно записывать руками'),
                onTap: () => Navigator.of(context).push(
                  CupertinoPageRoute<void>(builder: (_) => MBankSyncScreen(controller: controller)),
                ),
              ),
              SurfaceRow(
                icon: Icons.help_outline_rounded,
                title: tr('Как всё работает'),
                subtitle: tr('Ответы на частые вопросы'),
                onTap: () => HelpScreen.open(context, controller),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
