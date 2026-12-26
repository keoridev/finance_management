import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';

/// Writes down what the friends owe: their names and the part of each.
typedef DebtsOfFriends = void Function(List<String> names, double part);

/// Divides an expense between friends: writes down what they owe and copies a
/// message for them.
class SplitBillSheet extends StatefulWidget {
  final String title;
  final double amount;
  final DebtsOfFriends? onDebts;

  const SplitBillSheet({super.key, required this.title, required this.amount, this.onDebts});

  static Future<void> show(
    BuildContext context,
    String title,
    double amount, {
    DebtsOfFriends? onDebts,
  }) => SheetFrame.show<void>(
    context,
    title: 'Разделить счёт',
    child: SplitBillSheet(title: title, amount: amount, onDebts: onDebts),
  );

  /// The part of a friend, cut to tyiyn. What is left over is paid by the person.
  static double partOf(double amount, int people) =>
      ((amount * 100).round() ~/ people) / 100;

  static String message(String title, double amount, int people) {
    // The message is for others: tyiyn are written even when hidden in the app.
    String sum(double v) =>
        CurrencyFormatter.format(v, withDecimals: CurrencyFormatter.hasTyiyn(v));
    return '$title: ${sum(amount)} на $people ${plural(people, 'человека', 'человека', 'человек')}. '
        'С каждого по ${sum(partOf(amount, people))}.';
  }

  @override
  State<SplitBillSheet> createState() => _SplitBillSheetState();
}

class _SplitBillSheetState extends State<SplitBillSheet> {
  static const _most = 30;
  int _people = 2;
  bool _isCopied = false;
  final _names = TextEditingController();

  @override
  void dispose() {
    _names.dispose();
    super.dispose();
  }

  List<String> get _typed => [
    for (final name in _names.text.split(RegExp(r'[,;\n]')))
      if (name.trim().isNotEmpty) name.trim(),
  ];

  void _namesChanged(String _) {
    final needed = _typed.length + 1;
    setState(() {
      if (needed > _people && needed <= _most) _people = needed;
    });
  }

  void _saveDebts(double part) {
    final names = _typed;
    HapticFeedback.mediumImpact();
    widget.onDebts!([
      for (var i = 0; i < _people - 1; i++) i < names.length ? names[i] : 'Друг ${i + 1}',
    ], part);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Записано, что вам должны ${CurrencyFormatter.format(part * (_people - 1))}. Это в «Долгах» профиля.',
        ),
      ),
    );
  }

  void _set(int people) {
    HapticFeedback.selectionClick();
    setState(() {
      _people = people;
      _isCopied = false;
    });
  }

  Future<void> _copy() async {
    HapticFeedback.lightImpact();
    await Clipboard.setData(
      ClipboardData(text: SplitBillSheet.message(widget.title, widget.amount, _people)),
    );
    if (mounted) setState(() => _isCopied = true);
  }

  @override
  Widget build(BuildContext context) {
    final part = SplitBillSheet.partOf(widget.amount, _people);
    final own = widget.amount - part * (_people - 1);
    final copyLabel = _isCopied ? 'Скопировано, вставьте в чат' : 'Скопировать для друзей';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Сколько вас, вместе с вами',
                style: TextStyle(fontSize: 15, color: AppColors.textPrimary),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Меньше',
              onPressed: _people > 2 ? () => _set(_people - 1) : null,
              icon: const Icon(Icons.remove_rounded),
            ),
            SizedBox(
              width: 44,
              child: Text(
                '$_people',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Больше',
              onPressed: _people < _most ? () => _set(_people + 1) : null,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('С каждого', style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            CurrencyFormatter.format(part),
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        Text(
          'Ваша часть ${CurrencyFormatter.format(own)}, '
          'друзья вернут ${CurrencyFormatter.format(part * (_people - 1))}',
          style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
        ),
        if (widget.onDebts != null) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _names,
            textCapitalization: TextCapitalization.words,
            onChanged: _namesChanged,
            decoration: const InputDecoration(
              labelText: 'Имена друзей через запятую',
              hintText: 'Айбек, Гульнара',
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: part <= 0 ? null : () => _saveDebts(part),
            child: Text(_people == 2 ? 'Записать долг' : 'Записать долги'),
          ),
          TextButton(onPressed: _copy, child: Text(copyLabel)),
        ] else ...[
          const SizedBox(height: 20),
          ElevatedButton(onPressed: _copy, child: Text(copyLabel)),
        ],
      ],
    );
  }
}
