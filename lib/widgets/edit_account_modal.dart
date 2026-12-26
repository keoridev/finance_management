import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/account.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

/// Changes the name, the colour, the card number and the balance of an account.
class EditAccountForm extends StatefulWidget {
  final FinanceController controller;
  final Account account;

  const EditAccountForm({super.key, required this.controller, required this.account});

  static Future<void> show(BuildContext context, FinanceController controller, Account account) =>
      SheetFrame.show<void>(
        context,
        title: tr('Счёт'),
        child: EditAccountForm(controller: controller, account: account),
      );

  @override
  State<EditAccountForm> createState() => _EditAccountFormState();
}

class _EditAccountFormState extends State<EditAccountForm> {
  static final List<Color> _colors = [
    AppColors.catTransport,
    AppColors.catGroceries,
    AppColors.catShopping,
    AppColors.catRestaurants,
    AppColors.catHousing,
    AppColors.catHealth,
    AppColors.catEntertainment,
    AppColors.catOther,
  ];

  late final _name = TextEditingController(text: widget.account.name);
  late final _digits = TextEditingController(text: widget.account.lastDigits ?? '');
  late final _balance = TextEditingController(text: _plain(widget.account.balance));
  late Color _color = widget.account.color;
  String? _error;

  static String _plain(double value) =>
      value == value.truncateToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

  @override
  void dispose() {
    _name.dispose();
    _digits.dispose();
    _balance.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final digits = _digits.text.trim();
    final balance = double.tryParse(_balance.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
    final error = name.isEmpty
        ? tr('Впишите название')
        : digits.isNotEmpty && digits.length != 4
        ? tr('Нужны последние 4 цифры карты')
        : balance == null
        ? tr('Впишите сумму числом')
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    HapticFeedback.selectionClick();
    widget.controller.editAccount(
      widget.account.id,
      name: name,
      lastDigits: digits,
      // An untouched field must not undo a balance read meanwhile.
      balance: _balance.text == _plain(widget.account.balance) ? null : balance,
      color: _color,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _name,
        maxLength: 30,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: tr('Название'), counterText: ''),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _digits,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: InputDecoration(labelText: tr('Последние 4 цифры карты, если есть')),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _balance,
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: InputDecoration(labelText: tr('Баланс'), suffixText: 'сом'),
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final color in {..._colors, widget.account.color})
            Semantics(
              button: true,
              selected: color == _color,
              label: tr('Цвет счёта'),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _color = color),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: color == _color
                      ? const Icon(Icons.check_rounded, color: AppColors.onHoney)
                      : null,
                ),
              ),
            ),
        ],
      ),
      if (_error case final error?) ...[
        const SizedBox(height: 12),
        Text(error, style: TextStyle(fontSize: 14, color: AppColors.expense)),
      ],
      const SizedBox(height: 18),
      ElevatedButton(onPressed: _save, child: Text(tr('Сохранить'))),
    ],
  );
}
