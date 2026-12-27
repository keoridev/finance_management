import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../l10n/tr.dart';
import '../models/help_topic.dart';
import 'help.dart';

/// Ninety days without impulse purchases, one square a day.
class WinterArcHabitGrid extends StatelessWidget {
  final FinanceController controller;

  const WinterArcHabitGrid({super.key, required this.controller});

  static const int _days = 90;
  static const int _columns = 15;
  static const double _gap = 5;

  @override
  Widget build(BuildContext context) {
    final streak = controller.noSpendStreak;
    final isChecked = controller.isWinterCheckedToday;

    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  tr('Дни без лишних трат'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ),
              const HelpButton(HelpTopic.streak),
            ],
          ),
          Text(
            streakLabel(streak),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Сегодня обошлось без покупок, о которых вы не думали заранее? Отметьте день. Цель {0} дней.', [_days]),
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final side =
                  (constraints.maxWidth - _gap * (_columns - 1)) / _columns;
              return Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (var day = 1; day <= _days; day++)
                    _buildDay(
                      // Rounding must not push the last square to a new row
                      side: side - 0.01,
                      isDone: day <= streak,
                      isNext: day == streak + 1 && !isChecked,
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: isChecked
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    controller.checkInWinterDay();
                  },
            style: ElevatedButton.styleFrom(
              disabledBackgroundColor: AppColors.surfaceElevated,
              disabledForegroundColor: AppColors.textSecondary,
            ),
            child: Text(isChecked ? tr('День отмечен') : tr('Отметить день')),
          ),
          TextButton(
            onPressed: streak == 0 ? null : () => _confirmReset(context),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: Text(tr('Начать заново')),
          ),
        ],
    );
  }

  Widget _buildDay({
    required double side,
    required bool isDone,
    required bool isNext,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: side,
      height: side,
      decoration: BoxDecoration(
        color: isDone ? AppColors.income : AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(side * 0.28),
        border: isNext ? Border.all(color: AppColors.primary, width: 2) : null,
      ),
    );
  }

  void _confirmReset(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Начать серию заново?')),
        content: Text(tr('Счётчик дней вернётся к нулю.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Отмена')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              controller.resetWinterStreak();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: Text(tr('Начать заново')),
          ),
        ],
      ),
    );
  }
}
