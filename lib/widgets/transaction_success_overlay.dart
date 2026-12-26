import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'felt_ornament.dart';
import '../l10n/tr.dart';

class TransactionSuccessOverlay {
  TransactionSuccessOverlay._();

  static void show(
    BuildContext context, {
    required String title,
    required double amount,
    String? bankName,
    bool isIncome = false,
    bool isTransfer = false,
  }) {
    HapticFeedback.mediumImpact();

    final overlay = Overlay.of(context);
    late OverlayEntry entry;

    entry = OverlayEntry(
      builder: (context) => _CelebrationBanner(
        title: title,
        amount: amount,
        bankName: bankName,
        isIncome: isIncome,
        isTransfer: isTransfer,
        onDismiss: () => entry.remove(),
      ),
    );

    overlay.insert(entry);
  }
}

class _CelebrationBanner extends StatefulWidget {
  final String title;
  final double amount;
  final String? bankName;
  final bool isIncome;
  final bool isTransfer;
  final VoidCallback onDismiss;

  const _CelebrationBanner({
    required this.title,
    required this.amount,
    this.bankName,
    required this.isIncome,
    required this.isTransfer,
    required this.onDismiss,
  });

  @override
  State<_CelebrationBanner> createState() => _CelebrationBannerState();
}

class _CelebrationBannerState extends State<_CelebrationBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    reverseDuration: const Duration(milliseconds: 260),
  );

  /// The card drops in, then the check is drawn and the horns grow.
  late final _enter = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.35, curve: Curves.easeOutBack),
  );
  late final _check = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.2, 0.6, curve: Curves.easeOutCubic),
  );
  late final _horns = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.25, 1, curve: Curves.easeOutCubic),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(const Duration(milliseconds: 2600), () async {
      await _controller.reverse();
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isIncome ? AppColors.income : AppColors.primary;
    final where = [
      widget.isTransfer
          ? tr('Перевод записан')
          : widget.isIncome
          ? tr('Доход записан')
          : tr('Расход записан'),
      ?widget.bankName,
    ].join(', ');

    return Positioned(
      top: MediaQuery.paddingOf(context).top + 10,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Transform.translate(
            offset: Offset(0, (1 - _enter.value) * -90),
            child: Opacity(
              opacity: (_controller.value * 4).clamp(0.0, 1.0),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: AppColors.surfaceElevated,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        CustomPaint(
                          size: const Size(42, 42),
                          painter: _CheckPainter(color, _check.value),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (widget.amount != 0)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    CurrencyFormatter.format(
                                      widget.isIncome || widget.isTransfer
                                          ? widget.amount.abs()
                                          : -widget.amount.abs(),
                                      showSign: !widget.isTransfer,
                                    ),
                                    style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.6,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                where,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FeltOrnament(color: color, height: 22, progress: _horns.value),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A filled circle that grows, with the check drawn over it.
class _CheckPainter extends CustomPainter {
  final Color color;
  final double progress;

  const _CheckPainter(this.color, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, size.width / 2 * (0.6 + 0.4 * progress), Paint()..color = color);
    if (progress <= 0) return;
    final w = size.width;
    final check = Path()
      ..moveTo(w * 0.28, w * 0.52)
      ..lineTo(w * 0.44, w * 0.67)
      ..lineTo(w * 0.73, w * 0.36);
    final metric = check.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.09
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color.computeLuminance() > 0.3 ? AppColors.onHoney : Colors.white,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.color != color || old.progress != progress;
}
