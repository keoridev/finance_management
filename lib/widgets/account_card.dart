import 'package:flutter/material.dart';
import '../models/account.dart';
import '../theme/app_colors.dart';
import 'animated_currency_text.dart';

/// An account in the list: tapping shows only its money, the pencil edits it.
class AccountCard extends StatelessWidget {
  final Account account;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;

  const AccountCard({
    super.key,
    required this.account,
    this.isSelected = false,
    this.onTap,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final digits = account.lastDigits;
    final details = [
      if (account.name != account.bankName) account.bankName,
      if (digits != null && !account.name.contains(digits)) digits,
    ].join(' ');

    return Material(
      color: isSelected ? AppColors.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Row(
          children: [
            const SizedBox(width: 2),
            Icon(account.type.icon, size: 24, color: AppColors.ink(account.color)),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            AnimatedCurrencyText(
              amount: account.balance,
              currency: account.currency,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            IconButton(
              onPressed: onEdit,
              visualDensity: VisualDensity.compact,
              tooltip: 'Изменить счёт ${account.name}',
              icon: Icon(Icons.edit_outlined, size: 19, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
