import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/workout_penalty.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'capybara.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

class WorkoutPenaltyModal extends StatelessWidget {
  final WorkoutPenalty penalty;
  final FinanceController controller;

  const WorkoutPenaltyModal({
    super.key,
    required this.penalty,
    required this.controller,
  });

  static Future<void> show(
    BuildContext context, {
    required WorkoutPenalty penalty,
    required FinanceController controller,
  }) {
    HapticFeedback.heavyImpact();
    return SheetFrame.show(
      context,
      title: tr('Лимит превышен'),
      child: WorkoutPenaltyModal(penalty: penalty, controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Not the pause in a social network
    final isOverspend = controller.activeWorkoutPenalty != null;
    final excess = penalty.excessAmount > 0
        ? tr(' Перерасход: {0}.', [CurrencyFormatter.shown(penalty.excessAmount)])
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                tr('{0}.{1} Чтобы сохранить серию, сделайте '
                '{2} {3} или вдвое больше '
                'отжиманий.', [tr(penalty.reason), excess, penalty.reps, tr(penalty.exercise)]),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: AppColors.textLight,
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Capybara(size: 84, face: CapybaraFace.surprised),
          ],
        ),
        const SizedBox(height: 22),
        ElevatedButton(
          onPressed: () {
            HapticFeedback.heavyImpact();
            final messenger = ScaffoldMessenger.of(context);
            controller.completeWorkoutPenalty();
            Navigator.of(context).pop();
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  isOverspend ? tr('Серия сохранена') : tr('Отлично'),
                ),
              ),
            );
          },
          child: Text(tr('Сделано: {0} {1}', [penalty.reps, tr(penalty.exercise)])),
        ),
        TextButton(
          onPressed: () {
            controller.dismissWorkoutPenalty();
            Navigator.of(context).pop();
          },
          child: Text(tr('Пропустить')),
        ),
      ],
    );
  }
}
