import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/transaction_category.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'felt_ornament.dart';
import 'som_coin.dart';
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
    TransactionCategory? category,
    VoidCallback? onUndo,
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
        // The coin of an expense goes to its category.
        category: isIncome || isTransfer ? null : category,
        onUndo: onUndo,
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
  final TransactionCategory? category;
  final VoidCallback? onUndo;
  final VoidCallback onDismiss;

  const _CelebrationBanner({
    required this.title,
    required this.amount,
    this.bankName,
    required this.isIncome,
    required this.isTransfer,
    required this.category,
    required this.onUndo,
    required this.onDismiss,
  });

  @override
  State<_CelebrationBanner> createState() => _CelebrationBannerState();
}

class _CelebrationBannerState extends State<_CelebrationBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _hasCoin ? 1300 : 1100),
    reverseDuration: const Duration(milliseconds: 260),
  );

  bool get _hasCoin => widget.category != null;
  final _mark = GlobalKey();

  /// When the coin is thrown and when the category takes it.
  static const double _thrown = 0.10, _taken = 0.58;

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
  bool _hasStarted = false;
  bool _isUndone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void initState() {
    super.initState();
    // Time to notice a mistake.
    _timer = Timer(Duration(milliseconds: widget.onUndo == null ? 2600 : 4000), _leave);
  }

  Future<void> _leave() async {
    await _controller.reverse();
    if (mounted) widget.onDismiss();
  }

  void _undo() {
    if (_isUndone) return;
    _isUndone = true;
    HapticFeedback.lightImpact();
    _timer?.cancel();
    widget.onUndo!();
    _leave();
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

    final card = Positioned(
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
                        if (widget.category case final category?)
                          _buildCategory(category)
                        else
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
                                    CurrencyFormatter.shown(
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
                        if (widget.onUndo != null) TextButton(onPressed: _undo, child: Text(tr('Отменить'))),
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
    return Stack(
      children: [
        card,
        if (_hasCoin)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(animation: _controller, builder: (context, _) => _buildCoin(context)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCategory(TransactionCategory category) {
    // It swells a little when the coin falls in
    final gulp = ((_controller.value - _taken) / 0.16).clamp(0.0, 1.0);
    return Transform.scale(
      scale: 1 + math.sin(gulp * math.pi) * 0.24,
      child: Container(
        key: _mark,
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: category.color, shape: BoxShape.circle),
        child: Icon(
          category.icon,
          size: 22,
          color: category.color.computeLuminance() > 0.22 ? AppColors.onHoney : Colors.white,
        ),
      ),
    );
  }

  /// From the button at the bottom up to the category, in an arc.
  Widget _buildCoin(BuildContext context) {
    final time = (_controller.value - _thrown) / (_taken - _thrown);
    final mark = _mark.currentContext?.findRenderObject() as RenderBox?;
    if (time <= 0 || time >= 1 || mark == null || _controller.status == AnimationStatus.reverse) {
      return const SizedBox.shrink();
    }
    final size = MediaQuery.sizeOf(context);
    final from = Offset(size.width / 2, size.height - MediaQuery.paddingOf(context).bottom - 34);
    final to = mark.localToGlobal(mark.size.center(Offset.zero));
    final bend = Offset(size.width * 0.92, size.height * 0.30);
    final t = Curves.easeInOutQuad.transform(time);
    final at = from * ((1 - t) * (1 - t)) + bend * (2 * t * (1 - t)) + to * (t * t);
    final side = 38 - 16 * t;
    return Stack(
      children: [
        Positioned(
          left: at.dx - side / 2,
          top: at.dy - side / 2,
          child: SomCoinFace(size: side, turn: t * 4 * math.pi),
        ),
      ],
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
