import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../models/debt.dart';
import '../models/transaction.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'photo_attachment.dart';
import 'split_bill_sheet.dart';
import '../l10n/tr.dart';

/// Saves the photo at the path, or removes it for null. Returns whether it
/// worked and the path of the photo shown from now on.
typedef PhotoChanged = Future<(bool, String?)> Function(String? path);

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

  /// How many other payments to the same shop stand in another category.
  final int Function(String categoryId)? strayCount;
  final int Function(String categoryId)? onMoveStray;
  final String? photoPath;
  final bool Function(String comment)? onCommentChanged;
  final PhotoChanged? onPhotoChanged;
  final DebtsOfFriends? onDebts;

  /// Says that the expense was cash taken from an ATM. Null when it cannot be.
  final VoidCallback? onWithdrawal;

  /// The accounts to choose from. The callback returns how many other payments
  /// of the same card went along, or null when nothing was moved.
  final List<Account> accounts;
  final int? Function(String accountId)? onAccountChanged;

  /// The debts this operation has begun or paid.
  final List<Debt> debts;

  /// Makes a debt of the operation, or opens the one that is there.
  final void Function(Debt? debt)? onDebt;

  const ReceiptDetailModal({
    super.key,
    required this.transaction,
    this.category,
    this.account,
    this.onAmountChanged,
    this.categories = const [],
    this.onCategoryChanged,
    this.strayCount,
    this.onMoveStray,
    this.photoPath,
    this.onCommentChanged,
    this.onPhotoChanged,
    this.onDebts,
    this.onWithdrawal,
    this.accounts = const [],
    this.onAccountChanged,
    this.debts = const [],
    this.onDebt,
  });

  static Future<void> show(
    BuildContext context, {
    required Transaction transaction,
    TransactionCategory? category,
    Account? account,
    bool Function(double amount)? onAmountChanged,
    List<TransactionCategory> categories = const [],
    bool Function(String categoryId)? onCategoryChanged,
    int Function(String categoryId)? strayCount,
    int Function(String categoryId)? onMoveStray,
    String? photoPath,
    bool Function(String comment)? onCommentChanged,
    PhotoChanged? onPhotoChanged,
    DebtsOfFriends? onDebts,
    VoidCallback? onWithdrawal,
    List<Account> accounts = const [],
    int? Function(String accountId)? onAccountChanged,
    List<Debt> debts = const [],
    void Function(Debt? debt)? onDebt,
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
        strayCount: strayCount,
        onMoveStray: onMoveStray,
        photoPath: photoPath,
        onCommentChanged: onCommentChanged,
        onPhotoChanged: onPhotoChanged,
        onDebts: onDebts,
        onWithdrawal: onWithdrawal,
        accounts: accounts,
        onAccountChanged: onAccountChanged,
        debts: debts,
        onDebt: onDebt,
      ),
    );
  }

  @override
  State<ReceiptDetailModal> createState() => _ReceiptDetailModalState();
}

class _ReceiptDetailModalState extends State<ReceiptDetailModal> {
  late Transaction _transaction = widget.transaction;
  final _amountController = TextEditingController();
  final _commentController = TextEditingController();
  late String? _photoPath = widget.photoPath;
  bool _isWriting = false;
  late TransactionCategory? _category = widget.category;
  bool _isChoosingCategory = false;
  late Account? _account = widget.account;
  bool _isChoosingAccount = false;
  int _movedWithCard = 0;

  /// Payments to the same shop to move after this one, and how many were moved.
  int _stray = 0;
  int _moved = 0;
  bool _isEditing = false;
  bool _isCopied = false;
  String? _error;

  bool get _isIncome => _transaction.type == TransactionType.income;

  String get _signedAmount =>
      '${_transaction.type == TransactionType.transfer
          ? ''
          : _isIncome
          ? '+'
          : '−'}${CurrencyFormatter.shown(_transaction.amount)}';

  String get _date =>
      tr('{0} в {1}', [AppDateFormatter.formatFullDate(_transaction.date), AppDateFormatter.formatTime(_transaction.date)]);

  @override
  void dispose() {
    _amountController.dispose();
    _commentController.dispose();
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
      setState(() => _error = tr('Введите сумму больше нуля'));
      return;
    }
    if (amount != _transaction.amount) {
      if (!widget.onAmountChanged!(amount)) {
        setState(() => _error = tr('Операция уже удалена, изменить её нельзя'));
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
          tr('Сумма: {0}', [_signedAmount]),
          tr('Дата: {0}', [_date]),
          if (_account != null) tr('Счёт: {0}', [_account!.bankName]),
          if (_category != null) tr('Категория: {0}', [_category!.name]),
          if (_transaction.comment != null) tr('Комментарий: {0}', [_transaction.comment]),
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
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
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
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  tr(_transaction.title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: _isEditing ? 16 : 6),
                if (_isEditing) _buildAmountField() else _buildAmount(),
                const SizedBox(height: 20),
                _buildRow(tr('Дата'), _date),
                _buildAccount(),
                _buildCategory(),
                _buildComment(),
                if (note != null && note.isNotEmpty) _buildRow(tr('Источник'), CurrencyFormatter.masked(note)),
                if (widget.onPhotoChanged != null) ...[
                  const SizedBox(height: 10),
                  PhotoAttachment(
                    path: _photoPath,
                    onPicked: _changePhoto,
                    onRemoved: () => _changePhoto(null),
                  ),
                ],
                const SizedBox(height: 20),
                _buildActions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _changePhoto(String? source) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final (isDone, path) = await widget.onPhotoChanged!(source);
    if (!isDone) {
      messenger?.showSnackBar(
        SnackBar(content: Text(tr('Фото не сохранилось. Проверьте, есть ли место на телефоне'))),
      );
    }
    if (mounted) setState(() => _photoPath = path);
  }

  void _startWriting() {
    _commentController.text = _transaction.comment ?? '';
    setState(() => _isWriting = true);
  }

  void _saveComment() {
    final text = _commentController.text.trim();
    if (!widget.onCommentChanged!(text)) return;
    HapticFeedback.selectionClick();
    setState(() {
      _transaction = _transaction.copyWith(comment: text);
      _isWriting = false;
      _isCopied = false;
    });
  }

  Widget _buildComment() {
    final comment = _transaction.comment;
    if (widget.onCommentChanged == null) {
      return comment == null ? const SizedBox.shrink() : _buildRow(tr('Комментарий'), comment);
    }
    if (_isWriting) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: TextField(
          controller: _commentController,
          autofocus: true,
          // Closing the sheet must not lose the text.
          onTapOutside: (_) => _saveComment(),
          minLines: 1,
          maxLines: 4,
          maxLength: 300,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(fontSize: 15, color: AppColors.textPrimary),
          decoration: InputDecoration(
            labelText: tr('Комментарий'),
            suffixIcon: IconButton(
              tooltip: tr('Сохранить комментарий'),
              icon: Icon(Icons.check_rounded, color: AppColors.accentText),
              onPressed: _saveComment,
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      child: InkWell(
        onTap: _startWriting,
        child: Row(
          children: [
            Expanded(child: _buildRow(tr('Комментарий'), comment ?? tr('Нет'))),
            const SizedBox(width: 10),
            Text(
              comment == null ? tr('Написать') : tr('Исправить'),
              style: TextStyle(fontSize: 14, color: AppColors.accentText),
            ),
          ],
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
      if (category.id != _category?.id) _stray = widget.strayCount?.call(category.id) ?? 0;
      _moved = 0;
      _category = category;
      _isChoosingCategory = false;
      _isCopied = false;
    });
  }

  /// Two cards of one bank differ only by the name.
  String _nameOf(Account account) =>
      widget.accounts.where((a) => a.bankName == account.bankName).length > 1 ? tr(account.name) : account.bankName;

  void _chooseAccount(Account account) {
    HapticFeedback.selectionClick();
    var moved = 0;
    if (account.id != _account?.id) {
      final result = widget.onAccountChanged!(account.id);
      if (result == null) return;
      moved = result;
    }
    setState(() {
      _movedWithCard = moved;
      _account = account;
      _isChoosingAccount = false;
      _isCopied = false;
    });
  }

  Widget _buildAccount() {
    final account = _account;
    final row = _buildRow(tr('Счёт'), account == null ? tr('Счёт удалён') : _nameOf(account));
    if (widget.onAccountChanged == null || widget.accounts.every((a) => a.id == account?.id)) return row;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          child: InkWell(
            onTap: () => setState(() => _isChoosingAccount = !_isChoosingAccount),
            child: Row(
              children: [
                Expanded(child: row),
                Text(
                  _isChoosingAccount ? tr('Скрыть') : tr('Изменить'),
                  style: TextStyle(fontSize: 14, color: AppColors.accentText),
                ),
              ],
            ),
          ),
        ),
        if (_isChoosingAccount)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in widget.accounts)
                  ActionChip(
                    label: Text(_nameOf(a)),
                    labelStyle: TextStyle(fontSize: 14, color: AppColors.textPrimary),
                    backgroundColor: a.id == account?.id
                        ? AppColors.primary.withValues(alpha: 0.28)
                        : AppColors.surfaceElevated,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    onPressed: () => _chooseAccount(a),
                  ),
              ],
            ),
          )
        else if (_movedWithCard > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              tr('Вместе с ней перенесено операций по этой карте: {0}', [_movedWithCard]),
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          ),
      ],
    );
  }

  Widget _buildCategory() {
    final row = _buildRow(tr('Категория'), _category?.name ?? tr('Без категории'));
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
                  _isChoosingCategory ? tr('Скрыть') : tr('Изменить'),
                  style: TextStyle(fontSize: 14, color: AppColors.accentText),
                ),
              ],
            ),
          ),
        ),
        if (_isChoosingCategory) ...[
          Padding(
            padding: EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              tr('Следующие операции с этим названием попадут туда же'),
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in widget.categories)
                ActionChip(
                  avatar: Icon(category.icon, size: 18, color: AppColors.ink(category.color)),
                  label: Text(category.name),
                  labelStyle: TextStyle(fontSize: 14, color: AppColors.textPrimary),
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
        ] else if (_moved > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              tr('Перенесено прошлых операций: {0}', [_moved]),
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          )
        else if (_stray > 0)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                HapticFeedback.mediumImpact();
                final moved = widget.onMoveStray?.call(_category!.id) ?? 0;
                setState(() {
                  _moved = moved;
                  _stray = 0;
                });
              },
              style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12)),
              child: Text(tr('Перенести и прошлые с этим названием: {0}', [_stray])),
            ),
          ),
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
          fontSize: 32,
          fontWeight: FontWeight.w700,
          letterSpacing: -1.4,
          color: _isIncome ? AppColors.income : AppColors.textPrimary,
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
      style: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -1,
        color: AppColors.textPrimary,
      ),
      decoration: InputDecoration(
        labelText: tr('Новая сумма'),
        suffixText: CurrencyFormatter.defaultCurrency,
        errorText: _error,
      ),
    );
  }

  Widget _buildActions() {
    final outlined = OutlinedButton.styleFrom(
      foregroundColor: AppColors.textPrimary,
      minimumSize: const Size.fromHeight(50),
      side: BorderSide(color: AppColors.surfaceElevated),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
    final filled = ElevatedButton.styleFrom(
      minimumSize: const Size.fromHeight(50),
    );

    final secondary = _isEditing
        ? OutlinedButton(
            onPressed: () => setState(() => _isEditing = false),
            style: outlined,
            child: Text(tr('Отмена')),
          )
        : OutlinedButton(
            onPressed: _copy,
            style: outlined,
            child: Text(_isCopied ? tr('Скопировано') : tr('Скопировать')),
          );
    if (widget.onAmountChanged == null) return secondary;

    final buttons = Row(
      children: [
        Expanded(child: secondary),
        const SizedBox(width: 10),
        Expanded(
          child: ElevatedButton(
            onPressed: _isEditing ? _saveAmount : _startEditing,
            style: filled,
            child: FittedBox(
              child: Text(_isEditing ? tr('Сохранить') : tr('Изменить сумму')),
            ),
          ),
        ),
      ],
    );
    if (_isEditing || _transaction.type == TransactionType.transfer) return buttons;
    final isExpense = _transaction.type == TransactionType.expense;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        buttons,
        const SizedBox(height: 4),
        if (widget.onDebt case final onDebt?)
          for (final debt in widget.debts.isEmpty ? <Debt?>[null] : widget.debts)
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                onDebt(debt);
              },
              icon: const Icon(Icons.handshake_outlined, size: 20),
              label: Text(
                debt != null
                    ? (debt.isOpen ? tr('Долг: {0}', [debt.person]) : tr('Долг закрыт: {0}', [debt.person]))
                    : isExpense
                    ? tr('Это долг, мне вернут')
                    : tr('Это долг, мне возвращать'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
        if (isExpense)
          TextButton.icon(
            onPressed: () => SplitBillSheet.show(
              context,
              _transaction.title,
              _transaction.amount,
              onDebts: widget.onDebts,
            ),
            icon: const Icon(Icons.group_outlined, size: 20),
            label: Text(tr('Разделить с друзьями')),
          ),
        if (widget.onWithdrawal != null)
          TextButton.icon(
            onPressed: () {
              Navigator.of(context).pop();
              widget.onWithdrawal!();
            },
            icon: const Icon(Icons.payments_outlined, size: 20),
            label: Text(tr('Это снятие наличных')),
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
            width: 104,
            child: Text(
              label,
              style: TextStyle(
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
              style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
