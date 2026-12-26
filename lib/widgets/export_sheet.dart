import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../services/excel_export.dart';
import '../services/file_sharing.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';

enum _Span { month, year, all }

/// The records as a table for Excel: which time, and where to put it.
class ExportSheet extends StatefulWidget {
  final FinanceController controller;
  final DateTime month;

  const ExportSheet({super.key, required this.controller, required this.month});

  static Future<void> show(BuildContext context, FinanceController controller, {DateTime? month}) =>
      SheetFrame.show<void>(
        context,
        title: tr('Выгрузить в Excel'),
        child: ExportSheet(controller: controller, month: month ?? DateTime.now()),
      );

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  _Span _span = _Span.month;
  bool _isBusy = false;
  String? _message;

  (DateTime?, DateTime?) get _time => switch (_span) {
    _Span.month => (DateTime(widget.month.year, widget.month.month), DateTime(widget.month.year, widget.month.month + 1)),
    _Span.year => (DateTime(widget.month.year), DateTime(widget.month.year + 1)),
    _Span.all => (null, null),
  };

  int get _count {
    final (from, end) = _time;
    return widget.controller.transactions
        .where((t) => (from == null || !t.date.isBefore(from)) && (end == null || t.date.isBefore(end)))
        .length;
  }

  Future<void> _run({required bool isSaved}) async {
    HapticFeedback.mediumImpact();
    setState(() {
      _isBusy = true;
      _message = null;
    });
    final (from, end) = _time;
    final bytes = ExcelExport.build(widget.controller, from: from, end: end);
    final name = ExcelExport.nameFor(from, end);
    final isDone = isSaved
        ? await FileSharing.save(bytes, name: name, type: ExcelExport.type)
        : await FileSharing.share(bytes, name: name, type: ExcelExport.type);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _message = switch (isDone) {
        true => isSaved ? tr('Сохранено: {0}', [name]) : null,
        false => tr('Не получилось. Попробуйте другой способ.'),
        null => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final month = AppDateFormatter.formatMonthYear(widget.month);
    final count = _count;
    final style = TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr('Таблица с операциями, итогами по месяцам и категориям и балансами счетов. '
              'Открывается в Excel и Google Таблицах.'),
          style: style,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: [
            for (final (span, label) in [
              (_Span.month, month[0].toUpperCase() + month.substring(1)),
              (_Span.year, '${widget.month.year}'),
              (_Span.all, tr('За всё время')),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _span == span,
                onSelected: (_) => setState(() {
                  _span = span;
                  _message = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          count == 0 ? tr('За это время операций нет.') : tr('Операций: {0}', [count]),
          style: style,
        ),
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: count == 0 || _isBusy ? null : () => _run(isSaved: false),
          child: Text(tr('Отправить')),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: count == 0 || _isBusy ? null : () => _run(isSaved: true),
          child: Text(tr('Сохранить на телефон')),
        ),
        if (_message case final message?) Text(message, textAlign: TextAlign.center, style: style),
        const SizedBox(height: 4),
        Text(
          tr('Файл не зашифрован: в нём видны все суммы.'),
          textAlign: TextAlign.center,
          style: style.copyWith(fontSize: 13),
        ),
      ],
    );
  }
}
