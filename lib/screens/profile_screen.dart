import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/envelope.dart';
import '../models/scene_moment.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../state/notification_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/capybara.dart';
import '../widgets/dress_sheet.dart';
import '../widgets/envelopes_section.dart';
import '../widgets/export_sheet.dart';
import '../widgets/felt_ornament.dart';
import '../widgets/home_header.dart';
import '../widgets/ios_home_widget_preview.dart';
import '../widgets/profile_scene.dart';
import '../widgets/savings_goals_card.dart';
import '../widgets/split_salary_sheet.dart';
import '../widgets/surface_list.dart';
import '../widgets/winter_arc_habit_grid.dart';
import 'ai_roast_screen.dart';
import 'appearance_screen.dart';
import 'debts_screen.dart';
import 'help_screen.dart';
import 'killer_features_screen.dart';
import 'recurring_payments_screen.dart';
import 'settings_screen.dart';
import '../l10n/tr.dart';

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
      final account = accounts.isEmpty ? '' : tr(' на счёте {0}', [accounts.first.name]);
      messenger.showSnackBar(
        SnackBar(content: Text(tr('Не хватает денег{0}', [account]))),
      );
      return;
    }
    controller.depositToDreamGoal(_quickDeposit);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr('{0} отложено: '
          '{1}', [CurrencyFormatter.shown(_quickDeposit), controller.savingsGoals.first.title]),
        ),
      ),
    );
  }

  String _debtsLine() {
    final theirs = controller.debts.total(isMine: false);
    final mine = controller.debts.total(isMine: true);
    if (theirs == 0 && mine == 0) return tr('Кто должен вам и кому должны вы');
    return [
      if (theirs > 0) tr('Вам {0}', [CurrencyFormatter.shown(theirs)]),
      if (mine > 0) tr('вы {0}', [CurrencyFormatter.shown(mine)]),
    ].join(', ').replaceFirst('вы', theirs > 0 ? tr('вы') : tr('Вы'));
  }

  @override
  Widget build(BuildContext context) {
    final payments = controller.recurringPayments;
    final side = math.max(16.0, (MediaQuery.sizeOf(context).width - 580) / 2);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: UnderStatusBar(child: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: [
          _Hero(
            controller: controller,
            onSettings: () => _open(
              context,
              SettingsScreen(controller: controller, notificationController: notificationController),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(side, 18, side, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  controller.capybaraMoodTitle,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  controller.capybaraMoodComment,
                  style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => _depositToGoal(context),
                  child: Text(tr('Отложить 100 сом')),
                ),
                if (controller.transactions.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _Figures(controller: controller),
                ],
                const SizedBox(height: 30),
                SavingsGoalsCard(controller: controller),
                const SizedBox(height: 30),
                WinterArcHabitGrid(controller: controller),
                const SizedBox(height: 26),
                _header(tr('Деньги')),
                SurfaceList(
                  children: [
                    SurfaceRow(
                      icon: Icons.autorenew_rounded,
                      title: tr('Подписки и платежи'),
                      subtitle: controller.foundSubscriptions.isNotEmpty
                          ? tr('Похоже на подписку: {0}', [
                              controller.foundSubscriptions.map((f) => f.title).join(', '),
                            ])
                          : payments.isEmpty
                          ? tr('Пока ничего не добавлено')
                          : tr('{0} в месяц', [CurrencyFormatter.shown(controller.totalMonthlyRecurring)]),
                      onTap: () => _open(context, RecurringPaymentsScreen(controller: controller)),
                    ),
                    SurfaceRow(
                      icon: Icons.mail_outline_rounded,
                      title: tr('Конверты'),
                      subtitle: controller.envelopes.plan == null
                          ? tr('Разложить зарплату: аренда, еда, копилка, остальное')
                          : controller.envelopeStates
                                .where((e) => e.left > 0)
                                .take(3)
                                .map(
                                  (e) =>
                                      '${Envelope.titleOf(e.id, controller.getCategoryById(e.id))} ${CurrencyFormatter.shown(e.left)}',
                                )
                                .join(', '),
                      onTap: () => controller.envelopes.plan == null
                          ? SplitSalarySheet.show(context, controller, salary: controller.newSalary)
                          : SheetFrame.show<void>(
                              context,
                              title: tr('Что осталось'),
                              child: ListenableBuilder(
                                listenable: controller,
                                builder: (_, _) => controller.envelopes.plan == null
                                    ? Text(
                                        tr('Конвертов сейчас нет.'),
                                        style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
                                      )
                                    : EnvelopesSection(controller: controller),
                              ),
                            ),
                    ),
                    SurfaceRow(
                      icon: Icons.handshake_outlined,
                      title: tr('Долги'),
                      subtitle: _debtsLine(),
                      onTap: () => DebtsScreen.open(context, controller),
                    ),
                    SurfaceRow(
                      icon: Icons.table_chart_outlined,
                      title: tr('Выгрузить в Excel'),
                      subtitle: tr('Операции, месяцы и категории одной таблицей'),
                      onTap: () => ExportSheet.show(context, controller),
                    ),
                    SurfaceRow(
                      icon: Icons.local_fire_department_outlined,
                      title: tr('Прожарка трат'),
                      subtitle: tr('Едкий разбор расходов за неделю'),
                      onTap: () => _open(context, AIRoastScreen(controller: controller)),
                    ),
                  ],
                ),
                const SizedBox(height: 26),
                _header(tr('Приложение')),
                SurfaceList(
                  children: [
                    SurfaceRow(
                      icon: Icons.help_outline_rounded,
                      title: tr('Как всё работает'),
                      subtitle: tr('Коротко и простыми словами: остаток, конверты, копилка'),
                      onTap: () => HelpScreen.open(context, controller),
                    ),
                    SurfaceRow(
                      icon: Icons.palette_outlined,
                      title: tr('Оформление'),
                      subtitle: tr('Фон, цвета и порядок на главном экране'),
                      onTap: () => _open(context, const AppearanceScreen()),
                    ),
                    SurfaceRow(
                      icon: Icons.widgets_outlined,
                      title: tr('Виджеты'),
                      subtitle: tr('Баланс и быстрые траты на рабочем столе'),
                      onTap: () => SheetFrame.show<void>(
                        context,
                        title: tr('Виджеты'),
                        child: IosHomeWidgetPreview(controller: controller),
                      ),
                    ),
                    SurfaceRow(
                      icon: Icons.tune_rounded,
                      title: tr('Помощники'),
                      subtitle: tr('Пауза перед переводом и в соцсетях, сканер чеков'),
                      onTap: () => _open(
                        context,
                        KillerFeaturesScreen(
                          controller: controller,
                          notificationController: notificationController,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      )),
    );
  }

  Widget _header(String text) => Text(
    text,
    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
  );
}

/// The land with the capybara on it, up to the edges of the screen. A tap opens
/// the choice of the land and the clothes.
class _Hero extends StatefulWidget {
  final FinanceController controller;
  final VoidCallback onSettings;

  const _Hero({required this.controller, required this.onSettings});

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  static const double _land = 40;

  /// The sun moves, and at some minute it is evening.
  late final Timer _minute = Timer.periodic(const Duration(minutes: 1), (_) {
    if (TickerMode.valuesOf(context).enabled) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _minute;
  }

  @override
  void dispose() {
    _minute.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppearanceSettings.instance,
    builder: (context, _) {
      final settings = AppearanceSettings.instance;
      final scene = settings.scene;
      final moment = settings.sceneMoment;
      final isDark = scene.lightAt(moment) == DayLight.night;
      final ink = scene.inkAt(moment);
      final top = MediaQuery.paddingOf(context).top;
      final height = 286.0 + top;
      final face = widget.controller.capybaraFace;
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemBars.copyWith(
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        ),
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: SceneryView(
                  scene: scene,
                  horizon: 1 - _land / height,
                  holiday: settings.holiday,
                  moment: moment,
                  isMoving: settings.isSceneLive,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: RotatedBox(
                  quarterTurns: settings.pattern.isUpright ? 0 : 2,
                  child: FeltOrnament(color: AppColors.background, height: 20),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: _land - 12,
                child: Center(
                  child: _BreathingCapybara(
                    face: face,
                    clothes: settings.clothes,
                    // The mandarin stays on only while things are calm
                    hasMandarin:
                        settings.clothes.contains(CapybaraItem.mandarin) &&
                        face != CapybaraFace.surprised &&
                        face != CapybaraFace.sad,
                  ),
                ),
              ),
              Positioned.fill(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => DressSheet.show(context),
                    child: Semantics(button: true, label: tr('Нарядить капибару')),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 6,
                top: top + 6,
                child: Row(
                  children: [
                    Expanded(
                      child: IgnorePointer(
                        child: Text(
                          settings.name.isEmpty ? tr('Профиль') : settings.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            color: ink,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.checkroom_rounded, size: 23, color: ink),
                      tooltip: tr('Нарядить капибару'),
                      onPressed: () => DressSheet.show(context),
                    ),
                    IconButton(
                      icon: Icon(Icons.settings_outlined, size: 23, color: ink),
                      tooltip: tr('Настройки'),
                      onPressed: widget.onSettings,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// How long and how much is written down.
class _Figures extends StatelessWidget {
  final FinanceController controller;

  const _Figures({required this.controller});

  @override
  Widget build(BuildContext context) {
    final list = controller.transactions;
    final streak = controller.noSpendStreak;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (value, label) in [
          ('${list.length}', plural(list.length, tr('операция'), tr('операции'), tr('операций'))),
          ('$streak', tr('{0} без лишних трат', [plural(streak, tr('день'), tr('дня'), tr('дней'))])),
          (AppDateFormatter.formatDay(list.last.date), tr('первая запись')),
        ])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(label, style: TextStyle(fontSize: 13, height: 1.3, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Breathes slowly and blinks now and then.
class _BreathingCapybara extends StatefulWidget {
  final CapybaraFace face;
  final bool hasMandarin;
  final Set<CapybaraItem> clothes;

  const _BreathingCapybara({required this.face, required this.hasMandarin, required this.clothes});

  @override
  State<_BreathingCapybara> createState() => _BreathingCapybaraState();
}

class _BreathingCapybaraState extends State<_BreathingCapybara>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );

  bool get _isAsleep => widget.face == CapybaraFace.asleep;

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
    return RepaintBoundary(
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
              size: 176,
              clothes: widget.clothes,
              face: widget.face,
              blink: !_isAsleep && t > 0.93 && t < 0.965 ? 1 : 0,
              // A sleeping one lies lower and breathes deeper
              squash: _isAsleep ? 0.07 + wave * 0.035 : wave * 0.018,
              bubble: _isAsleep ? 1 - wave : 0,
              mandarinHeight: widget.hasMandarin ? 0 : null,
            );
          },
        ),
      ),
    );
  }
}
