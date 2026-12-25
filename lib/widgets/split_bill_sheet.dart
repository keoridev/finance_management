import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';

/// Divides an expense between friends and copies a message for them.
class SplitBillSheet extends StatefulWidget {
  final String title;
  final double amount;

  const SplitBillSheet({super.key, required this.title, required this.amount});

  static Future<void> show(BuildContext context, String title, double amount) =>
      SheetFrame.show<void>(
        context,
        title: 'Разделить счёт',
        child: SplitBillSheet(title: title, amount: amount),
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
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: _copy,
          child: Text(_isCopied ? 'Скопировано, вставьте в чат' : 'Скопировать для друзей'),
        ),
      ],
    );
  }
}
