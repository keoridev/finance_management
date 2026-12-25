import 'package:flutter/material.dart';
import '../models/account.dart';
import '../theme/app_colors.dart';
import 'animated_currency_text.dart';
import 'felt_ornament.dart';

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
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: FeltOrnament(color: ornament, height: 34),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 8, 46),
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
                              tooltip: 'Изменить счёт ${account.name}',
                              icon: Icon(Icons.edit_outlined, size: 20, color: ink),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          [if (hasOwnName) account.name, ?digits].join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: ink),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AnimatedCurrencyText(
                              amount: account.balance,
                              currency: account.currency,
                              style: TextStyle(
                                fontSize: 27,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                color: ink,
                              ),
                            ),
                          ),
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
