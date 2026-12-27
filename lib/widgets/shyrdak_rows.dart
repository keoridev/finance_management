import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/shyrdak.dart';
import '../screens/shyrdak_screen.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/clock.dart';
import '../utils/formatters.dart';
import 'shyrdak_view.dart';
import 'surface_list.dart';

/// The rug of the month in the analytics; a tap opens it.
class ShyrdakSection extends StatelessWidget {
  final FinanceController controller;
  final DateTime month;

  const ShyrdakSection({super.key, required this.controller, required this.month});

  @override
  Widget build(BuildContext context) {
    final rug = Shyrdak.of(controller.transactions, month, Clock.now());
    void open() => ShyrdakScreen.open(context, controller, month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Шырдак месяца'),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
            ),
            TextButton(
              onPressed: open,
              style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 8)),
              child: Text(tr('Открыть')),
            ),
          ],
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            open();
          },
          child: ShyrdakView(rug: rug, categoryOf: controller.getCategoryById),
        ),
        const SizedBox(height: 8),
        Text(
          rug.isDone
              ? tr('Каждый день пришил кусочек цвета своих трат.')
              : tr('Пришито {0} из {1}. Каждый день добавляет кусочек.', [rug.sewn, rug.pieces.length]),
          style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

/// In the first days of a month: the rug of the last one is finished.
class FinishedRugRow extends StatelessWidget {
  final FinanceController controller;
  final DateTime month;

  const FinishedRugRow({super.key, required this.controller, required this.month});

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: ShyrdakView(
              rug: Shyrdak.of(controller.transactions, month, Clock.now()),
              categoryOf: controller.getCategoryById,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Готов шырдак: {0}', [AppDateFormatter.formatMonthYear(month)]),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                RowAction(
                  label: tr('Посмотреть'),
                  onPressed: () {
                    controller.seeRug(month);
                    ShyrdakScreen.open(context, controller, month);
                  },
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Скрыть'),
            visualDensity: VisualDensity.compact,
            onPressed: () {
              HapticFeedback.selectionClick();
              controller.seeRug(month);
            },
            icon: Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary),
          ),
        ],
      ),
    ),
  );
}
