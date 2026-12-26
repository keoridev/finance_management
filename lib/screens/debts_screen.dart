import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/debt.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/debt_sheets.dart';
import '../widgets/glass_container.dart';
import '../widgets/surface_list.dart';
import '../l10n/tr.dart';

/// Who owes whom.
class DebtsScreen extends StatelessWidget {
  final FinanceController controller;

  const DebtsScreen({super.key, required this.controller});

  static Future<void> open(BuildContext context, FinanceController controller) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => DebtsScreen(controller: controller)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller.debts,
    builder: (context, _) {
      final book = controller.debts;
      final theirs = book.open(isMine: false);
      final mine = book.open(isMine: true);
      final closed = book.closed;
      return GlassBackgroundScaffold(
        appBar: AppBar(title: Text(tr('Долги'))),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: [
                      if (theirs.isEmpty && mine.isEmpty)
                        Text(
                          tr('Запишите, кто вам должен и кому должны вы. Когда от этого человека '
                          'придёт перевод, долг закроется сам. В день возврата придёт напоминание.'),
                          style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
                        ),
                      if (theirs.isNotEmpty)
                        _Group(
                          title: tr('Вам должны'),
                          total: book.total(isMine: false),
                          color: AppColors.income,
                          debts: theirs,
                          controller: controller,
                        ),
                      if (theirs.isNotEmpty && mine.isNotEmpty) const SizedBox(height: 26),
                      if (mine.isNotEmpty)
                        _Group(
                          title: tr('Вы должны'),
                          total: book.total(isMine: true),
                          color: AppColors.expense,
                          debts: mine,
                          controller: controller,
                        ),
                      if (closed.isNotEmpty) ...[
                        SectionTitle(tr('Закрытые')),
                        for (final debt in closed) DebtRow(debt: debt, controller: controller),
                      ],
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => AddDebtSheet.show(context, controller),
                        child: Text(tr('Записать долг')),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Group extends StatelessWidget {
  final String title;
  final double total;
  final Color color;
  final List<Debt> debts;
  final FinanceController controller;

  const _Group({
    required this.title,
    required this.total,
    required this.color,
    required this.debts,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
      Text(
        CurrencyFormatter.shown(total),
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: color),
      ),
      const SizedBox(height: 6),
      for (final debt in debts) DebtRow(debt: debt, controller: controller),
    ],
  );
}

/// One debt: the person, when to give back, what is left.
class DebtRow extends StatelessWidget {
  final Debt debt;
  final FinanceController controller;

  const DebtRow({super.key, required this.debt, required this.controller});

  String _state(DateTime now) {
    if (!debt.isOpen) return tr('Закрыт {0}', [AppDateFormatter.formatDay(debt.payments.last.date)]);
    final due = debt.due;
    final parts = [
      if (due != null)
        debt.isOverdue(now)
            ? tr('Надо было вернуть {0}', [AppDateFormatter.formatDay(due)])
            : tr('Вернуть {0}', [AppDateFormatter.formatShortDate(due).toLowerCase()]),
      if (debt.note.isNotEmpty) debt.note,
    ];
    return parts.isEmpty ? tr('С {0}', [AppDateFormatter.formatDay(debt.date)]) : parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final isLate = debt.isOverdue(DateTime.now());
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          DebtSheet.show(context, controller, debt.id);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.person,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: debt.isOpen ? AppColors.textPrimary : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _state(DateTime.now()),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: isLate ? AppColors.expense : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFormatter.shown(debt.isOpen ? debt.left : debt.amount),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: debt.isOpen ? AppColors.textPrimary : AppColors.textSecondary,
                    ),
                  ),
                  if (debt.isOpen && debt.paid > 0)
                    Text(
                      tr('из {0}', [CurrencyFormatter.shown(debt.amount)]),
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
