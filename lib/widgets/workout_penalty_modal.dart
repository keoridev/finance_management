import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/workout_penalty.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'capybara.dart';
import 'surface_list.dart';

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
      title: 'Лимит превышен',
      child: WorkoutPenaltyModal(penalty: penalty, controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Only a real overspend earns a shield, not the social network pause
    final earnsShield = controller.activeWorkoutPenalty != null;
    final excess = penalty.excessAmount > 0
        ? ' Перерасход: ${CurrencyFormatter.format(penalty.excessAmount)}.'
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                '${penalty.reason}.$excess Чтобы сохранить серию, сделайте '
                '${penalty.reps} ${penalty.exercise} или вдвое больше '
                'отжиманий.'
                '${earnsShield ? ' За это добавится один щит.' : ''}',
                style: const TextStyle(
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
                  earnsShield ? 'Серия сохранена, щит добавлен' : 'Отлично',
                ),
              ),
            );
          },
          child: Text('Сделано: ${penalty.reps} ${penalty.exercise}'),
        ),
        TextButton(
          onPressed: () {
            controller.dismissWorkoutPenalty();
            Navigator.of(context).pop();
          },
          child: const Text('Пропустить'),
        ),
      ],
    );
  }
}
