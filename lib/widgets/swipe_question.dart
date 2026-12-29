import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/transaction.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';

/// Asks before a swipe archives or repeats an operation, unless the person has
/// turned the question off here or in the settings.
class SwipeQuestion extends StatefulWidget {
  final Transaction transaction;
  final bool isDelete;

  const SwipeQuestion({super.key, required this.transaction, required this.isDelete});

  /// Whether to go on.
  static Future<bool> ask(BuildContext context, Transaction transaction, {required bool isDelete}) async {
    if (!AppearanceSettings.instance.asksOnSwipe) return true;
    HapticFeedback.selectionClick();
    final isSure = await SheetFrame.show<bool>(
      context,
      title: isDelete ? tr('Удалить операцию?') : tr('Повторить операцию?'),
      child: SwipeQuestion(transaction: transaction, isDelete: isDelete),
    );
    return isSure ?? false;
  }

  @override
  State<SwipeQuestion> createState() => _SwipeQuestionState();
}

class _SwipeQuestionState extends State<SwipeQuestion> {
  bool _isLast = false;

  void _goOn() {
    if (_isLast) AppearanceSettings.instance.setAsksOnSwipe(false);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.transaction;
    final quiet = TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(tx.title),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              CurrencyFormatter.shown(tx.amount),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          widget.isDelete
              ? tr('Она уйдёт в архив, оттуда её можно вернуть.')
              : tr('Запишется ещё одна такая же, с сегодняшней датой.'),
          style: quiet,
        ),
        const SizedBox(height: 8),
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            value: _isLast,
            onChanged: (value) => setState(() => _isLast = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            activeColor: AppColors.primary,
            checkColor: AppColors.onHoney,
            title: Text(
              tr('Больше не спрашивать'),
              style: TextStyle(fontSize: 15, color: AppColors.textPrimary),
            ),
            subtitle: _isLast ? Text(tr('Включить вопрос снова можно в настройках, в «Помощниках»'), style: quiet) : null,
          ),
        ),
        const SizedBox(height: 10),
        ElevatedButton(
          onPressed: _goOn,
          style: widget.isDelete
              ? ElevatedButton.styleFrom(backgroundColor: AppColors.expense, foregroundColor: AppColors.onTone)
              : null,
          child: Text(widget.isDelete ? tr('Удалить') : tr('Повторить')),
        ),
        const SizedBox(height: 4),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('Отмена'))),
      ],
    );
  }
}
