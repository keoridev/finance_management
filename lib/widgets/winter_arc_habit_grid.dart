import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';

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
    final shields = controller.winterShields;

    return GlassContainer(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      borderRadius: BorderRadius.circular(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Winter Arc, ${controller.winterArcRankTitle.toLowerCase()}',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            streakLabel(streak),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Цель — $_days дней без импульсивных трат. '
            '${shields > 0 ? 'В запасе $shields ${plural(shields, 'щит', 'щита', 'щитов')}.' : ''}',
            style: const TextStyle(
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
            child: Text(isChecked ? 'День отмечен' : 'Отметить день'),
          ),
          TextButton(
            onPressed: streak == 0 ? null : () => _confirmReset(context),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text('Начать заново'),
          ),
        ],
      ),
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
        title: const Text('Начать серию заново?'),
        content: const Text('Счётчик дней вернётся к нулю. Щиты останутся.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              controller.resetWinterStreak();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: const Text('Начать заново'),
          ),
        ],
      ),
    );
  }
}
