import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/card_background.dart';
import '../models/scene_moment.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/clock.dart';
import 'balance_card.dart';
import 'capybara.dart';
import 'card_background_view.dart';
import 'felt_ornament.dart';
import 'profile_scene.dart';

extension CapybaraFaceNow on FinanceController {
  CapybaraFace get capybaraFace => Clock.isBedtime
      ? CapybaraFace.asleep
      : switch (capybaraMood) {
          CapybaraMoodState.zenHappy => CapybaraFace.happy,
          CapybaraMoodState.chillNormal => CapybaraFace.calm,
          CapybaraMoodState.shockedSpending => CapybaraFace.surprised,
          CapybaraMoodState.bankruptSad => CapybaraFace.sad,
        };
}

/// The top of the main screen with the balance, up to the edges of the screen:
/// a coloured felt, a rug or the land with the capybara. [HomeHeader.plain] is
/// the balance alone, without the title and the buttons.
class HomeHeaderView extends StatelessWidget {
  final HomeHeader style;
  final BalanceCard balance;

  /// The month and the buttons next to it. Without them it is an example.
  final String? title;
  final List<Widget> Function(Color ink)? actions;
  final CapybaraFace face;

  const HomeHeaderView({
    super.key,
    required this.style,
    required this.balance,
    this.title,
    this.actions,
    this.face = CapybaraFace.happy,
  });

  static const double _land = 34;
  static const double _capybara = 104;

  @override
  Widget build(BuildContext context) {
    if (style == HomeHeader.plain) return balance;
    final settings = AppearanceSettings.instance;
    final moment = settings.sceneMoment;
    final isScene = style == HomeHeader.scene;
    final isNight = isScene && settings.scene.lightAt(moment) == DayLight.night;
    final ink = isScene ? settings.scene.inkAt(moment) : AppColors.onHoney;
    final top = title == null ? 0.0 : MediaQuery.paddingOf(context).top;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: top + (title == null ? 16 : 4)),
        if (title case final title?)
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: ink),
                  ),
                ),
                ...?actions?.call(ink),
              ],
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, title == null ? 0 : 10, 16, 0),
          child: balance.on(
            ink,
            coin: isScene ? AppColors.accent : AppColors.second,
            hasFlows: !isScene && title != null,
          ),
        ),
        // Room for the capybara, or for the edge of the felt.
        SizedBox(
          height: switch (style) {
            HomeHeader.scene => title == null ? 84 : 126,
            HomeHeader.rug => 72,
            _ => 44,
          },
        ),
      ],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemBars.copyWith(
        statusBarIconBrightness: isNight ? Brightness.light : Brightness.dark,
        statusBarBrightness: isNight ? Brightness.dark : Brightness.light,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned.fill(
                child: isScene
                    ? LayoutBuilder(
                        builder: (context, box) => SceneryView(
                          scene: settings.scene,
                          horizon: 1 - _land / box.maxHeight,
                          holiday: settings.holiday,
                          moment: moment,
                          isMoving: settings.isSceneLive && title != null,
                        ),
                      )
                    : style == HomeHeader.rug
                    ? ColoredBox(color: AppColors.primary)
                    : CardBackgroundView(background: CardBackground.theme, color: AppColors.primary, depth: 0.07),
              ),
              if (isScene)
                Positioned(
                  right: 14,
                  // The drawing has an empty strip under the feet.
                  bottom: _land - 12 - _capybara * 16 / 120,
                  child: Capybara(
                    size: _capybara,
                    face: face,
                    clothes: settings.clothes,
                    mandarinHeight:
                        settings.clothes.contains(CapybaraItem.mandarin) &&
                            face != CapybaraFace.sad &&
                            face != CapybaraFace.surprised
                        ? 0
                        : null,
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: style == HomeHeader.rug ? const _RugEdge() : const _FeltEdge(),
              ),
              content,
            ],
          ),
          if (isScene && title != null)
            Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: balance.flows()),
        ],
      ),
    );
  }
}

/// The pattern cut out of the page and laid over the lower edge.
class _FeltEdge extends StatelessWidget {
  const _FeltEdge();

  @override
  Widget build(BuildContext context) => RotatedBox(
    quarterTurns: FeltPattern.current.isUpright ? 0 : 2,
    child: _drawn(context, (progress) => FeltOrnament(color: AppColors.background, height: 22, progress: progress)),
  );
}

/// Teeth and a wide band of the second colour, like the border of a shyrdak.
class _RugEdge extends StatelessWidget {
  const _RugEdge();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(height: 12, child: CustomPaint(painter: _TeethPainter(AppColors.onHoney))),
      ColoredBox(
        color: AppColors.onHoney,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: _drawn(context, (progress) => FeltOrnament(color: AppColors.secondary, height: 28, progress: progress)),
        ),
      ),
    ],
  );
}

Widget _drawn(BuildContext context, Widget Function(double progress) build) => TweenAnimationBuilder<double>(
  tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
  duration: const Duration(milliseconds: 1100),
  curve: Curves.easeOutCubic,
  builder: (context, progress, _) => build(progress),
);

class _TeethPainter extends CustomPainter {
  final Color color;

  const _TeethPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / 18).round();
    final step = size.width / count;
    final teeth = Path();
    for (var i = 0; i < count; i++) {
      teeth.addPolygon([
        Offset(i * step, size.height + 0.5),
        Offset((i + 0.5) * step, 0),
        Offset((i + 1) * step, size.height + 0.5),
      ], true);
    }
    canvas.drawPath(teeth, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TeethPainter old) => old.color != color;
}

/// A screen whose picture goes under the clock of the phone. Once the picture
/// is scrolled away, the clock gets a ground of its own.
class UnderStatusBar extends StatefulWidget {
  final Widget child;

  const UnderStatusBar({super.key, required this.child});

  @override
  State<UnderStatusBar> createState() => _UnderStatusBarState();
}

class _UnderStatusBarState extends State<UnderStatusBar> {
  static const double _picture = 190;
  final _isPast = ValueNotifier(false);

  @override
  void dispose() {
    _isPast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
    onNotification: (scroll) {
      if (scroll.depth == 0 && scroll.metrics.axis == Axis.vertical) _isPast.value = scroll.metrics.pixels > _picture;
      return false;
    },
    child: Stack(
      children: [
        widget.child,
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: MediaQuery.paddingOf(context).top,
          child: ValueListenableBuilder(
            valueListenable: _isPast,
            builder: (context, isPast, _) => isPast
                ? AnnotatedRegion<SystemUiOverlayStyle>(
                    value: AppTheme.systemBars,
                    child: ColoredBox(color: AppColors.background),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    ),
  );
}
