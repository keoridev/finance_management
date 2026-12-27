import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'capybara.dart';
import 'felt_ornament.dart';

/// Shows once how it goes: the question, the answer and what comes of it.
class ShadePreview extends StatefulWidget {
  const ShadePreview({super.key});

  @override
  State<ShadePreview> createState() => _ShadePreviewState();
}

class _ShadePreviewState extends State<ShadePreview> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  bool _isStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) return;
    _isStarted = true;
    MediaQuery.disableAnimationsOf(context) ? _time.value = 1 : _time.forward();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  static double _part(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final said = tr('такси 200');
    final done = '${tr('Такси')}, ${CurrencyFormatter.format(200)}';
    return Semantics(
      label: '${tr('На что потратили?')} $said. ${tr('Записано')}: $done',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
        child: AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            final typed = (said.length * _part(_time.value, 0.12, 0.55)).round();
            final answer = Curves.easeOutCubic.transform(_part(_time.value, 0.68, 0.95));
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Capybara(size: 52, face: answer > 0.5 ? CapybaraFace.happy : CapybaraFace.calm),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr('На что потратили?'),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(16),
                        topRight: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                        bottomRight: Radius.circular(4),
                      ),
                    ),
                    child: Text(
                      said.substring(0, typed),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.onHoney),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FeltOrnament(color: AppColors.primary, height: 18, progress: answer),
                const SizedBox(height: 10),
                Opacity(
                  opacity: answer,
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, size: 20, color: AppColors.income),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr('Записано: {0}', [done]),
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
