import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'add_bank_account_modal.dart';
import 'create_category_modal.dart';
import 'photo_attachment.dart';
import 'transaction_success_overlay.dart';
import '../l10n/tr.dart';

class AddTransactionModal extends StatefulWidget {
  final FinanceController controller;
  final TransactionType initialType;
  final double? initialAmount;
  final String? initialTitle;
  final String? initialNote;

  const AddTransactionModal({
    super.key,
    required this.controller,
    this.initialType = TransactionType.expense,
    this.initialAmount,
    this.initialTitle,
    this.initialNote,
  });

  static Future<void> show(
    BuildContext context,
    FinanceController controller, {
    TransactionType defaultType = TransactionType.expense,
    double? initialAmount,
    String? initialTitle,
    String? initialNote,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddTransactionModal(
        controller: controller,
        initialType: defaultType,
        initialAmount: initialAmount,
        initialTitle: initialTitle,
        initialNote: initialNote,
      ),
    );
  }

  @override
  State<AddTransactionModal> createState() => _AddTransactionModalState();
}

class _AddTransactionModalState extends State<AddTransactionModal> {
  final _amountController = TextEditingController();
  final _titleController = TextEditingController();
  final _commentController = TextEditingController();
  String? _photoPath;
  final _amountFocusNode = FocusNode();

  late TransactionType _selectedType;
  late String _selectedCategoryId;
  late String _selectedAccountId;

  /// Where a transfer goes.
  String? _toAccountId;
  bool get _isTransfer => _selectedType == TransactionType.transfer;
  final DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType;
    final firstAcc = widget.controller.accounts.firstOrNull;
    _selectedAccountId = firstAcc?.id ?? '';
    _updateDefaultCategory();

    if (widget.initialAmount != null && widget.initialAmount! > 0) {
      _amountController.text = widget.initialAmount!.toStringAsFixed(widget.initialAmount! % 1 == 0 ? 0 : 2);
    }
    if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
      _titleController.text = widget.initialTitle!;
    }
  }

  /// A transfer needs two different accounts.
  void _keepAccountsApart() {
    if (_toAccountId != null && _toAccountId != _selectedAccountId) return;
    _toAccountId = widget.controller.accounts
        .where((a) => a.id != _selectedAccountId)
        .firstOrNull
        ?.id;
  }

  void _updateDefaultCategory() {
    final categories = widget.controller.categories
        .where((c) => c.type == _selectedType)
        .toList();
    if (categories.isNotEmpty) {
      _selectedCategoryId = categories.first.id;
    }
  }

  @override
  void dispose() {
    _amountFocusNode.dispose();
    _amountController.dispose();
    _titleController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  void _addQuickAmount(int value) {
    final current =
        double.tryParse(_amountController.text.replaceAll(' ', '').replaceAll(',', '.')) ?? 0.0;
    final updated = current + value;
    setState(() {
      _amountController.text = updated % 1 == 0
          ? updated.toInt().toString()
          : updated.toStringAsFixed(2);
    });
  }

  void _submit() {
    final rawText = _amountController.text
        .replaceAll(' ', '')
        .replaceAll(',', '.');
    final amount = double.tryParse(rawText);

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('Пожалуйста, введите сумму')),
        ),
      );
      return;
    }

    if (_isTransfer) return _submitTransfer(amount);

    final category = widget.controller.getCategoryById(_selectedCategoryId);
    String title = _titleController.text.trim();
    if (title.isEmpty) {
      title =
          category?.name ??
          (tr('Новая запись'));
    }

    final id = FinanceController.newTransactionId();
    widget.controller.addTransaction(
      id: id,
      title: title,
      amount: amount,
      date: _selectedDate,
      type: _selectedType,
      categoryId: _selectedCategoryId,
      accountId: _selectedAccountId,
      note: widget.initialNote,
      comment: _commentController.text.trim().isEmpty
          ? null
          : _commentController.text.trim(),
    );
    final photo = _photoPath;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (photo != null) {
      widget.controller.setTransactionPhoto(id, photo).then((isDone) {
        if (isDone) return;
        messenger?.showSnackBar(
          SnackBar(content: Text(tr('Операция записана, но фото не сохранилось'))),
        );
      });
    }

    Navigator.of(context).pop();

    final acc = widget.controller.getAccountById(_selectedAccountId);
    TransactionSuccessOverlay.show(
      context,
      title: title,
      amount: amount,
      bankName: acc?.bankName,
      isIncome: _selectedType == TransactionType.income,
      category: category,
    );
  }

  void _submitTransfer(double amount) {
    final to = _toAccountId;
    if (to == null) return;
    final title = widget.controller.transferTitle(to);
    final comment = _commentController.text.trim();
    widget.controller.addTransaction(
      title: title,
      amount: amount,
      date: _selectedDate,
      type: TransactionType.transfer,
      categoryId: TransactionCategory.transfer.id,
      accountId: _selectedAccountId,
      toAccountId: to,
      comment: comment.isEmpty ? null : comment,
    );
    Navigator.of(context).pop();
    TransactionSuccessOverlay.show(
      context,
      title: title,
      amount: amount,
      bankName: tr('с {0}', [widget.controller.getAccountById(_selectedAccountId)?.bankName]),
      isTransfer: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.controller.categories
        .where((c) => c.type == _selectedType)
        .toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 14,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
      Flexible(
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4.5,
                decoration: BoxDecoration(
                  color: AppColors.textPrimary.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header and type
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 10,
              children: [
                Text(
                  tr('Новая запись'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.4,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: AppColors.textPrimary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          _buildTypePill(
                            tr('Расход'),
                            TransactionType.expense,
                            AppColors.iosRed,
                          ),
                          _buildTypePill(
                            tr('Доход'),
                            TransactionType.income,
                            AppColors.iosGreen,
                          ),
                          if (widget.controller.accounts.length > 1)
                            _buildTypePill(
                              tr('Перевод'),
                              TransactionType.transfer,
                              AppColors.secondaryText,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Quick Shortcut Templates for fast auto-fill
            if (widget.controller.quickShortcuts.isNotEmpty &&
                _selectedType == TransactionType.expense) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    tr('Частые траты'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.controller.quickShortcuts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final s = widget.controller.quickShortcuts[idx];
                    return InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _amountController.text = s.amount.toInt() == s.amount
                              ? s.amount.toInt().toString()
                              : s.amount.toString();
                          _titleController.text = s.title;
                          _selectedCategoryId = s.categoryId;
                          if (widget.controller.getAccountById(s.accountId) != null) {
                            _selectedAccountId = s.accountId;
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(s.icon, size: 14, color: AppColors.ink(s.color)),
                            const SizedBox(width: 6),
                            Text(
                              '${s.title} ${CurrencyFormatter.shown(s.amount)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Amount Input Card (MBank / Revolut Style with zero borders on TextField)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (!_isTransfer) Text(
                        _selectedType == TransactionType.expense ? '- ' : '+ ',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          color: _selectedType == TransactionType.expense
                              ? AppColors.iosRed
                              : AppColors.iosGreen,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _amountController,
                          focusNode: _amountFocusNode,
                          autofocus: widget.initialAmount == null || widget.initialAmount == 0.0,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'^\d+[\.,]?\d{0,2}'),
                            ),
                          ],
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                            letterSpacing: -1,
                          ),
                          cursorColor: AppColors.textPrimary,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            hintText: '0',
                            hintStyle: TextStyle(
                              color: AppColors.textPrimary.withValues(alpha: 0.22),
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                            ),
                            suffixText: ' сом',
                            suffixStyle: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted,
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_amountController.text.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            _amountController.clear();
                            setState(() {});
                          },
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppColors.textPrimary.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Quick Preset Amount Chips
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 6,
                    runSpacing: 6,
                    children: [100, 500, 1000, 5000].map((val) {
                      return InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _addQuickAmount(val);
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '+$val',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Title / Comment with concise placeholder
            if (!_isTransfer) TextField(
              controller: _titleController,
              style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.surface,
                hintText: _selectedType == TransactionType.income
                    ? tr('Название: зарплата, перевод')
                    : tr('Название: обед, такси, кофе'),
                hintStyle: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _commentController,
              minLines: 1,
              maxLines: 3,
              inputFormatters: [LengthLimitingTextInputFormatter(300)],
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
              decoration: InputDecoration(
                filled: true,
                fillColor: AppColors.surface,
                hintText: tr('Комментарий, если нужен'),
                hintStyle: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 4),
            if (!_isTransfer) PhotoAttachment(
              path: _photoPath,
              onPicked: (path) {
                if (mounted) setState(() => _photoPath = path);
              },
              onRemoved: () => setState(() => _photoPath = null),
            ),
            const SizedBox(height: 10),

            // Select Bank Account Header (Clean single plus)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _isTransfer
                      ? tr('С какого счёта')
                      : _selectedType == TransactionType.expense
                      ? tr('Списать со счёта')
                      : tr('Зачислить на счёт'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                InkWell(
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    await AddBankAccountModal.show(context, widget.controller);
                    setState(() {});
                  },
                  child: Row(
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 14,
                        color: AppColors.textPrimary.withValues(alpha: 0.8),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        tr('Добавить банк'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Compact Single-Row Bank Chips (matching category chip aesthetics)
            _buildAccounts(_selectedAccountId, (id) {
              _selectedAccountId = id;
              if (_isTransfer) _keepAccountsApart();
            }),
            const SizedBox(height: 18),

            if (_isTransfer) ...[
              Text(
                tr('На какой счёт'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              _buildAccounts(
                _toAccountId,
                (id) => _toAccountId = id,
                except: _selectedAccountId,
              ),
              const SizedBox(height: 12),
              Text(
                tr('Перевод меняет балансы, но не попадает ни в расходы, ни в доходы.'),
                style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
              ),
            ] else ...[
            // Select Category (Clean single plus)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr('Категория'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                InkWell(
                  onTap: () async {
                    HapticFeedback.selectionClick();
                    await CreateCategoryModal.show(context, widget.controller);
                    setState(() {});
                  },
                  child: Row(
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 14,
                        color: AppColors.textPrimary.withValues(alpha: 0.8),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        tr('Создать категорию'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: categories.map((cat) {
                final isSelected = cat.id == _selectedCategoryId;
                return InkWell(
                  onTap: () => setState(() => _selectedCategoryId = cat.id),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? cat.color.withValues(alpha: 0.42)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          cat.icon,
                          size: 14,
                          color: isSelected ? AppColors.textPrimary : AppColors.ink(cat.color),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          cat.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: isSelected
                                ? AppColors.textPrimary
                                : AppColors.textLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            ],
          ],
        ),
        ),
      ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              _submit();
            },
            child: Text(
              switch (_selectedType) {
                TransactionType.expense => tr('Записать расход'),
                TransactionType.income => tr('Записать доход'),
                TransactionType.transfer => tr('Записать перевод'),
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccounts(String? selected, void Function(String id) onSelected, {String? except}) =>
      Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.controller.accounts.where((a) => a.id != except).map((acc) {
                final isSelected = acc.id == selected;
                final accIcon = acc.type == AccountType.cash
                    ? Icons.payments_rounded
                    : Icons.credit_card_rounded;
                return InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => onSelected(acc.id));
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? acc.color.withValues(alpha: 0.42)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          accIcon,
                          size: 14,
                          color: isSelected ? AppColors.textPrimary : AppColors.ink(acc.color),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          acc.bankName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? AppColors.textPrimary
                                : AppColors.textLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );

  Widget _buildTypePill(String label, TransactionType type, Color color) {
    final isSelected = _selectedType == type;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _selectedType = type;
          if (_isTransfer) _keepAccountsApart();
          _updateDefaultCategory();
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? AppColors.onTone : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
