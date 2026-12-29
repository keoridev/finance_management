import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/history.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';

/// Picks the time of the history: a week, a month or everything.
class HistoryPeriodSheet extends StatelessWidget {
  final FinanceController controller;
  final HistoryPeriod selected;

  const HistoryPeriodSheet({super.key, required this.controller, required this.selected});

  static Future<HistoryPeriod?> show(BuildContext context, FinanceController controller, HistoryPeriod selected) =>
      SheetFrame.show<HistoryPeriod>(
        context,
        title: tr('За какое время'),
        child: HistoryPeriodSheet(controller: controller, selected: selected),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final account = controller.selectedAccountId;
    final spent = <HistoryPeriod, double>{HistoryPeriod.month(now): 0};
    for (final tx in controller.transactions) {
      if (account != null && tx.accountId != account && tx.toAccountId != account) continue;
      final month = HistoryPeriod.month(tx.date);
      spent[month] = (spent[month] ?? 0) + (tx.type == TransactionType.expense ? tx.amount : 0);
    }
    final months = spent.keys.toList()..sort((a, b) => b.from.compareTo(a.from));

    Widget row(HistoryPeriod period, String title, [double sum = 0]) {
      final isSelected = period == selected;
      return InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).pop(period);
        },
        child: Semantics(
          selected: isSelected,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                if (sum > 0)
                  Text(
                    CurrencyFormatter.shown(-sum, showSign: true),
                    style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                  ),
                SizedBox(
                  width: 30,
                  child: isSelected
                      ? Align(
                          alignment: Alignment.centerRight,
                          child: Icon(Icons.check_rounded, size: 20, color: AppColors.accentText),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(HistoryPeriod.week(now), tr('Эта неделя')),
          row(HistoryPeriod.all(), tr('Всё время')),
          const Divider(),
          for (final month in months) row(month, AppDateFormatter.formatMonthTitle(month.from), spent[month]!),
        ],
      ),
    );
  }
}

/// Leaves only some accounts and categories. The list behind changes at once.
class HistoryFilterSheet extends StatelessWidget {
  final FinanceController controller;
  final ValueNotifier<HistoryQuery> query;
  final History Function() read;

  const HistoryFilterSheet({super.key, required this.controller, required this.query, required this.read});

  static Future<void> show(
    BuildContext context,
    FinanceController controller,
    ValueNotifier<HistoryQuery> query,
    History Function() read,
  ) => SheetFrame.show<void>(
    context,
    title: tr('Показать только'),
    child: HistoryFilterSheet(controller: controller, query: query, read: read),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, query]),
      builder: (context, _) {
        final history = read();
        final ids = query.value.categoryIds;
        final accounts = controller.accounts;
        final account = controller.selectedAccountId;
        final count = history.count;
        final label = TextStyle(fontSize: 14, color: AppColors.textSecondary);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (accounts.length > 1) ...[
              Text(tr('Счёт'), style: label),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final a in accounts)
                    ChoiceChip(
                      label: Text(tr(a.name)),
                      selected: a.id == account,
                      onSelected: (isOn) => controller.setSelectedAccount(isOn ? a.id : null),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            Text(tr('Категория'), style: label),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final id in {...ids, ...history.categories.keys})
                  if (controller.getCategoryById(id) case final category?)
                    FilterChip(
                      avatar: Icon(
                        category.icon,
                        size: 18,
                        color: ids.contains(id) ? AppColors.onHoney : AppColors.ink(category.color),
                      ),
                      showCheckmark: false,
                      label: Text(category.name),
                      selected: ids.contains(id),
                      onSelected: (isOn) => query.value = query.value.withCategories(
                        isOn ? {...ids, id} : ({...ids}..remove(id)),
                      ),
                    ),
              ],
            ),
            if (ids.isEmpty && history.categories.isEmpty) Text(tr('За это время операций нет.'), style: label),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                count == 0
                    ? tr('Ничего не нашлось')
                    : tr('Показать {0} {1}', [
                        count,
                        plural(count, tr('операцию'), tr('операции'), tr('операций')),
                      ]),
              ),
            ),
            if (ids.isNotEmpty || account != null)
              TextButton(
                onPressed: () {
                  controller.setSelectedAccount(null);
                  query.value = query.value.withCategories(const {});
                },
                child: Text(tr('Сбросить')),
              ),
          ],
        );
      },
    );
  }
}
