import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/capybara_reaction.dart';
import '../state/appearance_settings.dart';
import 'capybara.dart';
import 'som_coin.dart';

/// Looks out from behind the lower edge, plays one [CapybaraReaction] and goes
/// back. Never in the way: touches pass through it.
class CapybaraReactionStage extends StatefulWidget {
  final CapybaraReaction reaction;
  final VoidCallback onDone;

  const CapybaraReactionStage({super.key, required this.reaction, required this.onDone});

  /// Over everything that is open. [bottom] is what the edge is raised by.
  static void show(BuildContext context, CapybaraReaction reaction, {double bottom = 0}) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => Positioned(
        left: 0,
        right: 0,
        bottom: bottom + MediaQuery.viewInsetsOf(context).bottom,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: Center(
              child: CapybaraReactionStage(reaction: reaction, onDone: () => entry.remove()),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
  }

  @override
  State<CapybaraReactionStage> createState() => _CapybaraReactionStageState();
}

class _CapybaraReactionStageState extends State<CapybaraReactionStage> with SingleTickerProviderStateMixin {
  late final AnimationController _act = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );

  @override
  void initState() {
    super.initState();
    _act.forward().then((_) {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _act.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: _act,
      builder: (context, _) => CapybaraAct(
        reaction: widget.reaction,
        time: _act.value,
        clothes: AppearanceSettings.instance.clothes,
      ),
    ),
  );
}

/// One moment of an act, [time] from 0 to 1.
class CapybaraAct extends StatelessWidget {
  final CapybaraReaction reaction;
  final double time;
  final Set<CapybaraItem> clothes;

  const CapybaraAct({super.key, required this.reaction, required this.time, this.clothes = const {}});

  static const Size size = Size(240, 220);
  static const double _body = 132;

  /// Pixels in one unit of the drawing.
  static const double _unit = _body / 120;

  /// Where the head and the mouth are, from the left top corner of the drawing.
  static const Offset _mouth = Offset(107, 47);

  double _phase(double from, double to, [Curve curve = Curves.linear]) =>
      curve.transform(((time - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    // Up from behind the edge, and back behind it
    final shown = _phase(0, 0.14, Curves.easeOutBack) - _phase(0.90, 1, Curves.easeInCubic);
    return ClipRect(
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: (size.width - _body) / 2,
              // The drawing has an empty strip under the feet
              bottom: -_body * 16 / 120 - (1 - shown) * _body,
              child: switch (reaction) {
                CapybaraReaction.salary => _catch(),
                CapybaraReaction.largeExpense => _drop(),
                CapybaraReaction.joy => _dance(),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _catch() {
    final jump = math.sin(_phase(0.36, 0.60) * math.pi);
    final crouch = math.sin(_phase(0.26, 0.37) * math.pi);
    final landed = _phase(0.60, 0.76);
    final fall = _phase(0.18, 0.48, Curves.easeInQuad);
    final isCaught = time >= 0.48;
    final at = isCaught ? _mouth : Offset(_mouth.dx + 10 * (1 - fall), _mouth.dy - 24 - 150 * (1 - fall));
    return Transform.translate(
      offset: Offset(0, -jump * 26 * _unit),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _capybara(
            face: isCaught
                ? CapybaraFace.happy
                : time > 0.20
                ? CapybaraFace.surprised
                : CapybaraFace.calm,
            squash: crouch * 0.13 - jump * 0.05 + math.sin(landed * math.pi * 2) * 0.08 * (1 - landed),
          ),
          if (time > 0.18)
            Positioned(
              left: at.dx * _unit - 14,
              // The coin does not jump with the capybara until it is caught
              top: at.dy * _unit - 14 + (isCaught ? 0 : jump * 26 * _unit),
              child: SomCoinFace(size: 28, turn: isCaught ? 0 : fall * 3 * math.pi),
            ),
        ],
      ),
    );
  }

  Widget _drop() {
    // A shiver, then the mandarin rolls over the nose down to the ground
    final fright = _phase(0.20, 0.32);
    final roll = _phase(0.30, 0.42, Curves.easeIn);
    final fall = _phase(0.42, 0.56, Curves.easeInQuad);
    final away = _phase(0.56, 0.84, Curves.easeOutQuad);
    final hop = math.sin(_phase(0.56, 0.68) * math.pi) * 9;
    return Transform.translate(
      offset: Offset(math.sin(fright * math.pi * 6) * 2.5 * (1 - fright), 0),
      child: _capybara(
        face: time < 0.20
            ? CapybaraFace.calm
            : time < 0.62
            ? CapybaraFace.surprised
            : CapybaraFace.sad,
        squash: math.sin(fright * math.pi) * -0.04 + _phase(0.62, 0.76, Curves.easeOut) * 0.03,
        mandarin: Offset(roll * 26 + fall * 9 + away * 52, roll * 6 + fall * 75 - hop),
        turn: (roll * 1.2 + fall * 1.4 + away * 5),
      ),
    );
  }

  Widget _dance() {
    const beats = 4;
    final way = _phase(0.16, 0.88);
    final beat = way * beats * math.pi;
    final sway = math.sin(beat);
    final hop = math.sin(beat).abs();
    return Transform.translate(
      offset: Offset(sway * 13, -hop * 15),
      child: Transform.rotate(
        angle: sway * 0.16,
        alignment: const Alignment(0, 104 / 60 - 1),
        child: _capybara(face: CapybaraFace.happy, squash: way > 0 && way < 1 ? (1 - hop) * 0.09 : 0),
      ),
    );
  }

  Widget _capybara({
    required CapybaraFace face,
    double squash = 0,
    Offset mandarin = Offset.zero,
    double turn = 0,
  }) {
    // There is always something to drop.
    final hasMandarin =
        reaction == CapybaraReaction.largeExpense || clothes.contains(CapybaraItem.mandarin);
    return Capybara(
      size: _body,
      face: face,
      squash: squash,
      clothes: reaction == CapybaraReaction.largeExpense ? {for (final c in clothes) if (!c.isOnHead) c} : clothes,
      mandarinHeight: hasMandarin ? 0 : null,
      mandarinShift: mandarin,
      mandarinTurn: turn,
    );
  }
}
