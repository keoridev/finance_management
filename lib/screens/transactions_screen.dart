import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../widgets/add_transaction_modal.dart';
import '../widgets/glass_container.dart';
import '../theme/app_colors.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/transaction_group.dart';
import 'archived_transactions_screen.dart';
import '../l10n/tr.dart';

class TransactionsScreen extends StatefulWidget {
  final FinanceController controller;

  const TransactionsScreen({super.key, required this.controller});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = widget.controller.searchQuery;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transactions = widget.controller.filteredTransactions;
    final days = TransactionDay.split(transactions);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(
          tr('История операций'),
        ),
        actions: [
          ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final count = widget.controller.archivedCount;
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    tooltip: tr('Архив операций'),
                    icon: Icon(Icons.inventory_2_outlined, color: AppColors.textPrimary, size: 21),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) => ArchivedTransactionsScreen(controller: widget.controller),
                        ),
                      );
                    },
                  ),
                  if (count > 0)
                    Positioned(
                      top: 8,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: GlassContainer(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              borderRadius: BorderRadius.circular(16),
              child: TextField(
                controller: _searchController,
                style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: tr('Поиск по названию или категории...'),
                  hintStyle: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.textMuted,
                    size: 20,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.textMuted,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            _searchController.clear();
                            widget.controller.setSearchQuery('');
                            setState(() {});
                          },
                        )
                      : null,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onChanged: (val) {
                  widget.controller.setSearchQuery(val);
                  setState(() {});
                },
              ),
            ),
          ),

          // Type Segmented Filters (Apple White Fill, No Blue Noise)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _buildTypeChip(tr('Все'), null),
                const SizedBox(width: 8),
                _buildTypeChip(tr('Расходы'), TransactionType.expense),
                const SizedBox(width: 8),
                _buildTypeChip(tr('Доходы'), TransactionType.income),
              ],
            ),
          ),

          // Period Filters
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: PeriodFilter.values.map((period) {
                final isSelected = widget.controller.selectedPeriod == period;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.controller.setPeriod(period);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        period.label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: isSelected
                              ? AppColors.onHoney
                              : AppColors.textPrimary.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),

          // Transactions List
          Expanded(
            child: transactions.isEmpty
                ? EmptyStateView(
                    icon: Icons.receipt_long_rounded,
                    title: tr('Пока нет операций'),
                    subtitle:
                        tr('За выбранный период ничего не записано. Выберите другой период или добавьте операцию.'),
                    actionLabel: tr('Добавить операцию'),
                    onAction: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) =>
                            AddTransactionModal(controller: widget.controller),
                      );
                    },
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                    itemCount: days.length,
                    itemBuilder: (context, index) => TransactionDay(
                      controller: widget.controller,
                      transactions: days[index],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeChip(String label, TransactionType? type) {
    final isSelected = widget.controller.selectedTypeFilter == type;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        widget.controller.setTypeFilter(type);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary
              : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
            color: isSelected
                ? AppColors.onHoney
                : AppColors.textPrimary.withValues(alpha: 0.85),
          ),
        ),
      ),
    );
  }
}
