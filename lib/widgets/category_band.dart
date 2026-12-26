import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../models/period_report.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';
import 'transaction_group.dart';

/// What the money went on: one woven band of the categories and their list.
class CategoryBand extends StatelessWidget {
  final FinanceController controller;
  final PeriodReport report;

  const CategoryBand({super.key, required this.controller, required this.report});

  void _open(BuildContext context, String id, String name) => SheetFrame.show<void>(
    context,
    title: name,
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final account = controller.selectedAccountId;
        final list = <Transaction>[
          for (final t in controller.transactions)
            if (t.categoryId == id &&
                t.type == TransactionType.expense &&
                !t.date.isBefore(report.from) &&
                t.date.isBefore(report.end) &&
                (account == null || t.accountId == account))
              t,
        ];
        return TransactionGroup(controller: controller, transactions: list, showDate: true);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    // A slice thinner than this says nothing but its list row does.
    final entries = report.byCategory.entries.toList();
    final wide = [
      for (final e in entries)
        if (e.value / report.spent >= 0.03) e,
    ];
    final rest = report.spent - wide.fold(0.0, (sum, e) => sum + e.value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 34,
              child: Row(
                spacing: 2,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final e in wide)
                    Expanded(
                      flex: (e.value / report.spent * 1000).round(),
                      child: ColoredBox(
                        color: controller.getCategoryById(e.key)?.color ?? AppColors.catOther,
                        child: e.value / report.spent < 0.11
                            ? null
                            : Icon(
                                controller.getCategoryById(e.key)?.icon,
                                size: 18,
                                color: AppColors.onHoney,
                              ),
                      ),
                    ),
                  if (rest / report.spent > 0.005)
                    Expanded(
                      flex: (rest / report.spent * 1000).round(),
                      child: ColoredBox(color: AppColors.surfaceElevated),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        for (final MapEntry(key: id, value: amount) in entries) _row(context, id, amount),
      ],
    );
  }

  Widget _row(BuildContext context, String id, double amount) {
    final category = controller.getCategoryById(id);
    final name = category?.name ?? tr('Без категории');
    final before = report.beforeByCategory[id];
    final share = (amount / report.spent * 100).round();
    return InkWell(
      onTap: () => _open(context, id, name),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: category?.color ?? AppColors.catOther,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(category?.icon ?? Icons.receipt_long_outlined, size: 19, color: AppColors.onHoney),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  Text(
                    share < 1 ? tr('меньше 1%') : '$share%',
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.42),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CurrencyFormatter.shown(amount),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (before != null)
                      Text(
                        tr('было {0}', [CurrencyFormatter.shown(before)]),
                        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
