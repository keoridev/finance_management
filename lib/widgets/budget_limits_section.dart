import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'budget_progress_card.dart';
import '../l10n/tr.dart';

/// Monthly limits of the categories: what is spent and what is left.
class BudgetLimitsSection extends StatelessWidget {
  final FinanceController controller;

  const BudgetLimitsSection({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final limits = [
      for (final budget in controller.budgets)
        if (controller.getCategoryById(budget.categoryId) case final category?)
          (budget, category),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Лимиты на месяц'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 8)),
              onPressed: () => _LimitSheet.show(context, controller),
              child: Text(tr('Добавить')),
            ),
          ],
        ),
        if (limits.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              tr('Задайте, сколько можно тратить в категории за месяц. '
              'Если выйдете за лимит, капибара напомнит.'),
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        for (final (budget, category) in limits)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: BudgetProgressCard(
              budget: budget,
              category: category,
              spent: controller.getMonthSpending(category.id),
              onTap: () => _LimitSheet.show(context, controller, category),
            ),
          ),
      ],
    );
  }
}

class _LimitSheet extends StatefulWidget {
  final FinanceController controller;

  /// Null for a new limit: the category is chosen in the sheet.
  final TransactionCategory? category;

  const _LimitSheet({required this.controller, this.category});

  static Future<void> show(
    BuildContext context,
    FinanceController controller, [
    TransactionCategory? category,
  ]) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _LimitSheet(controller: controller, category: category),
  );

  @override
  State<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends State<_LimitSheet> {
  final _amount = TextEditingController();
  late TransactionCategory? _category = widget.category;
  String? _error;

  late final List<TransactionCategory> _available = [
    for (final c in widget.controller.categories)
      if (c.type == TransactionType.expense &&
          !widget.controller.budgets.any((b) => b.categoryId == c.id))
        c,
  ];

  @override
  void initState() {
    super.initState();
    for (final b in widget.controller.budgets) {
      if (b.categoryId == widget.category?.id) {
        _amount.text = b.monthlyLimit.toStringAsFixed(0);
      }
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final category = _category;
    final limit = double.tryParse(_amount.text);
    if (category == null || limit == null || limit <= 0) {
      setState(() {
        _error = category == null ? tr('Выберите категорию') : tr('Введите сумму больше нуля');
      });
      return;
    }
    HapticFeedback.mediumImpact();
    widget.controller.updateBudget(category.id, limit);
    Navigator.pop(context);
  }

  void _remove() {
    widget.controller.updateBudget(_category!.id, 0);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.category == null;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          22,
          22,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isNew ? tr('Новый лимит') : widget.category!.name,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            if (isNew) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _available)
                    ChoiceChip(
                      avatar: Icon(c.icon, size: 18, color: AppColors.ink(c.color)),
                      label: Text(c.name),
                      labelStyle: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                      selected: _category?.id == c.id,
                      showCheckmark: false,
                      selectedColor: c.color.withValues(alpha: 0.28),
                      backgroundColor: AppColors.surfaceElevated,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onSelected: (_) => setState(() {
                        _category = c;
                        _error = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _amount,
              autofocus: !isNew,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              onSubmitted: (_) => _save(),
              style: TextStyle(fontSize: 18, color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: tr('Лимит на месяц'),
                suffixText: CurrencyFormatter.defaultCurrency,
                errorText: _error,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: _save,
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              child: Text(tr('Сохранить лимит')),
            ),
            if (!isNew)
              TextButton(
                onPressed: _remove,
                child: Text(
                  tr('Убрать лимит'),
                  style: TextStyle(color: AppColors.expense),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
