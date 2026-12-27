import 'package:flutter/material.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import 'goal_sheet.dart';
import '../l10n/tr.dart';
import '../models/help_topic.dart';
import 'help.dart';

/// What the person is saving for, each with its picture.
class SavingsGoalsCard extends StatelessWidget {
  final FinanceController controller;

  const SavingsGoalsCard({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final goals = controller.savingsGoals;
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
                      tr('Цели и копилка'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const HelpButton(HelpTopic.goals),
                ],
              ),
            ),
            TextButton(onPressed: () => EditGoalSheet.show(context, controller), child: Text(tr('Новая цель'))),
          ],
        ),
        if (goals.isEmpty)
          Text(
            tr('Велосипед, поездка, телефон. Картинка соберётся по кусочкам, пока вы откладываете.'),
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
          ),
        for (final goal in goals)
          GoalRow(key: ValueKey(goal.id), controller: controller, goal: goal, isLarge: goals.length == 1),
      ],
    );
  }
}
