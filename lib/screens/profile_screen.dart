import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/capybara.dart';
import '../widgets/felt_ornament.dart';
import '../widgets/glass_container.dart';
import '../widgets/ios_home_widget_preview.dart';
import '../widgets/savings_goals_card.dart';
import '../widgets/surface_list.dart';
import '../widgets/winter_arc_habit_grid.dart';
import 'ai_roast_screen.dart';
import 'killer_features_screen.dart';
import 'recurring_payments_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatelessWidget {
  final FinanceController controller;
  final NotificationController? notificationController;

  const ProfileScreen({
    super.key,
    required this.controller,
    this.notificationController,
  });

  static const double _quickDeposit = 100;

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => screen));

  void _depositToGoal(BuildContext context) {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    final accounts = controller.accounts;
    if (accounts.isEmpty || accounts.first.balance < _quickDeposit) {
      final account = accounts.isEmpty ? '' : ' на счёте ${accounts.first.name}';
      messenger.showSnackBar(
        SnackBar(content: Text('Не хватает денег$account')),
      );
      return;
    }
    controller.depositToDreamGoal(_quickDeposit);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${CurrencyFormatter.format(_quickDeposit)} отложено: '
          '${controller.savingsGoals.first.title}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) {
    final payments = controller.recurringPayments;
    return GlassBackgroundScaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Профиль'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 22),
            tooltip: 'Настройки',
            onPressed: () => _open(
              context,
              SettingsScreen(
                controller: controller,
                notificationController: notificationController,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
            children: [
              _MoodCard(
                controller: controller,
                onDeposit: () => _depositToGoal(context),
              ),
              const SizedBox(height: 14),
              WinterArcHabitGrid(controller: controller),
              const SizedBox(height: 24),
              SavingsGoalsCard(controller: controller),
              const SizedBox(height: 24),
              SurfaceList(
                children: [
                  SurfaceRow(
                    icon: Icons.widgets_outlined,
                    title: 'Виджеты',
                    subtitle: 'Баланс и быстрые траты на рабочем столе',
                    onTap: () => SheetFrame.show(
                      context,
                      title: 'Виджеты',
                      child: IosHomeWidgetPreview(controller: controller),
                    ),
                  ),
                  SurfaceRow(
                    icon: Icons.autorenew_rounded,
                    title: 'Подписки и платежи',
                    subtitle: payments.isEmpty
                        ? 'Пока ничего не добавлено'
                        : '${CurrencyFormatter.format(controller.totalMonthlyRecurring)} в месяц',
                    onTap: () => _open(
                      context,
                      RecurringPaymentsScreen(controller: controller),
                    ),
                  ),
                  SurfaceRow(
                    icon: Icons.tune_rounded,
                    title: 'Помощники',
                    subtitle: 'Пауза перед переводом, сканер чеков, соцсети',
                    onTap: () => _open(
                      context,
                      KillerFeaturesScreen(
                        controller: controller,
                        notificationController: notificationController,
                      ),
                    ),
                  ),
                  SurfaceRow(
                    icon: Icons.local_fire_department_outlined,
                    title: 'Прожарка трат',
                    subtitle: 'Едкий разбор расходов за неделю',
                    onTap: () =>
                        _open(context, AIRoastScreen(controller: controller)),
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

/// The capybara, which looks the way the finances do, standing on the felt
/// ornament.
class _MoodCard extends StatelessWidget {
  final FinanceController controller;
  final VoidCallback onDeposit;

  const _MoodCard({required this.controller, required this.onDeposit});

  @override
  Widget build(BuildContext context) {
    final health = controller.capybaraHealth;
    final face = switch (controller.capybaraMood) {
      CapybaraMoodState.zenHappy => CapybaraFace.happy,
      CapybaraMoodState.chillNormal => CapybaraFace.calm,
      CapybaraMoodState.shockedSpending => CapybaraFace.surprised,
      CapybaraMoodState.bankruptSad => CapybaraFace.sad,
    };

    return GlassContainer(
      borderRadius: BorderRadius.circular(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          Center(
            child: _BreathingCapybara(
              face: face,
              // The mandarin stays on only while things are calm
              hasMandarin:
                  face == CapybaraFace.happy || face == CapybaraFace.calm,
            ),
          ),
          const RotatedBox(
            quarterTurns: 2,
            child: FeltOrnament(color: AppColors.capybaraCopper, height: 22),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.capybaraMoodTitle,
                  style: const TextStyle(
                    fontFamily: AppTheme.displayFont,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.4,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  controller.capybaraMoodComment,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Финансовое здоровье',
                        style: TextStyle(fontSize: 13, color: Colors.white),
                      ),
                    ),
                    Text(
                      '$health из 100',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: health / 100,
                    minHeight: 8,
                    backgroundColor: AppColors.surfaceElevated,
                    valueColor: AlwaysStoppedAnimation(
                      health >= 50 ? AppColors.income : AppColors.expense,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: onDeposit,
                    child: const Text('Отложить 100 сом'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Breathes slowly and blinks now and then.
class _BreathingCapybara extends StatefulWidget {
  final CapybaraFace face;
  final bool hasMandarin;

  const _BreathingCapybara({required this.face, required this.hasMandarin});

  @override
  State<_BreathingCapybara> createState() => _BreathingCapybaraState();
}

class _BreathingCapybaraState extends State<_BreathingCapybara>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      // The drawing has an empty strip under the feet
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 104 / 120,
        child: AnimatedBuilder(
          animation: _breath,
          builder: (context, _) {
            final t = _breath.value;
            final wave = Curves.easeInOut.transform(t < 0.5 ? t * 2 : 2 - t * 2);
            return Capybara(
              size: 150,
              face: widget.face,
              blink: t > 0.93 && t < 0.965 ? 1 : 0,
              squash: wave * 0.018,
              mandarinHeight: widget.hasMandarin ? 0 : null,
            );
          },
        ),
      ),
    );
  }
}
