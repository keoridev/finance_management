import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/receipt.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'felt_ornament.dart';
import '../l10n/tr.dart';

/// A strip of paper torn off at both ends.
class ReceiptPaper extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;

  const ReceiptPaper({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 24, 20, 26)});

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: const _Torn(),
    child: ColoredBox(
      color: AppColors.surface,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class _Torn extends CustomClipper<Path> {
  const _Torn();
  static const double _depth = 6;

  @override
  Path getClip(Size size) {
    final count = math.max(4, (size.width / 13).round());
    final step = size.width / count;
    final path = Path()..moveTo(0, _depth);
    for (var i = 0; i < count; i++) {
      path
        ..lineTo((i + 0.5) * step, 0)
        ..lineTo((i + 1) * step, _depth);
    }
    path.lineTo(size.width, size.height - _depth);
    for (var i = count; i > 0; i--) {
      path
        ..lineTo((i - 0.5) * step, size.height)
        ..lineTo((i - 1) * step, size.height - _depth);
    }
    return path..close();
  }

  @override
  bool shouldReclip(_Torn oldClipper) => false;
}

/// Dots between the name and the sum, as printers put them.
class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, 2),
    painter: _DotsPainter(AppColors.textMuted.withValues(alpha: 0.55)),
  );
}

class _DotsPainter extends CustomPainter {
  final Color color;
  const _DotsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 1.0; x < size.width; x += 6) {
      canvas.drawCircle(Offset(x, size.height / 2), 0.9, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) => oldDelegate.color != color;
}

/// What was read, printed on the paper. The shop and the total can be tapped
/// and put right.
class ReceiptView extends StatelessWidget {
  final Receipt receipt;
  final bool isReading;
  final VoidCallback onShop;
  final VoidCallback onTotal;

  const ReceiptView({
    super.key,
    required this.receipt,
    required this.isReading,
    required this.onShop,
    required this.onTotal,
  });

  static const int _shown = 12;

  static String quantity(double value) =>
      value == value.roundToDouble() ? '${value.toInt()}' : '$value'.replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final date = receipt.date;
    final rest = receipt.lines.length - _shown;
    return ReceiptPaper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FeltOrnament(color: AppColors.primary, height: 22),
          const SizedBox(height: 16),
          _Editable(
            label: tr('Изменить название'),
            onTap: onShop,
            child: Text(
              receipt.shop.isEmpty ? tr('Покупка') : receipt.shop,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            ),
          ),
          if (date != null)
            Text(
              '${AppDateFormatter.formatDayMonth(date)}, ${AppDateFormatter.formatTime(date)}',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          const SizedBox(height: 14),
          for (final line in receipt.lines.take(_shown)) _line(line),
          if (rest > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                tr('и ещё {0}', [rest]),
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
            ),
          if (isReading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                tr('Читаю покупки…'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
            ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: _Dots()),
          _Editable(
            label: tr('Изменить сумму'),
            onTap: onTotal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  tr('Итого'),
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      CurrencyFormatter.format(receipt.total),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _line(ReceiptLine line) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: math.max(0, box.maxWidth - 28)),
                  child: Text(
                    line.quantity == 1 ? line.name : '${line.name}\u00A0×\u00A0${quantity(line.quantity)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, height: 1.25, color: AppColors.textPrimary),
                  ),
                ),
                const Expanded(
                  child: Padding(padding: EdgeInsets.fromLTRB(8, 0, 8, 5), child: _Dots()),
                ),
              ],
            ),
          ),
        ),
        Text(
          CurrencyFormatter.format(line.sum),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}

class _Editable extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Widget child;

  const _Editable({required this.label, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    hint: label,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), child: child),
      ),
    ),
  );
}
