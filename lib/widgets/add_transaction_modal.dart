import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/quick_payment_shortcut.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'add_bank_account_modal.dart';
import 'amount_pad.dart';
import 'create_category_modal.dart';
import 'felt_ornament.dart';
import 'photo_attachment.dart';
import 'transaction_success_overlay.dart';

/// What takes the place of the digits at the bottom.
enum _Panel { digits, from, to, date, none }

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
      useSafeArea: true,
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
  late final _amount = TypedAmount(widget.initialAmount ?? 0);
  late final _title = TextEditingController(text: widget.initialTitle);
  final _comment = TextEditingController();
  String? _photoPath;

  late TransactionType _type = widget.initialType;
  late String _accountId;

  /// Where a transfer goes.
  String? _toAccountId;

  /// Null until the name tells it or the person picks one.
  String? _categoryId;
  bool _isCategoryPicked = false;
  late List<TransactionCategory> _categories;

  DateTime? _day;
  _Panel _panel = _Panel.digits;
  bool _hasMore = false;
  bool _isSaved = false;

  FinanceController get _controller => widget.controller;
  bool get _isTransfer => _type == TransactionType.transfer;

  @override
  void initState() {
    super.initState();
    final last = _controller.transactions.firstOrNull?.accountId;
    _accountId =
        [_controller.selectedAccountId, last]
            .where((id) => id != null && _controller.getAccountById(id) != null)
            .firstOrNull ??
        _controller.accounts.firstOrNull?.id ??
        '';
    _sortCategories();
    _guess();
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _comment.dispose();
    super.dispose();
  }

  /// The ones the person uses most come first, and stay so while the sheet is open.
  void _sortCategories() {
    final used = <String, int>{};
    for (final t in _controller.transactions.where((t) => t.type == _type).take(200)) {
      used[t.categoryId] = (used[t.categoryId] ?? 0) + 1;
    }
    final own = _controller.categories.where((c) => c.type == _type).toList();
    int weight(TransactionCategory c) => c.id.startsWith('cat_other') ? -1 : used[c.id] ?? 0;
    final order = {for (final (i, c) in own.indexed) c.id: i};
    _categories = own
      ..sort((a, b) {
        final byUse = weight(b).compareTo(weight(a));
        return byUse != 0 ? byUse : order[a.id]!.compareTo(order[b.id]!);
      });
  }

  /// The category from the name. What the person has picked is not touched.
  void _guess() {
    if (_isCategoryPicked || _isTransfer) return;
    final guess = _controller.guessCategoryFor(_title.text, _type);
    if (guess != _categoryId) setState(() => _categoryId = guess);
  }

  void _setType(TransactionType type) {
    if (type == _type) return;
    HapticFeedback.selectionClick();
    setState(() {
      _type = type;
      _panel = _Panel.digits;
      _categoryId = null;
      _isCategoryPicked = false;
      if (_isTransfer) _keepAccountsApart();
      _sortCategories();
    });
    _guess();
  }

  /// A transfer needs two different accounts.
  void _keepAccountsApart() {
    if (_toAccountId != null && _toAccountId != _accountId) return;
    _toAccountId = _controller.accounts.where((a) => a.id != _accountId).firstOrNull?.id;
  }

  void _open(_Panel panel) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() => _panel = _panel == panel ? _Panel.digits : panel);
  }

  void _fill(QuickPaymentShortcut s) {
    HapticFeedback.selectionClick();
    _amount.set(s.amount);
    setState(() {
      _title.text = s.title;
      _categoryId = s.categoryId;
      _isCategoryPicked = true;
      if (_controller.getAccountById(s.accountId) != null) _accountId = s.accountId;
    });
  }

  void _pickAccount(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_panel == _Panel.to) {
        _toAccountId = id;
      } else {
        _accountId = id;
        if (_isTransfer) _keepAccountsApart();
      }
      _panel = _Panel.digits;
    });
  }

  Future<void> _addAccount() async {
    final known = {for (final a in _controller.accounts) a.id};
    await AddBankAccountModal.show(context, _controller);
    if (!mounted) return;
    final added = _controller.accounts.where((a) => !known.contains(a.id)).firstOrNull;
    added == null ? setState(() {}) : _pickAccount(added.id);
  }

  Future<void> _addCategory() async {
    HapticFeedback.selectionClick();
    final known = {for (final c in _controller.categories) c.id};
    await CreateCategoryModal.show(context, _controller);
    if (!mounted) return;
    setState(() {
      _sortCategories();
      final added = _categories.where((c) => !known.contains(c.id)).firstOrNull;
      if (added == null) return;
      _categoryId = added.id;
      _isCategoryPicked = true;
    });
  }

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  void _pickDay(int daysAgo) {
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    setState(() {
      _day = daysAgo == 0 ? null : DateTime(now.year, now.month, now.day - daysAgo);
      _panel = _Panel.digits;
    });
  }

  Future<void> _pickOtherDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _day = _dayOf(picked) == _dayOf(now) ? null : _dayOf(picked);
      _panel = _Panel.digits;
    });
  }

  /// Another day keeps the hour of now.
  DateTime get _date {
    final now = DateTime.now(), day = _day;
    return day == null ? now : DateTime(day.year, day.month, day.day, now.hour, now.minute, now.second);
  }

  String _dayName(DateTime? day) {
    if (day == null) return tr('Сегодня');
    final now = DateTime.now();
    return day == DateTime(now.year, now.month, now.day - 1) ? tr('Вчера') : AppDateFormatter.formatDay(day);
  }

  void _submit() {
    final amount = _amount.amount;
    final to = _toAccountId;
    if (amount <= 0 || _isSaved || (_isTransfer && to == null)) return;
    _isSaved = true;
    HapticFeedback.mediumImpact();

    final comment = _comment.text.trim();
    final account = _controller.getAccountById(_accountId);
    final categoryId = _isTransfer
        ? TransactionCategory.transfer.id
        : _categoryId ?? (_type == TransactionType.income ? 'cat_other_income' : 'cat_other_expense');
    final category = _isTransfer ? null : _controller.getCategoryById(categoryId);
    final typed = _title.text.trim();
    final title = _isTransfer
        ? _controller.transferTitle(to!)
        : typed.isNotEmpty
        ? typed
        : category?.name ?? tr('Новая запись');

    final id = FinanceController.newTransactionId();
    _controller.addTransaction(
      id: id,
      title: title,
      amount: amount,
      date: _date,
      type: _type,
      categoryId: categoryId,
      accountId: _accountId,
      toAccountId: _isTransfer ? to : null,
      note: _isTransfer ? null : widget.initialNote,
      comment: comment.isEmpty ? null : comment,
    );
    final photo = _isTransfer ? null : _photoPath;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (photo != null) {
      _controller.setTransactionPhoto(id, photo).then((isDone) {
        if (isDone) return;
        messenger?.showSnackBar(
          SnackBar(content: Text(tr('Операция записана, но фото не сохранилось'))),
        );
      });
    }

    Navigator.of(context).pop();
    TransactionSuccessOverlay.show(
      context,
      title: title,
      amount: amount,
      bankName: _isTransfer ? tr('с {0}', [account?.bankName]) : account?.bankName,
      isIncome: _type == TransactionType.income,
      isTransfer: _isTransfer,
      category: category,
      onUndo: () => _undo(_controller, id),
    );
  }

  /// The sheet is already closed by then.
  static void _undo(FinanceController controller, String id) => controller.deleteTransaction(id);

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    // On a short screen the account and the day matter more than the ornament.
    final isShort = height < 700;
    return Material(
      color: AppColors.surfaceSubtle,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _AwayWithKeyboard(
                    isOn: isShort,
                    child: Padding(padding: const EdgeInsets.fromLTRB(18, 0, 18, 12), child: _buildTypes()),
                  ),
                  _side(_buildAmount()),
                  _AwayWithKeyboard(
                    isOn: isShort,
                    child: SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(38),
                      child: _buildUnderAmount(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (!isShort) ...[
                    _side(FeltOrnament(color: AppColors.primary, height: 18)),
                    const SizedBox(height: 12),
                  ],
                  if (_isTransfer)
                    _side(_buildTransfer())
                  else ...[
                    _side(_buildTitle()),
                    const SizedBox(height: 12),
                    _CategoryStrip(
                      key: ValueKey(_type),
                      categories: _categories,
                      selected: _categoryId,
                      onSelected: (id) {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _categoryId = id;
                          _isCategoryPicked = true;
                        });
                      },
                      onAdd: _addCategory,
                    ),
                  ],
                  _side(_buildDetails()),
                  if (_hasMore) _side(_buildMore()),
                ],
              ),
            ),
          ),
          _side(
            _PanelSpace(
              height: _panel == _Panel.none ? 0 : (height * (isShort ? 0.26 : 0.29)).clamp(150.0, 236.0),
              child: _buildPanel(),
            ),
          ),
          const SizedBox(height: 8),
          _side(
            ListenableBuilder(
              listenable: _amount,
              builder: (_, _) => ElevatedButton(
                onPressed: _amount.amount > 0 ? _submit : null,
                child: Text(
                  switch (_type) {
                    TransactionType.expense => tr('Записать расход'),
                    TransactionType.income => tr('Записать доход'),
                    TransactionType.transfer => tr('Записать перевод'),
                  },
                ),
              ),
            ),
          ),
          const _KeyboardSpace(),
        ],
      ),
    );
  }

  Widget _side(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: child);

  Widget _buildTypes() => DecoratedBox(
    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
    child: Row(
      children: [
        for (final (type, label) in [
          (TransactionType.expense, tr('Расход')),
          (TransactionType.income, tr('Доход')),
          if (_controller.accounts.length > 1) (TransactionType.transfer, tr('Перевод')),
        ])
          Expanded(
            child: Semantics(
              button: true,
              selected: type == _type,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _setType(type),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 42),
                  alignment: Alignment.center,
                  decoration: type == _type
                      ? BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12))
                      : null,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: type == _type ? AppColors.onHoney : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _buildAmount() => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () {
      FocusScope.of(context).unfocus();
      setState(() => _panel = _Panel.digits);
    },
    child: SizedBox(
      height: 58,
      child: ListenableBuilder(
        listenable: _amount,
        builder: (_, _) {
          final isEmpty = _amount.value.isEmpty;
          return Semantics(
            liveRegion: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${_amount.shown}\u00A0${CurrencyFormatter.defaultCurrency}',
                key: const ValueKey('amount'),
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 48,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                  color: isEmpty
                      ? AppColors.textMuted
                      : _type == TransactionType.income
                      ? AppColors.income
                      : AppColors.textPrimary,
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  /// Frequent payments while there is no sum, then what is left on the account.
  Widget _buildUnderAmount() => ListenableBuilder(
    listenable: _amount,
    builder: (_, _) {
      if (_amount.value.isEmpty) {
        final frequent = _controller.quickShortcuts;
        if (_type != TransactionType.expense || frequent.isEmpty) return const SizedBox.shrink();
        return ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          itemCount: frequent.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Semantics(
            button: true,
            child: PressArea(
              color: AppColors.surface,
              onTap: () => _fill(frequent[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  child: Text(
                    '${tr(frequent[i].title)} ${CurrencyFormatter.shown(frequent[i].amount)}',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.textPrimary),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      final account = _controller.getAccountById(_accountId);
      // A balance nobody has told says nothing.
      if (account == null || account.balance <= 0) return const SizedBox.shrink();
      final left = _type == TransactionType.income ? account.balance + _amount.amount : account.balance - _amount.amount;
      return _side(
        Center(
          child: Text(
            _type == TransactionType.income
                ? tr('На {0} станет {1}', [account.name, CurrencyFormatter.shownBalance(left)])
                : tr('На {0} останется {1}', [account.name, CurrencyFormatter.shownBalance(left)]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: CurrencyFormatter.isBelowZero(left) ? AppColors.expense : AppColors.textSecondary,
            ),
          ),
        ),
      );
    },
  );

  Widget _buildTitle() => TextField(
    controller: _title,
    onChanged: (_) => _guess(),
    onTap: () {
      if (_panel != _Panel.digits && _panel != _Panel.none) setState(() => _panel = _Panel.digits);
    },
    textCapitalization: TextCapitalization.sentences,
    textInputAction: TextInputAction.done,
    style: TextStyle(fontSize: 16, color: AppColors.textPrimary),
    decoration: InputDecoration(
      hintText: _type == TransactionType.income ? tr('От кого или за что') : tr('На что потратили'),
    ),
  );

  Widget _buildDetails() {
    final account = _controller.getAccountById(_accountId);
    return Row(
      children: [
        if (!_isTransfer) ...[
          Flexible(
            flex: 4,
            child: _Detail(
              icon: account?.type.icon ?? Icons.credit_card_rounded,
              label: account?.name ?? tr('Счёт'),
              isOpen: _panel == _Panel.from,
              onTap: () => _open(_Panel.from),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          flex: 5,
          child: _Detail(
            icon: Icons.calendar_today_rounded,
            label: _dayName(_day),
            isOpen: _panel == _Panel.date,
            onTap: () => _open(_Panel.date),
          ),
        ),
        const SizedBox(width: 8),
        _Detail(
          label: tr('Ещё'),
          isOpen: _hasMore,
          onTap: () {
            HapticFeedback.selectionClick();
            FocusScope.of(context).unfocus();
            setState(() {
              _hasMore = !_hasMore;
              _panel = _hasMore ? _Panel.none : _Panel.digits;
            });
          },
        ),
      ],
    );
  }

  Widget _buildTransfer() {
    Widget row(String label, String? id, _Panel panel) {
      final account = id == null ? null : _controller.getAccountById(id);
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(panel),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(account?.type.icon ?? Icons.credit_card_rounded, size: 22, color: AppColors.textSecondary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    Text(
                      account?.name ?? tr('Счёт'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                  ],
                ),
              ),
              Icon(
                _panel == panel ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                size: 22,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        row(tr('С какого счёта'), _accountId, _Panel.from),
        row(tr('На какой счёт'), _toAccountId, _Panel.to),
      ],
    );
  }

  Widget _buildMore() => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _comment,
          minLines: 1,
          maxLines: 3,
          inputFormatters: [LengthLimitingTextInputFormatter(300)],
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(fontSize: 16, color: AppColors.textPrimary),
          decoration: InputDecoration(hintText: tr('Комментарий')),
        ),
        if (!_isTransfer) ...[
          const SizedBox(height: 6),
          PhotoAttachment(
            path: _photoPath,
            onPicked: (path) {
              if (mounted) setState(() => _photoPath = path);
            },
            onRemoved: () => setState(() => _photoPath = null),
          ),
        ],
      ],
    ),
  );

  Widget _buildPanel() => switch (_panel) {
    _Panel.none => const SizedBox.shrink(),
    _Panel.digits => AmountPad(amount: _amount),
    _Panel.date => Column(
      children: [
        for (var ago = 0; ago < 3; ago++)
          () {
            final now = DateTime.now();
            final day = DateTime(now.year, now.month, now.day - ago);
            return Expanded(
              child: _Choice(
              title: ago == 2 ? tr('Позавчера') : _dayName(ago == 0 ? null : day),
              trailing: AppDateFormatter.formatDayMonth(day),
              isSelected: (_day ?? _dayOf(now)) == day,
              onTap: () => _pickDay(ago),
              ),
            );
          }(),
        Expanded(
          child: _Choice(title: tr('Другой день'), icon: Icons.calendar_month_rounded, onTap: _pickOtherDay),
        ),
      ],
    ),
    _Panel.from || _Panel.to => ListView(
      padding: EdgeInsets.zero,
      children: [
        for (final a in _controller.accounts)
          if (_panel == _Panel.from || a.id != _accountId)
            _Choice(
              title: a.name,
              icon: a.type.icon,
              iconColor: AppColors.ink(a.color),
              trailing: CurrencyFormatter.shownBalance(a.balance),
              isSelected: a.id == (_panel == _Panel.to ? _toAccountId : _accountId),
              onTap: () => _pickAccount(a.id),
            ),
        _Choice(title: tr('Добавить счёт'), icon: Icons.add_rounded, onTap: _addAccount),
      ],
    ),
  };
}

/// The keyboard of the phone comes over the panel: the sheet grows only by
/// what is missing. Nothing else is built again while the keyboard moves.
class _PanelSpace extends StatelessWidget {
  final double height;
  final Widget child;

  const _PanelSpace({required this.height, required this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: math.max(0, height - MediaQuery.viewInsetsOf(context).bottom),
    child: ClipRect(
      child: OverflowBox(alignment: Alignment.topCenter, minHeight: height, maxHeight: height, child: child),
    ),
  );
}

/// On a short screen gives its place to the categories while a name is typed.
class _AwayWithKeyboard extends StatelessWidget {
  final bool isOn;
  final Widget child;

  const _AwayWithKeyboard({required this.isOn, required this.child});

  @override
  Widget build(BuildContext context) =>
      Visibility(visible: !isOn || MediaQuery.viewInsetsOf(context).bottom < 100, child: child);
}

class _KeyboardSpace extends StatelessWidget {
  const _KeyboardSpace();

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom + 14);
}

/// A word under the categories that opens a choice.
class _Detail extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool isOpen;
  final VoidCallback onTap;

  const _Detail({this.icon, required this.label, required this.isOpen, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: AppColors.textSecondary),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.textPrimary),
              ),
            ),
            Icon(
              isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              size: 20,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    ),
  );
}

/// One row of the panel: an account or a day.
class _Choice extends StatelessWidget {
  final String title;
  final IconData? icon;
  final Color? iconColor;
  final String? trailing;
  final bool isSelected;
  final VoidCallback onTap;

  const _Choice({
    required this.title,
    this.icon,
    this.iconColor,
    this.trailing,
    this.isSelected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    selected: isSelected,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Icon(
                  isSelected ? Icons.check_rounded : icon,
                  size: 22,
                  color: isSelected ? AppColors.accentText : iconColor ?? AppColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              Text(trailing!, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The categories in one line. The chosen one is brought into sight.
class _CategoryStrip extends StatefulWidget {
  final List<TransactionCategory> categories;
  final String? selected;
  final ValueChanged<String> onSelected;
  final VoidCallback onAdd;

  const _CategoryStrip({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.onAdd,
  });

  @override
  State<_CategoryStrip> createState() => _CategoryStripState();
}

class _CategoryStripState extends State<_CategoryStrip> {
  static const double _width = 80;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.selected != null) _reveal();
  }

  @override
  void didUpdateWidget(_CategoryStrip old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected && widget.selected != null) _reveal();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    final index = widget.categories.indexWhere((c) => c.id == widget.selected);
    if (index < 0) return;
    final view = _scroll.position;
    final start = index * _width, end = start + _width + 20;
    if (start >= view.pixels && end <= view.pixels + view.viewportDimension) return;
    final to = (start - (view.viewportDimension - _width) / 2).clamp(0.0, view.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
    }
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56 + MediaQuery.textScalerOf(context).scale(18),
    child: ListView.builder(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      scrollCacheExtent: const ScrollCacheExtent.pixels(_width),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      itemExtent: _width,
      itemCount: widget.categories.length + 1,
      itemBuilder: (_, i) {
        if (i == widget.categories.length) {
          return _tile(Icons.add_rounded, tr('Новая'), AppColors.textSecondary, null, widget.onAdd);
        }
        final c = widget.categories[i];
        final isSelected = c.id == widget.selected;
        return _tile(
          c.icon,
          c.name,
          isSelected ? AppColors.onHoney : AppColors.ink(c.color),
          isSelected ? AppColors.shown(c.color) : null,
          () => widget.onSelected(c.id),
        );
      },
    ),
  );

  Widget _tile(IconData icon, String name, Color ink, Color? fill, VoidCallback onTap) => Semantics(
    button: true,
    selected: fill != null,
    child: PressArea(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: fill ?? AppColors.surface, borderRadius: BorderRadius.circular(16)),
            child: Icon(icon, size: 24, color: ink),
          ),
          const SizedBox(height: 4),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: fill == null ? FontWeight.w400 : FontWeight.w600,
              color: fill == null ? AppColors.textSecondary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    ),
  );
}
