import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../models/bank.dart';
import '../models/transaction_type.dart';
import '../services/mbank_parser_service.dart';
import '../utils/sound_player.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';
import 'transaction_success_overlay.dart';
import '../l10n/tr.dart';

/// What was found in a shared receipt or screenshot, to check before writing
/// it down. Nothing is recorded without the person.
class SharedReadingSheet extends StatefulWidget {
  final FinanceController controller;

  /// The map made by ShareReading.kt.
  final Map<String, dynamic> reading;

  const SharedReadingSheet({super.key, required this.controller, required this.reading});

  static Future<void> show(
    BuildContext context,
    FinanceController controller,
    Map<String, dynamic> reading,
  ) => SheetFrame.show<void>(
    context,
    title: tr('Что нашлось'),
    child: SharedReadingSheet(controller: controller, reading: reading),
  );

  @override
  State<SharedReadingSheet> createState() => _SharedReadingSheetState();
}

class _SharedReadingSheetState extends State<SharedReadingSheet> {
  late final String _text = widget.reading['text'] as String? ?? '';
  late final Bank? _bank = Bank.of(_text);
  late final double? _found = (widget.reading['amount'] as num?)?.toDouble();
  late final _amount = TextEditingController(text: _found == null ? '' : _plain(_found));
  late bool _isIncome = widget.reading['isIncome'] == true;
  late String _accountId = _guessAccount();
  String? _categoryId;

  static String _plain(double value) =>
      value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

  double? get _entered {
    final value = double.tryParse(_amount.text.replaceAll(' ', '').replaceAll(',', '.'));
    return value != null && value > 0 ? value : null;
  }

  TransactionType get _type => _isIncome ? TransactionType.income : TransactionType.expense;

  /// The same naming of the shop and category as for a payment read elsewhere.
  ParsedMBankNotification? get _parsed => MBankParserService.fromEvent({
    'source': 'share',
    'body': _text,
    'amount': _entered ?? 1.0,
    'isIncome': _isIncome,
    'merchant': widget.reading['merchant'],
    'bank': _bank?.name,
  });

  String _guessAccount() {
    final accounts = widget.controller.accounts;
    final digits = widget.reading['cardDigits'] as String?;
    Account? match;
    for (final a in accounts) {
      if (digits != null && a.lastDigits == digits) return a.id;
      if (_bank != null && Bank.of(a.bankName) == _bank) match ??= a;
    }
    return match?.id ?? widget.controller.selectedAccountId ?? accounts.first.id;
  }

  List<Map> get _balances => [
    for (final b in widget.reading['balances'] as List? ?? const []) b as Map,
  ];

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_text.trim().isEmpty) {
      return _note(
        tr('На картинке не нашлось текста. Пришлите чек или скриншот целиком, без обрезки и размытия.'),
      );
    }
    if (widget.reading['isBalance'] == true) return _buildBalances();
    return _buildPayment();
  }

  Widget _note(String text) => Text(
    text,
    style: TextStyle(fontSize: 15, height: 1.4, color: AppColors.textSecondary),
  );

  Widget _accountChips() => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final a in widget.controller.accounts)
        ChoiceChip(
          label: Text(a.name),
          selected: _accountId == a.id,
          onSelected: (_) => setState(() => _accountId = a.id),
        ),
    ],
  );

  Widget _buildBalances() {
    final balances = _balances;
    final balance = (balances.first['balance'] as num).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _note(tr('Это баланс, а не покупка. К какому счёту он относится?')),
        const SizedBox(height: 12),
        Text(
          CurrencyFormatter.format(balance),
          style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 12),
        _accountChips(),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: () {
            HapticFeedback.mediumImpact();
            widget.controller.updateAccountBalance(_accountId, balance);
            Navigator.of(context).pop();
          },
          child: Text(tr('Обновить баланс')),
        ),
      ],
    );
  }

  Widget _buildPayment() {
    final parsed = _parsed;
    final type = _type;
    final categories = widget.controller.categories.where((c) => c.type == type).toList();
    final guessed = _categoryId ?? parsed?.categoryId;
    final categoryId = categories.any((c) => c.id == guessed) ? guessed! : categories.first.id;
    // Russian, because debts are matched by it; translated when shown.
    final title = parsed?.title ?? (_isIncome ? 'Поступление' : 'Платёж');
    final isWithdrawal = parsed?.type == TransactionType.transfer;
    final entered = _entered;
    final candidates = [
      for (final c in widget.reading['candidates'] as List? ?? const []) (c as num).toDouble(),
    ];
    final currency = widget.reading['currency'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          decoration: InputDecoration(hintText: tr('Сумма'), suffixText: 'сом'),
        ),
        if (_found == null && candidates.isNotEmpty) ...[
          const SizedBox(height: 10),
          _note(tr('Не уверен, какая сумма верная. Выберите:')),
          Wrap(
            spacing: 8,
            children: [
              for (final c in candidates)
                ActionChip(
                  label: Text(_plain(c)),
                  onPressed: () => setState(() => _amount.text = _plain(c)),
                ),
            ],
          ),
        ],
        if (currency != null && currency != 'KGS') ...[
          const SizedBox(height: 8),
          _note(tr('В чеке сумма в {0}. Впишите, сколько списалось в сомах.', [currency])),
        ],
        if (entered != null && widget.controller.looksRecorded(entered, type)) ...[
          const SizedBox(height: 10),
          Text(
            tr('Такая сумма уже записана за последние сутки. Проверьте, не тот ли это платёж.'),
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.expense),
          ),
        ],
        const SizedBox(height: 14),
        Text(tr(title), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final (income, label) in [(false, tr('Расход')), (true, tr('Доход'))])
              ChoiceChip(
                label: Text(label),
                selected: _isIncome == income,
                onSelected: (_) => setState(() {
                  _isIncome = income;
                  _categoryId = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (isWithdrawal)
          _note(tr('Деньги перейдут в «Наличные» и не посчитаются тратой.'))
        else ...[
        _note(tr('Категория')),
        Wrap(
          spacing: 8,
          children: [
            for (final c in categories)
              ChoiceChip(
                label: Text(c.name),
                selected: c.id == categoryId,
                onSelected: (_) => setState(() => _categoryId = c.id),
              ),
          ],
        ),
        ],
        const SizedBox(height: 10),
        _note(tr('Счёт')),
        _accountChips(),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: entered == null ? null : () => _save(title, entered, categoryId),
          child: Text(
            isWithdrawal
                ? tr('Записать')
                : _isIncome
                ? tr('Записать доход')
                : tr('Записать расход'),
          ),
        ),
      ],
    );
  }

  void _save(String title, double amount, String categoryId) {
    final account = widget.controller.getAccountById(_accountId);
    final isIncome = _isIncome;
    SoundPlayer.playAtmSound();
    final id = FinanceController.newTransactionId();
    if (_parsed?.type == TransactionType.transfer) {
      widget.controller.withdrawCash(id: id, amount: amount, date: DateTime.now(), accountId: _accountId);
    } else {
      widget.controller.addTransaction(
      id: id,
      title: title,
      amount: amount,
      date: DateTime.now(),
      type: _type,
      categoryId: categoryId,
      accountId: _accountId,
    );
    }
    widget.controller.noteImported(
      widget.controller.transactions.firstWhere((t) => t.id == id),
    );
    TransactionSuccessOverlay.show(
      context,
      title: title,
      amount: amount,
      bankName: account?.bankName,
      isIncome: isIncome,
      isTransfer: _parsed?.type == TransactionType.transfer,
      category: widget.controller.getCategoryById(categoryId),
    );
    Navigator.of(context).pop();
  }
}
