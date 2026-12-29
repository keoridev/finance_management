import 'dart:math' as math;
import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'capybara.dart';
import 'felt_ornament.dart';

/// The top of a phone: the island grows out of the camera and opens into a card.
/// Plays once, a tap plays it again.
class IslandPreview extends StatefulWidget {
  /// Without the island the camera stays alone.
  final bool isOn;

  const IslandPreview({super.key, required this.isOn});

  @override
  State<IslandPreview> createState() => _IslandPreviewState();
}

class _IslandPreviewState extends State<IslandPreview> with SingleTickerProviderStateMixin {
  late final AnimationController _time;

  static const double _small = 30;
  static const double _wide = 140;
  static const double _tall = 122;

  bool _isStarted = false;

  @override
  void initState() {
    super.initState();
    _time = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) return;
    _isStarted = true;
    _play();
  }

  @override
  void didUpdateWidget(IslandPreview old) {
    super.didUpdateWidget(old);
    if (old.isOn != widget.isOn) _play();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  void _play() {
    if (!widget.isOn) {
      _time.value = 0;
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 1;
    } else {
      _time.forward(from: 0);
    }
  }

  static double _part(double t, double from, double to) =>
      Curves.easeOutCubic.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  /// The spring of the real island, see IslandMotion.kt.
  static double _spring(double t, double from, double to) {
    final x = ((t - from) / (to - from)).clamp(0.0, 1.0);
    return x == 1 ? 1 : 1 - math.exp(-10 * x) * (math.cos(8 * x) + 1.25 * math.sin(8 * x));
  }

  @override
  Widget build(BuildContext context) {
    final sum = '−${CurrencyFormatter.format(120)}';
    return Semantics(
      label: tr('Островок у камеры'),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _play,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            height: 176,
            color: AppColors.primary,
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: LayoutBuilder(
              builder: (context, box) => AnimatedBuilder(
                animation: _time,
                builder: (context, _) {
                  final t = _time.value;
                  final open = _part(t, 0.62, 0.92);
                  final pull = _spring(t, 0.62, 0.92);
                  final strip = _part(t, 0.12, 0.32);
                  final width = lerpDouble(lerpDouble(_small, _wide, strip), box.maxWidth, open)!;
                  final height = lerpDouble(_small, _tall, pull)!;
                  return Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Positioned(
                        left: 14,
                        top: 6,
                        child: Text(
                          '14:20',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.onHoney),
                        ),
                      ),
                      const Positioned(
                        right: 12,
                        top: 5,
                        child: Icon(Icons.battery_5_bar_rounded, size: 20, color: AppColors.onHoney),
                      ),
                      Container(
                        width: width,
                        height: height,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(lerpDouble(_small / 2, 26, open)!),
                        ),
                        child: Stack(
                          alignment: Alignment.topCenter,
                          children: [
                            Opacity(
                              opacity: ((open - 0.5) * 2).clamp(0.0, 1.0),
                              child: OverflowBox(
                                alignment: Alignment.topCenter,
                                minWidth: box.maxWidth,
                                maxWidth: box.maxWidth,
                                minHeight: _tall,
                                maxHeight: _tall,
                                child: Transform.scale(
                                  scale: 0.88 + 0.12 * open,
                                  alignment: Alignment.topCenter,
                                  child: _card(sum, open),
                                ),
                              ),
                            ),
                            Opacity(
                              opacity: (strip * 2 - 1 - open * 3).clamp(0.0, 1.0),
                              child: OverflowBox(
                                alignment: Alignment.topCenter,
                                minWidth: _wide,
                                maxWidth: _wide,
                                minHeight: _small,
                                maxHeight: _small,
                                child: _strip(1 - strip),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // The camera
                      Positioned(
                        top: 9,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: const BoxDecoration(color: Color(0xFF2A3038), shape: BoxShape.circle),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Slides out from under the camera; [hidden] is how much is still there.
  Widget _strip(double hidden) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        Transform.translate(offset: Offset(hidden * 48, 0), child: const Capybara(size: 24)),
        const Spacer(),
        Transform.translate(
          offset: Offset(hidden * -48, 0),
          child: const Text(
            '−120',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ),
      ],
    ),
  );

  Widget _card(String sum, double open) => MediaQuery.withNoTextScaling(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 30, 14, 10),
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                const Capybara(size: 46, face: CapybaraFace.happy),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        sum,
                        maxLines: 1,
                        style: const TextStyle(fontSize: 19, height: 1.1, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr('Кофе'),
                        maxLines: 1,
                        style: const TextStyle(fontSize: 14, height: 1.2, color: Color(0xFFB4BBB8)),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    tr('Отменить'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onHoney),
                  ),
                ),
              ],
            ),
          ),
          FeltOrnament(color: AppColors.primary, height: 14, progress: open),
        ],
      ),
    ),
  );
}
