import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';
import 'transaction_group.dart';
import '../l10n/tr.dart';

/// A month of spending: the more was spent on a day, the denser its square.
class SpendingCalendar extends StatefulWidget {
  final FinanceController controller;

  const SpendingCalendar({super.key, required this.controller});

  @override
  State<SpendingCalendar> createState() => _SpendingCalendarState();
}

class _SpendingCalendarState extends State<SpendingCalendar> {
  static const _weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
  static const double _gap = 5;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _move(int months) {
    HapticFeedback.selectionClick();
    setState(() => _month = DateTime(_month.year, _month.month + months));
  }

  List<Transaction> _of(int day) {
    final account = widget.controller.selectedAccountId;
    return [
      for (final t in widget.controller.transactions)
        if (DateUtils.isSameDay(t.date, DateTime(_month.year, _month.month, day)) &&
            (account == null || t.accountId == account))
          t,
    ];
  }

  void _open(int day) {
    HapticFeedback.selectionClick();
    final date = DateTime(_month.year, _month.month, day);
    SheetFrame.show<void>(
      context,
      title: AppDateFormatter.formatFullDate(date),
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final transactions = _of(day);
          return transactions.isEmpty
              ? Text(
                  tr('В этот день ничего не записано.'),
                  style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
                )
              : TransactionGroup(controller: widget.controller, transactions: transactions);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = DateUtils.getDaysInMonth(_month.year, _month.month);
    final account = widget.controller.selectedAccountId;
    final spent = {for (var day = 1; day <= days; day++) day: 0.0};
    for (final t in widget.controller.transactions) {
      if (t.type == TransactionType.expense &&
          t.date.year == _month.year &&
          t.date.month == _month.month &&
          (account == null || t.accountId == account)) {
        spent[t.date.day] = spent[t.date.day]! + t.amount;
      }
    }
    // Ranked, so that one rent payment does not make all other days pale.
    final ranked = spent.values.where((v) => v > 0).toSet().toList()..sort();
    final isThisMonth = _month.year == now.year && _month.month == now.month;
    final title = AppDateFormatter.formatMonthYear(_month);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title[0].toUpperCase() + title.substring(1),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            IconButton(
              tooltip: tr('Предыдущий месяц'),
              onPressed: () => _move(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: tr('Следующий месяц'),
              onPressed: isThisMonth ? null : () => _move(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Row(
          children: [
            for (final name in _weekdays)
              Expanded(
                child: Text(
                  tr(name),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 7,
          mainAxisSpacing: _gap,
          crossAxisSpacing: _gap,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 1; i < _month.weekday; i++) const SizedBox.shrink(),
            for (var day = 1; day <= days; day++)
              _buildDay(
                day,
                spent[day]!,
                ranked,
                isToday: isThisMonth && day == now.day,
                isFuture: isThisMonth && day > now.day,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildDay(
    int day,
    double amount,
    List<double> ranked, {
    required bool isToday,
    required bool isFuture,
  }) {
    final share = amount <= 0 ? 0.0 : 0.25 + 0.75 * (ranked.indexOf(amount) + 1) / ranked.length;
    return Semantics(
      button: !isFuture,
      label: tr('{0}, потрачено {1}', [day, CurrencyFormatter.shown(amount)]),
      excludeSemantics: true,
      child: Material(
        color: isFuture
            ? Colors.transparent
            : Color.lerp(AppColors.surface, AppColors.primary, share),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: isToday ? BorderSide(color: AppColors.textPrimary, width: 2) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isFuture ? null : () => _open(day),
          child: Center(
            child: Text(
              '$day',
              style: TextStyle(
                fontSize: 14,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isFuture
                    ? AppColors.textMuted
                    : share > 0.45
                    ? AppColors.onHoney
                    : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
