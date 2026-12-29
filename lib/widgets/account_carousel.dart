import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import 'account_card.dart';
import 'add_bank_account_modal.dart';
import 'edit_account_modal.dart';
import '../l10n/tr.dart';

/// The bank cards side by side, with a place for a new one at the end.
class AccountCarousel extends StatefulWidget {
  final FinanceController controller;

  const AccountCarousel({super.key, required this.controller});

  @override
  State<AccountCarousel> createState() => _AccountCarouselState();
}

class _AccountCarouselState extends State<AccountCarousel> {
  /// Two cards and the edge of the third.
  static const double _share = 0.47;
  static const double _gap = 10;
  final _pages = PageController(viewportFraction: _share);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _select(int index, Account account) {
    HapticFeedback.selectionClick();
    final isSelected = widget.controller.selectedAccountId == account.id;
    widget.controller.setSelectedAccount(isSelected ? null : account.id);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
    } else {
      _pages.animateToPage(
        index,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.controller.accounts;
    final selected = widget.controller.selectedAccountId;

    return LayoutBuilder(
      builder: (context, constraints) => TweenAnimationBuilder<double>(
        tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, shown, child) => Opacity(
          opacity: shown,
          child: Transform.translate(offset: Offset((1 - shown) * 90, 0), child: child),
        ),
        child: SizedBox(
        // Larger letters need a taller card.
        height:
            ((constraints.maxWidth * _share - _gap) / 1.55).clamp(112, 150) +
            (MediaQuery.textScalerOf(context).scale(20) - 20).clamp(0, 40) * 3,
        child: PageView(
          controller: _pages,
          padEnds: false,
          clipBehavior: Clip.none,
          children: [
            for (final (i, account) in accounts.indexed)
              Padding(
                key: ValueKey(account.id),
                padding: const EdgeInsets.only(right: _gap),
                child: AccountCard(
                  account: account,
                  isSmall: true,
                  isUnsure: widget.controller.isBalanceUnsure(account.id),
                  isSelected: selected == account.id,
                  isDimmed: selected != null && selected != account.id,
                  onTap: () => _select(i, account),
                  onEdit: () => EditAccountForm.show(context, widget.controller, account),
                ),
              ),
            Padding(
              key: const ValueKey('add'),
              padding: const EdgeInsets.only(right: _gap),
              child: Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => AddBankAccountModal.show(context, widget.controller),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 10, 11),
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.add_card_rounded, size: 24, color: AppColors.secondaryText),
                      const Spacer(),
                      Text(
                        tr('Добавить счёт'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
