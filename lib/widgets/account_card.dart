import 'package:flutter/material.dart';
import '../models/account.dart';
import '../services/attachment_service.dart';
import 'animated_currency_text.dart';
import 'card_background_view.dart';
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

  /// Two of them stand side by side on the main screen.
  final bool isSmall;

  /// More was spent than the app knew of: the balance waits for the bank.
  final bool isUnsure;

  /// A photo that is picked but not saved yet.
  final String? photoPath;

  const AccountCard({
    super.key,
    required this.account,
    this.isSelected = false,
    this.isDimmed = false,
    this.onTap,
    this.onEdit,
    this.isSmall = false,
    this.isUnsure = false,
    this.photoPath,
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
    final photo = photoPath ?? AttachmentService.pathOf(account.photoId);
    final ink = CardBackgroundView.inkOn(color, account.background, photo);
    final digits = account.lastDigits?.isEmpty ?? true ? null : account.lastDigits;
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
                  CardBackgroundView(background: account.background, color: color, photoPath: photo),
                  Padding(
                    padding: isSmall
                        ? const EdgeInsets.fromLTRB(14, 0, 2, 11)
                        : const EdgeInsets.fromLTRB(20, 8, 8, 14),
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
                                  fontSize: isSmall ? 15 : 18,
                                  fontWeight: FontWeight.w700,
                                  color: ink,
                                ),
                              ),
                            ),
                            if (onEdit != null)
                              IconButton(
                                onPressed: onEdit,
                                tooltip: tr('Изменить счёт {0}', [account.name]),
                                icon: Icon(Icons.edit_outlined, size: isSmall ? 17 : 20, color: ink),
                              )
                            else
                              const SizedBox(height: 48),
                          ],
                        ),
                        const Spacer(),
                        if (account.type == AccountType.card && !isSmall) ...[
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
                                fontSize: isSmall ? 21 : 28,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                color: ink,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isUnsure ? tr('Баланс не уточнён') : [
                            if (hasOwnName) account.name,
                            if (digits != null) '**** $digits',
                            if (!hasOwnName && digits == null) _typeName(account.type),
                          ].join('  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: isSmall ? 12 : 14, letterSpacing: isSmall ? 0.2 : 0.6, color: ink),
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
