import 'package:flutter/material.dart';
import '../models/account.dart';
import '../theme/app_colors.dart';
import 'animated_currency_text.dart';
import 'felt_ornament.dart';
import '../l10n/tr.dart';

/// A bank card in the colour of the account. Tapping it shows only its money;
/// the other cards step back.
class AccountCard extends StatelessWidget {
  final Account account;
  final bool isSelected;

  /// Another card is selected.
  final bool isDimmed;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;

  const AccountCard({
    super.key,
    required this.account,
    this.isSelected = false,
    this.isDimmed = false,
    this.onTap,
    this.onEdit,
  });

  static String _typeName(AccountType type) => switch (type) {
    AccountType.card => tr('Карта'),
    AccountType.cash => tr('Наличные'),
    AccountType.savings => tr('Накопления'),
    AccountType.investment => tr('Вложения'),
  };

  @override
  Widget build(BuildContext context) {
    final color = account.color;
    final ink = color.computeLuminance() > 0.22 ? AppColors.onHoney : Colors.white;
    final hsl = HSLColor.fromColor(color);
    final ornament = hsl.withLightness((hsl.lightness - 0.13).clamp(0.0, 1.0)).toColor();
    final digits = account.lastDigits;
    final hasOwnName = account.name != account.bankName &&
        account.name != '${account.bankName} ${digits ?? ''}'.trim();
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);

    return Semantics(
      button: true,
      selected: isSelected,
      child: AnimatedScale(
        scale: isDimmed ? 0.93 : 1,
        duration: duration,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: isDimmed ? 0.45 : 1,
          duration: duration,
          child: Material(
            color: color,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ExcludeSemantics(child: CustomPaint(painter: _ShyrdakPainter(ornament, ink))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 8, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (isSelected) ...[
                              Icon(Icons.check_circle_rounded, size: 20, color: ink),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                account.bankName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: onEdit,
                              tooltip: tr('Изменить счёт {0}', [account.name]),
                              icon: Icon(Icons.edit_outlined, size: 20, color: ink),
                            ),
                          ],
                        ),
                        const Spacer(),
                        if (account.type == AccountType.card) ...[
                          Row(
                            children: [
                              const ExcludeSemantics(child: CustomPaint(size: Size(34, 25), painter: _ChipPainter())),
                              const SizedBox(width: 8),
                              Icon(Icons.contactless_outlined, size: 22, color: ink),
                            ],
                          ),
                          const Spacer(),
                        ],
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AnimatedCurrencyText(
                              amount: account.balance,
                              currency: account.currency,
                              isDisplay: true,
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                color: ink,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (hasOwnName) account.name,
                            if (digits != null) '**** $digits',
                            if (!hasOwnName && digits == null) _typeName(account.type),
                          ].join('  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, letterSpacing: 0.6, color: ink),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ram's horns sewn on the card the way they are on a shyrdak rug: a shape in
/// a darker felt with a light stitch along it.
class _ShyrdakPainter extends CustomPainter {
  final Color felt;
  final Color stitch;

  const _ShyrdakPainter(this.felt, this.stitch);

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final base = Offset(size.width - h * 0.20, h * 1.04);
    final radius = h * 0.24;
    final center = Offset(h * 0.27, -h * 0.60);
    final horn = spiralPath(
      center: center,
      radius: radius,
      turns: 1.4,
      from: Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(0, -h * 0.42, center.dx - radius, center.dy),
    );
    final wide = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = felt
      ..strokeWidth = h * 0.085;
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = stitch.withValues(alpha: 0.28)
      ..strokeWidth = 1.2;
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(base.dx, base.dy);
      canvas.scale(side, 1);
      canvas.drawPath(horn, wide);
      canvas.drawPath(horn, thin);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ShyrdakPainter old) => old.felt != felt || old.stitch != stitch;
}

/// The contact chip of a bank card.
class _ChipPainter extends CustomPainter {
  const _ChipPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5));
    canvas.drawRRect(body, Paint()..color = const Color(0xFFE8C15A));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFF8A6B1F);
    final w = size.width, h = size.height;
    canvas.drawRRect(body, line);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.34, h * 0.22, w * 0.32, h * 0.56), const Radius.circular(3)),
      line,
    );
    for (final y in [h * 0.36, h * 0.64]) {
      canvas.drawLine(Offset(0, y), Offset(w * 0.34, y), line);
      canvas.drawLine(Offset(w * 0.66, y), Offset(w, y), line);
    }
  }

  @override
  bool shouldRepaint(_ChipPainter old) => false;
}
