import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/account.dart';
import '../models/card_background.dart';
import '../services/attachment_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import 'account_card.dart';
import 'card_background_view.dart';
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
  late CardBackground _background = widget.account.background;

  /// Picked just now, not copied yet.
  String? _photo;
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

  Future<void> _pickPhoto() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        maxHeight: 1400,
        imageQuality: 85,
      );
      if (photo == null || !mounted) return;
      setState(() {
        _photo = photo.path;
        _background = CardBackground.photo;
      });
    } on PlatformException {
      messenger?.showSnackBar(SnackBar(content: Text(tr('Не удалось открыть галерею'))));
    }
  }

  void _choose(CardBackground background) {
    HapticFeedback.selectionClick();
    // A second tap on the photo takes another one.
    if (background == CardBackground.photo) {
      _pickPhoto();
    } else {
      setState(() => _background = background);
    }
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
      background: _background,
      photo: _photo,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 190,
        child: AccountCard(
          account: widget.account.copyWith(
            name: _name.text.trim(),
            lastDigits: _digits.text,
            color: _color,
            background: _background,
          ),
          photoPath: _photo,
        ),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _name,
        onChanged: (_) => setState(() {}),
        maxLength: 30,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: tr('Название'), counterText: ''),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _digits,
        onChanged: (_) => setState(() {}),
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
        decoration: InputDecoration(
          labelText: tr('Баланс'),
          suffixText: 'сом',
          helperText: widget.controller.isBalanceUnsure(widget.account.id)
              ? tr('Списаний больше, чем было на счёте. Впишите баланс из приложения банка.')
              : null,
          helperMaxLines: 3,
        ),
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
      const SizedBox(height: 18),
      Text(tr('Фон карты'), style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.45,
        children: [
          for (final background in CardBackground.values)
            if (background != CardBackground.photo || !kIsWeb) _buildChoice(background),
        ],
      ),
      const SizedBox(height: 6),
      Text(_background.title, style: TextStyle(fontSize: 14, color: AppColors.textPrimary)),
      if (_error case final error?) ...[
        const SizedBox(height: 12),
        Text(error, style: TextStyle(fontSize: 14, color: AppColors.expense)),
      ],
      const SizedBox(height: 18),
      ElevatedButton(onPressed: _save, child: Text(tr('Сохранить'))),
    ],
  );

  Widget _buildChoice(CardBackground background) {
    final photo = _photo ?? AttachmentService.pathOf(widget.account.photoId);
    final isAdding = background == CardBackground.photo && photo == null;
    return Semantics(
      button: true,
      selected: background == _background,
      label: background.title,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _choose(background),
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: background == _background ? Border.all(color: AppColors.textPrimary, width: 3) : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: isAdding
                ? ColoredBox(
                    color: AppColors.surface,
                    child: Icon(Icons.add_photo_alternate_outlined, color: AppColors.textSecondary),
                  )
                : CardBackgroundView(background: background, color: _color, photoPath: photo),
          ),
        ),
      ),
    );
  }
}
