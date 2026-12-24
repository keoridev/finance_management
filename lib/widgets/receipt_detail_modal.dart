import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Details of a transaction. With [onAmountChanged] the amount can be corrected
/// in place; the callback returns whether the new amount was accepted.
class ReceiptDetailModal extends StatefulWidget {
  final Transaction transaction;
  final TransactionCategory? category;
  final Account? account;
  final bool Function(double amount)? onAmountChanged;

  /// The categories to choose from. Empty when the category cannot be changed.
  final List<TransactionCategory> categories;
  final bool Function(String categoryId)? onCategoryChanged;

  const ReceiptDetailModal({
    super.key,
    required this.transaction,
    this.category,
    this.account,
    this.onAmountChanged,
    this.categories = const [],
    this.onCategoryChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required Transaction transaction,
    TransactionCategory? category,
    Account? account,
    bool Function(double amount)? onAmountChanged,
    List<TransactionCategory> categories = const [],
    bool Function(String categoryId)? onCategoryChanged,
  }) {
    HapticFeedback.mediumImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ReceiptDetailModal(
        transaction: transaction,
        category: category,
        account: account,
        onAmountChanged: onAmountChanged,
        categories: categories,
        onCategoryChanged: onCategoryChanged,
      ),
    );
  }

  @override
  State<ReceiptDetailModal> createState() => _ReceiptDetailModalState();
}

class _ReceiptDetailModalState extends State<ReceiptDetailModal> {
  late Transaction _transaction = widget.transaction;
  final _amountController = TextEditingController();
  late TransactionCategory? _category = widget.category;
  bool _isChoosingCategory = false;
  bool _isEditing = false;
  bool _isCopied = false;
  String? _error;

  bool get _isIncome => _transaction.type == TransactionType.income;

  String get _signedAmount =>
      '${_isIncome ? '+' : '−'}${CurrencyFormatter.formatExact(_transaction.amount)}';

  String get _date =>
      '${AppDateFormatter.formatFullDate(_transaction.date)} в ${AppDateFormatter.formatTime(_transaction.date)}';

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _startEditing() {
    HapticFeedback.selectionClick();
    final amount = _transaction.amount;
    final text = amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2).replaceAll('.', ',');
    _amountController.value = TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: 0, extentOffset: text.length),
    );
    setState(() {
      _isEditing = true;
      _error = null;
    });
  }

  void _saveAmount() {
    final amount = double.tryParse(_amountController.text.replaceAll(',', '.'));
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Введите сумму больше нуля');
      return;
    }
    if (amount != _transaction.amount) {
      if (!widget.onAmountChanged!(amount)) {
        setState(() => _error = 'Операция уже удалена, изменить её нельзя');
        return;
      }
      HapticFeedback.mediumImpact();
    }
    setState(() {
      _transaction = _transaction.copyWith(amount: amount);
      _isEditing = false;
      _isCopied = false;
    });
  }

  void _copy() {
    HapticFeedback.lightImpact();
    Clipboard.setData(
      ClipboardData(
        text: [
          _transaction.title,
          'Сумма: $_signedAmount',
          'Дата: $_date',
          if (widget.account != null) 'Счёт: ${widget.account!.bankName}',
          if (_category != null) 'Категория: ${_category!.name}',
        ].join('\n'),
      ),
    );
    setState(() => _isCopied = true);
  }

  @override
  Widget build(BuildContext context) {
    final note = _transaction.note;
    final media = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.88),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  _transaction.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: _isEditing ? 16 : 6),
                if (_isEditing) _buildAmountField() else _buildAmount(),
                const SizedBox(height: 20),
                _buildRow('Дата', _date),
                _buildRow('Счёт', widget.account?.bankName ?? 'Счёт удалён'),
                _buildCategory(),
                if (note != null && note.isNotEmpty) _buildRow('Заметка', note),
                const SizedBox(height: 20),
                _buildActions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _chooseCategory(TransactionCategory category) {
    HapticFeedback.selectionClick();
    if (category.id != _category?.id && !widget.onCategoryChanged!(category.id)) {
      return;
    }
    setState(() {
      _category = category;
      _isChoosingCategory = false;
      _isCopied = false;
    });
  }

  Widget _buildCategory() {
    final row = _buildRow('Категория', _category?.name ?? 'Без категории');
    if (widget.onCategoryChanged == null || widget.categories.isEmpty) return row;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          child: InkWell(
            onTap: () => setState(() => _isChoosingCategory = !_isChoosingCategory),
            child: Row(
              children: [
                Expanded(child: row),
                Text(
                  _isChoosingCategory ? 'Скрыть' : 'Изменить',
                  style: const TextStyle(fontSize: 14, color: AppColors.primary),
                ),
              ],
            ),
          ),
        ),
        if (_isChoosingCategory) ...[
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              'Следующие операции с этим названием попадут туда же',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in widget.categories)
                ActionChip(
                  avatar: Icon(category.icon, size: 18, color: category.color),
                  label: Text(category.name),
                  labelStyle: const TextStyle(fontSize: 14, color: Colors.white),
                  backgroundColor: category.id == _category?.id
                      ? category.color.withValues(alpha: 0.28)
                      : AppColors.surfaceElevated,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onPressed: () => _chooseCategory(category),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildAmount() {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        _signedAmount,
        style: TextStyle(
          fontFamily: AppTheme.displayFont,
          fontSize: 32,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.4,
          color: _isIncome ? AppColors.income : Colors.white,
        ),
      ),
    );
  }

  Widget _buildAmountField() {
    return TextField(
      controller: _amountController,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.done,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}([.,]\d{0,2})?')),
      ],
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: (_) => _saveAmount(),
      style: const TextStyle(
        fontFamily: AppTheme.displayFont,
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -1,
        color: Colors.white,
      ),
      decoration: InputDecoration(
        labelText: 'Новая сумма',
        suffixText: CurrencyFormatter.defaultCurrency,
        errorText: _error,
      ),
    );
  }

  Widget _buildActions() {
    final outlined = OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(50),
      side: const BorderSide(color: Colors.white24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
    final filled = ElevatedButton.styleFrom(
      minimumSize: const Size.fromHeight(50),
    );

    final secondary = _isEditing
        ? OutlinedButton(
            onPressed: () => setState(() => _isEditing = false),
            style: outlined,
            child: const Text('Отмена'),
          )
        : OutlinedButton(
            onPressed: _copy,
            style: outlined,
            child: Text(_isCopied ? 'Скопировано' : 'Скопировать'),
          );
    if (widget.onAmountChanged == null) return secondary;

    return Row(
      children: [
        Expanded(child: secondary),
        const SizedBox(width: 10),
        Expanded(
          child: ElevatedButton(
            onPressed: _isEditing ? _saveAmount : _startEditing,
            style: filled,
            child: FittedBox(
              child: Text(_isEditing ? 'Сохранить' : 'Изменить сумму'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
