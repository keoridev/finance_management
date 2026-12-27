import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/help_topic.dart';
import 'help.dart';
import '../models/envelope.dart';
import '../state/envelope_book.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'envelope_view.dart';
import 'goal_sheet.dart';
import 'split_salary_sheet.dart';
import 'surface_list.dart';
import 'transaction_group.dart';

/// «Осталось 3 200 сом из 8 000 сом», or how much more than put in was spent.
String envelopeLeftText(EnvelopeState state) {
  final all = CurrencyFormatter.shown(state.envelope.amount);
  if (state.id == Envelope.savingsId) {
    return state.left <= 0
        ? tr('Отложено {0} из {1}', [CurrencyFormatter.shown(state.spent), all])
        : tr('Осталось отложить {0} из {1}', [CurrencyFormatter.shown(state.left), all]);
  }
  return state.left < 0
      ? tr('Потрачено больше на {0}', [CurrencyFormatter.shown(-state.left)])
      : tr('Осталось {0} из {1}', [CurrencyFormatter.shown(state.left), all]);
}

/// The salary has come: offers to put it into envelopes.
class NewSalaryRow extends StatelessWidget {
  final FinanceController controller;
  final NewSalary salary;

  const NewSalaryRow({super.key, required this.controller, required this.salary});

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: EnvelopeView(color: AppColors.primary, icon: Icons.payments_outlined, share: 1, height: 48),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Пришла зарплата {0}', [CurrencyFormatter.shown(salary.amount)]),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                RowAction(
                  label: controller.envelopes.isMore(salary.date)
                      ? tr('Добавить в конверты')
                      : tr('Разложить по конвертам'),
                  onPressed: () => SplitSalarySheet.show(context, controller, salary: salary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tr('Не раскладывать'),
            visualDensity: VisualDensity.compact,
            onPressed: () {
              HapticFeedback.selectionClick();
              controller.envelopes.decline(salary);
            },
            icon: Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary),
          ),
        ],
      ),
    ),
  );
}

/// The envelopes with what is left in them.
class EnvelopesSection extends StatelessWidget {
  final FinanceController controller;

  const EnvelopesSection({super.key, required this.controller});

  static const _inRow = 4;

  @override
  Widget build(BuildContext context) {
    final states = controller.envelopeStates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      tr('Конверты'),
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                    ),
                  ),
                  const HelpButton(HelpTopic.envelopes),
                ],
              ),
            ),
            TextButton(
              onPressed: () => SplitSalarySheet.show(context, controller),
              style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 8)),
              child: Text(tr('Изменить')),
            ),
          ],
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < states.length; i += _inRow)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                for (var j = i; j < i + _inRow; j++)
                  Expanded(child: j < states.length ? _envelope(context, states[j]) : const SizedBox.shrink()),
              ],
            ),
          ),
      ],
    );
  }

  Widget _envelope(BuildContext context, EnvelopeState state) {
    final category = controller.getCategoryById(Envelope.faceOf(state.id));
    final title = Envelope.titleOf(state.id, category);
    final isSaved = state.id == Envelope.savingsId && state.left <= 0;
    final isOver = state.left < 0 && !isSaved;
    return Semantics(
      button: true,
      label: '$title. ${envelopeLeftText(state)}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          HapticFeedback.selectionClick();
          EnvelopeSheet.show(context, controller, state.id, title);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EnvelopeView(
              color: Envelope.colorOf(state.id, category),
              icon: category?.icon ?? Icons.category_outlined,
              share: state.share,
            ),
            const SizedBox(height: 7),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                isSaved ? tr('Отложено') : CurrencyFormatter.shown(state.left, showSign: isOver, withDecimals: false),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: isOver
                      ? AppColors.expense
                      : isSaved
                      ? AppColors.income
                      : AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One envelope: what is left and what it went for.
class EnvelopeSheet extends StatelessWidget {
  final FinanceController controller;
  final String envelopeId;

  const EnvelopeSheet({super.key, required this.controller, required this.envelopeId});

  static Future<void> show(BuildContext context, FinanceController controller, String id, String title) =>
      SheetFrame.show<void>(
        context,
        title: title,
        child: EnvelopeSheet(controller: controller, envelopeId: id),
      );

  void _save(BuildContext context, double left) {
    final goals = controller.savingsGoals.where((g) => !g.isCompleted).toList();
    if (goals.isEmpty) {
      EditGoalSheet.show(context, controller);
    } else if (goals.length == 1) {
      GoalSheet.show(context, controller, goals.single, amount: left);
    } else {
      SheetFrame.show<void>(
        context,
        title: tr('В какую копилку'),
        child: Builder(
          builder: (context) => SurfaceList(
            children: [
              for (final goal in goals)
                SurfaceRow(
                  icon: Icons.savings_outlined,
                  title: tr(goal.title),
                  subtitle: tr('{0} из {1}', [
                    CurrencyFormatter.shown(goal.currentAmount),
                    CurrencyFormatter.shown(goal.targetAmount),
                  ]),
                  onTap: () {
                    Navigator.of(context).pop();
                    GoalSheet.show(context, controller, goal, amount: left);
                  },
                ),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final state = controller.envelopeStates.where((e) => e.id == envelopeId).firstOrNull;
      final plan = controller.envelopes.plan;
      if (state == null || plan == null) return const SizedBox.shrink();
      final category = controller.getCategoryById(Envelope.faceOf(envelopeId));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: SizedBox(
              width: 148,
              child: EnvelopeView(
                color: Envelope.colorOf(state.id, category),
                icon: category?.icon ?? Icons.category_outlined,
                share: state.share,
                height: 106,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            envelopeLeftText(state),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: state.left < 0 && envelopeId != Envelope.savingsId ? AppColors.expense : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Считаются траты с {0}', [AppDateFormatter.formatDayMonth(plan.from)]),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
          if (envelopeId == Envelope.savingsId && state.left > 0) ...[
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _save(context, state.left),
              child: Text(
                controller.savingsGoals.any((g) => !g.isCompleted)
                    ? tr('Отложить {0}', [CurrencyFormatter.shown(state.left)])
                    : tr('Завести копилку'),
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (state.expenses.isEmpty)
            Text(
              envelopeId == Envelope.savingsId
                  ? tr('В копилку ещё ничего не отложено.')
                  : tr('Из этого конверта ещё ничего не потрачено.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            )
          else
            TransactionGroup(controller: controller, transactions: state.expenses, showDate: true),
        ],
      );
    },
  );
}
