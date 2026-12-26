import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/debt.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

double? _sumIn(TextEditingController field) {
  final value = double.tryParse(field.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
  return value != null && value.isFinite && value > 0 ? value : null;
}

String _plain(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

final _sumOnly = FilteringTextInputFormatter.allow(RegExp(r'^\d+[.,]?\d{0,2}'));

Widget _label(String text) => Padding(
  padding: const EdgeInsets.only(top: 16, bottom: 2),
  child: Text(text, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
);

/// The account the money went from or came to. Null when it is written down
/// already, by the bank for example.
class _AccountChoice extends StatelessWidget {
  final FinanceController controller;
  final String? selected;
  final ValueChanged<String?> onSelected;

  const _AccountChoice({required this.controller, required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final (id, name) in [(null, tr('Уже записано')), for (final a in controller.accounts) (a.id, a.name)])
          ChoiceChip(
            label: Text(name),
            selected: selected == id,
            onSelected: (_) => onSelected(id),
          ),
      ],
    ),
  );
}

/// A new debt, or the correction of an old one.
class AddDebtSheet extends StatefulWidget {
  final FinanceController controller;
  final Debt? debt;

  const AddDebtSheet({super.key, required this.controller, this.debt});

  static Future<void> show(BuildContext context, FinanceController controller, {Debt? debt}) =>
      SheetFrame.show<void>(
        context,
        title: debt == null ? tr('Новый долг') : tr('Изменить долг'),
        child: AddDebtSheet(controller: controller, debt: debt),
      );

  @override
  State<AddDebtSheet> createState() => _AddDebtSheetState();
}

class _AddDebtSheetState extends State<AddDebtSheet> {
  late final _person = TextEditingController(text: widget.debt?.person);
  late final _amount = TextEditingController(
    text: widget.debt == null ? '' : _plain(widget.debt!.amount),
  );
  late final _note = TextEditingController(text: widget.debt?.note);
  late bool _isMine = widget.debt?.isMine ?? false;
  late DateTime? _due = widget.debt?.due;
  String? _accountId;

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due != null && _due!.isAfter(now) ? _due! : now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) _setDue(picked);
  }

  void _setDue(DateTime? due) {
    HapticFeedback.selectionClick();
    setState(() => _due = due);
    // The reminder needs it.
    if (due != null) WidgetLaunchService.requestNotificationPermission();
  }

  void _save() {
    final amount = _sumIn(_amount)!;
    HapticFeedback.mediumImpact();
    final debt = widget.debt;
    if (debt == null) {
      widget.controller.addDebt(
        person: _person.text,
        amount: amount,
        isMine: _isMine,
        due: _due,
        note: _note.text,
        accountId: _accountId,
      );
    } else {
      widget.controller.debts.update(
        debt.copyWith(
          person: _person.text.trim(),
          amount: amount,
          due: () => _due,
          note: _note.text.trim(),
        ),
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final week = DateTime(now.year, now.month, now.day + 7);
    final month = DateTime(now.year, now.month + 1, now.day);
    final due = _due;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.debt == null)
          Wrap(
            spacing: 8,
            children: [
              for (final (isMine, label) in [(false, tr('Мне должны')), (true, tr('Мой долг'))])
                ChoiceChip(
                  label: Text(label),
                  selected: _isMine == isMine,
                  onSelected: (_) => setState(() => _isMine = isMine),
                ),
            ],
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_sumOnly],
          onChanged: (_) => setState(() {}),
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          decoration: InputDecoration(hintText: tr('Сумма'), suffixText: 'сом'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _person,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: _isMine ? tr('Кому, как в переводах банка') : tr('Кто, как в переводах банка'),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: tr('За что, если нужно')),
        ),
        _label(tr('Вернуть')),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(label: Text(tr('Без срока')), selected: due == null, onSelected: (_) => _setDue(null)),
            ChoiceChip(label: Text(tr('Через неделю')), selected: due == week, onSelected: (_) => _setDue(week)),
            ChoiceChip(label: Text(tr('Через месяц')), selected: due == month, onSelected: (_) => _setDue(month)),
            ChoiceChip(
              label: Text(
                due == null || due == week || due == month ? tr('Другой день') : AppDateFormatter.formatDay(due),
              ),
              selected: due != null && due != week && due != month,
              onSelected: (_) => _pickDue(),
            ),
          ],
        ),
        if (widget.debt == null) ...[
          _label(_isMine ? tr('На какой счёт пришли деньги') : tr('С какого счёта ушли деньги')),
          _AccountChoice(
            controller: widget.controller,
            selected: _accountId,
            onSelected: (id) => setState(() => _accountId = id),
          ),
        ],
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: _sumIn(_amount) == null || _person.text.trim().isEmpty ? null : _save,
          child: Text(widget.debt == null ? tr('Записать') : tr('Сохранить')),
        ),
      ],
    );
  }
}

/// A debt: what is left, what came back, and what to do with it.
class DebtSheet extends StatefulWidget {
  final FinanceController controller;
  final int debtId;

  const DebtSheet({super.key, required this.controller, required this.debtId});

  static Future<void> show(BuildContext context, FinanceController controller, int debtId) =>
      SheetFrame.show<void>(
        context,
        title: controller.debts.byId(debtId)!.person,
        child: DebtSheet(controller: controller, debtId: debtId),
      );

  /// For the chat with the person who owes.
  static String reminder(Debt debt) {
    final sum = CurrencyFormatter.format(debt.left, withDecimals: CurrencyFormatter.hasTyiyn(debt.left));
    final due = debt.due;
    return [
      tr('Привет! Напоминаю про {0}', [sum]),
      if (debt.note.isNotEmpty) ' (${debt.note})',
      if (due != null) tr(', договаривались до {0}', [AppDateFormatter.formatDayMonth(due)]),
      '.',
    ].join();
  }

  @override
  State<DebtSheet> createState() => _DebtSheetState();
}

class _DebtSheetState extends State<DebtSheet> {
  late final _amount = TextEditingController(text: _plain(_debt!.left));
  String? _accountId;
  bool _isPaying = false;
  bool _isCopied = false;

  Debt? get _debt => widget.controller.debts.byId(widget.debtId);

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _pay(Debt debt) {
    HapticFeedback.mediumImpact();
    widget.controller.payDebt(debt, _sumIn(_amount)!, accountId: _accountId);
    Navigator.of(context).pop();
  }

  void _remove(Debt debt) {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    widget.controller.debts.remove(debt.id);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(tr('Долг удалён: {0}', [debt.person])),
        action: SnackBarAction(label: tr('Вернуть'), onPressed: () => widget.controller.debts.restore(debt)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final debt = _debt;
    if (debt == null) return const SizedBox.shrink();
    final sum = _sumIn(_amount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          !debt.isOpen
              ? tr('Долг закрыт')
              : debt.isMine
              ? tr('Осталось вернуть')
              : tr('Вам осталось получить'),
          style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
        ),
        Text(
          CurrencyFormatter.format(debt.isOpen ? debt.left : debt.amount),
          style: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            color: AppColors.textPrimary,
          ),
        ),
        if (debt.note.isNotEmpty)
          Text(debt.note, style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary)),
        const SizedBox(height: 10),
        _line(tr('Записан'), AppDateFormatter.formatFullDate(debt.date), CurrencyFormatter.format(debt.amount)),
        for (final p in debt.payments)
          _line(
            p.transactionId == null ? tr('Возврат') : tr('Возврат, есть в операциях'),
            AppDateFormatter.formatFullDate(p.date),
            '- ${CurrencyFormatter.format(p.amount)}',
          ),
        if (debt.isOpen && _isPaying) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_sumOnly],
            onChanged: (_) => setState(() {}),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            decoration: InputDecoration(
              suffixText: 'сом',
              errorText: sum != null && sum > debt.left + 0.005
                  ? tr('Больше, чем осталось: {0}', [CurrencyFormatter.format(debt.left)])
                  : null,
            ),
          ),
          _label(debt.isMine ? tr('С какого счёта') : tr('На какой счёт')),
          _AccountChoice(
            controller: widget.controller,
            selected: _accountId,
            onSelected: (id) => setState(() => _accountId = id),
          ),
        ],
        const SizedBox(height: 18),
        if (debt.isOpen)
          ElevatedButton(
            onPressed: !_isPaying
                ? () => setState(() => _isPaying = true)
                : sum == null || sum > debt.left + 0.005
                ? null
                : () => _pay(debt),
            child: Text(
              _isPaying
                  ? tr('Записать возврат')
                  : debt.isMine
                  ? tr('Деньги возвращены')
                  : tr('Деньги вернули'),
            ),
          ),
        if (debt.isOpen && !debt.isMine && !_isPaying)
          TextButton(
            onPressed: () async {
              HapticFeedback.lightImpact();
              await Clipboard.setData(ClipboardData(text: DebtSheet.reminder(debt)));
              if (mounted) setState(() => _isCopied = true);
            },
            child: Text(_isCopied ? tr('Скопировано, вставьте в чат') : tr('Скопировать напоминание')),
          ),
        if (!_isPaying)
          Row(
            children: [
              if (debt.isOpen)
                Expanded(
                  child: TextButton(
                    onPressed: () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      AddDebtSheet.show(navigator.context, widget.controller, debt: debt);
                    },
                    child: Text(tr('Изменить')),
                  ),
                ),
              Expanded(
                child: TextButton(
                  onPressed: () => _remove(debt),
                  style: TextButton.styleFrom(foregroundColor: AppColors.expense),
                  child: Text(tr('Удалить')),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _line(String label, String date, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 15, color: AppColors.textPrimary)),
              Text(date, style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
      ],
    ),
  );
}
