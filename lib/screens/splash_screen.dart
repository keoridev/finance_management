import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/widget_launch_service.dart';
import '../models/holiday.dart';
import '../state/app_lock.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/clock.dart';
import '../widgets/capybara.dart';
import '../widgets/felt_ornament.dart';
import '../widgets/holiday_garland.dart';
import 'main_navigation_screen.dart';

/// Picks up where the Android launch screen ends, with the capybara in the
/// middle: a mandarin drops on its head, and from the landing the name and the
/// felt ornament unfold. A tap skips it.
class SplashScreen extends StatefulWidget {
  final FinanceController controller;

  const SplashScreen({super.key, required this.controller});

  /// Matches the capybara in res/drawable/splash_capybara.xml.
  static const double capybaraSize = 150;

  static const Duration duration = Duration(milliseconds: 1900);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timeline = AnimationController(
    vsync: this,
    duration: SplashScreen.duration,
  );
  bool _hasNavigated = false;
  bool _hasStarted = false;

  /// The moment the mandarin touches the head.
  static const double _landing = 0.30;

  double _phase(double begin, double end, [Curve curve = Curves.linear]) =>
      Interval(begin, end, curve: curve).transform(_timeline.value);

  @override
  void initState() {
    super.initState();
    _timeline.addStatusListener((status) {
      if (status == AnimationStatus.completed) _navigateToMain();
    });

    // Opened from a home screen widget: go straight to what was asked for
    WidgetLaunchService.hasPendingWidgetAction().then((hasAction) {
      if (hasAction) _navigateToMain();
    });
    WidgetLaunchService.hasShared().then((hasShared) {
      if (hasShared) _navigateToMain();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    if (AppLock.instance.isLocked) {
      // Nobody sees it under the lock, and after the code it would only delay.
      WidgetsBinding.instance.addPostFrameCallback((_) => _navigateToMain());
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      // Show the finished picture for a moment instead of the motion
      _timeline.value = 0.75;
    }
    _timeline.forward();
  }

  void _navigateToMain() {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 320),
        pageBuilder: (_, _, _) =>
            MainNavigationScreen(controller: widget.controller),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _navigateToMain,
        child: AnimatedBuilder(
          animation: _timeline,
          builder: (context, _) => LayoutBuilder(
            builder: (context, constraints) {
              final center = constraints.maxHeight / 2;
              const size = SplashScreen.capybaraSize;
              final holiday = AppearanceSettings.instance.holiday;
              return Stack(
                children: [
                  if (holiday != null)
                    Positioned(
                      top: holiday == Holiday.newYear ? MediaQuery.paddingOf(context).top : null,
                      bottom: holiday == Holiday.nooruz ? 0 : null,
                      left: 0,
                      right: 0,
                      child: HolidayGarland(holiday: holiday, height: 64),
                    ),
                  Positioned(
                    top: center - size / 2,
                    left: 0,
                    right: 0,
                    child: Center(child: _buildCapybara()),
                  ),
                  Positioned(
                    // The feet stand on the ornament
                    top: center + size * (104 / 120 - 0.5) + 2,
                    left: 0,
                    right: 0,
                    child: RotatedBox(
                      quarterTurns: 2,
                      child: FeltOrnament(
                        color: AppColors.primaryShade,
                        height: 34,
                        progress: _phase(_landing, 0.72, Curves.easeOutCubic),
                      ),
                    ),
                  ),
                  Positioned(
                    top: center + size * (104 / 120 - 0.5) + 68,
                    left: 24,
                    right: 24,
                    child: _buildName(),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCapybara() {
    // Falls from above the screen, then rests
    final fall = _phase(0.04, _landing, Curves.easeInQuad);
    final bounce = _phase(_landing, 0.46);
    final height = fall < 1
        ? (1 - fall) * 330
        : math.sin(bounce * math.pi) * 9 * (1 - bounce);
    // The landing presses the capybara down; it springs back
    final settle = _phase(_landing, 0.52);
    final squash = fall < 1
        ? 0.0
        : math.sin(settle * math.pi * 2.5) * 0.075 * (1 - settle);

    return Capybara(
      size: SplashScreen.capybaraSize,
      face: _timeline.value > 0.50
          ? CapybaraFace.happy
          // At night the mandarin wakes it up
          : Clock.isBedtime && fall < 1
          ? CapybaraFace.asleep
          : CapybaraFace.calm,
      blink: _timeline.value > _landing && _timeline.value < 0.38 ? 1 : 0,
      squash: squash,
      mandarinHeight: height,
    );
  }

  Widget _buildName() {
    final shown = _phase(0.40, 0.66, Curves.easeOutCubic);
    return Opacity(
      opacity: shown,
      child: Transform.translate(
        offset: Offset(0, 14 * (1 - shown)),
        child: Text(
          'ARC Finance',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTheme.displayFont,
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: -1,
            color: AppColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
