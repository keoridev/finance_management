import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/envelope.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../state/envelope_book.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';

/// Divides the salary into envelopes, adds more money to them or moves it from
/// one to another.
class SplitSalarySheet extends StatefulWidget {
  final FinanceController controller;

  /// Null when the envelopes are changed or money is divided without a salary.
  final NewSalary? salary;

  const SplitSalarySheet({super.key, required this.controller, this.salary});

  static Future<void> show(BuildContext context, FinanceController controller, {NewSalary? salary}) =>
      SheetFrame.show<void>(
        context,
        title: salary == null
            ? (controller.envelopes.plan == null ? tr('Разложить деньги') : tr('Изменить конверты'))
            : (controller.envelopes.isMore(salary.date) ? tr('Добавить в конверты') : tr('Разложить зарплату')),
        child: SplitSalarySheet(controller: controller, salary: salary),
      );

  @override
  State<SplitSalarySheet> createState() => _SplitSalarySheetState();
}

class _SplitSalarySheetState extends State<SplitSalarySheet> {
  static final _sumOnly = FilteringTextInputFormatter.allow(RegExp(r'^\d+[.,]?\d{0,2}'));

  late final EnvelopePlan? _plan = widget.controller.envelopes.plan;
  late final bool _isMore = switch (widget.salary) {
    final salary? => widget.controller.envelopes.isMore(salary.date),
    null => false,
  };
  late final bool _isChange = widget.salary == null && _plan != null;

  /// Money divided by hand: nobody knows how much.
  late final TextEditingController? _own = widget.salary == null && _plan == null
      ? TextEditingController(text: _plain(widget.controller.widgetAllowance.balance))
      : null;

  final Map<String, TextEditingController> _amounts = {};
  final Map<String, String?> _hints = {};
  bool _isChoosing = false;

  double get _total => switch (_own) {
    final own? => _sum(own),
    null => widget.salary?.amount ?? _plan!.total,
  };

  double get _left => _total - _amounts.values.fold(0.0, (sum, field) => sum + _sum(field));

  static double _sum(TextEditingController field) => double.tryParse(field.text.replaceAll(',', '.')) ?? 0;

  static String _plain(double value) => value <= 0
      ? ''
      : value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    final before = {for (final e in _plan?.envelopes ?? const <Envelope>[]) e.id: e.amount};
    final states = {for (final s in widget.controller.envelopeStates) s.id: s};
    var left = _total;
    for (final id in {...Envelope.usualIds, ...before.keys}) {
      final known = before[id];
      final usual = widget.controller.usualFor(id);
      double amount;
      if (_isMore) {
        amount = 0;
        _hints[id] = known == null ? null : tr('Сейчас {0}', [CurrencyFormatter.shown(states[id]!.left)]);
      } else if (_isChange) {
        amount = known ?? 0;
        _hints[id] = known == null
            ? null
            : id == Envelope.savingsId
            ? tr('Отложено {0}', [CurrencyFormatter.shown(states[id]!.spent)])
            : tr('Потрачено {0}', [CurrencyFormatter.shown(states[id]!.spent)]);
      } else {
        amount = known ?? usual ?? (id == Envelope.savingsId ? (_total / 1000).floorToDouble() * 100 : 0);
        _hints[id] = known != null
            ? tr('Как в прошлый раз')
            : usual != null
            ? tr('Обычно за месяц {0}', [CurrencyFormatter.shown(usual)])
            : id == Envelope.savingsId
            ? tr('Десятая часть')
            : null;
        if (amount > left) amount = left;
      }
      left -= amount;
      _amounts[id] = TextEditingController(text: _plain(amount));
    }
  }

  @override
  void dispose() {
    _own?.dispose();
    for (final field in _amounts.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _save() {
    HapticFeedback.mediumImpact();
    final book = widget.controller.envelopes;
    final amounts = {for (final MapEntry(:key, :value) in _amounts.entries) key: _sum(value)};
    if (_isChange) {
      book.change(amounts);
    } else if (_isMore) {
      book.add(total: _total, amounts: amounts, salaries: widget.salary!.ids);
    } else {
      book.divide(
        total: _total,
        from: widget.salary?.date ?? DateTime.now(),
        amounts: amounts,
        salaries: widget.salary?.ids ?? const {},
      );
    }
    Navigator.of(context).pop();
  }

  void _remove() {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    final undo = widget.controller.envelopes.remove();
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(tr('Конверты убраны, операции на месте')),
          action: SnackBarAction(label: tr('Вернуть'), onPressed: undo),
        ),
      );
  }

  Color _colorOf(String id) => Envelope.colorOf(id, widget.controller.getCategoryById(Envelope.faceOf(id)));

  @override
  Widget build(BuildContext context) {
    final left = _left;
    final isTooMuch = left < -0.005;
    final quiet = TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_own case final own?)
          TextField(
            controller: own,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_sumOnly],
            onChanged: (_) => setState(() {}),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
            decoration: InputDecoration(labelText: tr('Сколько разложить'), suffixText: 'сом'),
          )
        else
          Text(
            CurrencyFormatter.shown(_total),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              color: AppColors.textPrimary,
            ),
          ),
        const SizedBox(height: 12),
        _buildBand(),
        const SizedBox(height: 10),
        for (final id in _amounts.keys) _buildRow(id),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              _dot(AppColors.surfaceElevated),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tr('Остальное'),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
              ),
              Text(
                CurrencyFormatter.shown(isTooMuch ? 0 : left),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
              // Stands under the figures of the fields.
              const SizedBox(width: 12),
            ],
          ),
        ),
        if (isTooMuch)
          Text(
            tr('Это на {0} больше, чем есть. Уменьшите один из конвертов.', [CurrencyFormatter.shown(-left)]),
            style: quiet.copyWith(color: AppColors.expense),
          )
        else
          Text(tr('Деньги остаются на карте. Конверт только считает, сколько из него уже потрачено.'), style: quiet),
        if (_isChoosing)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final c in _others)
                  ActionChip(
                    avatar: Icon(c.icon, size: 18, color: AppColors.textPrimary),
                    label: Text(c.name),
                    onPressed: () => setState(() {
                      final usual = _isMore || _isChange ? null : widget.controller.usualFor(c.id);
                      _hints[c.id] = usual == null
                          ? null
                          : tr('Обычно за месяц {0}', [CurrencyFormatter.shown(usual)]);
                      _amounts[c.id] = TextEditingController(
                        text: _plain(usual == null || usual > _left ? 0 : usual),
                      );
                      _isChoosing = false;
                    }),
                  ),
              ],
            ),
          )
        else if (_others.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _isChoosing = true),
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              child: Text(tr('Ещё конверт')),
            ),
          ),
        const SizedBox(height: 10),
        ElevatedButton(
          onPressed: isTooMuch || _total <= 0 ? null : _save,
          child: Text(_isChange ? tr('Сохранить') : _isMore ? tr('Добавить') : tr('Разложить')),
        ),
        if (_isChange)
          TextButton(
            onPressed: _remove,
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: Text(tr('Убрать конверты')),
          ),
      ],
    );
  }

  /// The categories that no envelope has taken yet.
  Iterable<TransactionCategory> get _others {
    final taken = {for (final id in _amounts.keys) ...Envelope.categoriesOf(id)};
    return widget.controller.categories.where(
      (c) => c.type == TransactionType.expense && c.id != 'cat_other_expense' && !taken.contains(c.id),
    );
  }

  /// The salary cut into pieces, the grey one is the rest.
  Widget _buildBand() => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 14,
        child: Row(
          spacing: 2,
          children: [
            for (final MapEntry(:key, :value) in _amounts.entries)
              if (_sum(value) > 0)
                Expanded(
                  flex: (_sum(value) * 100).round(),
                  child: ColoredBox(color: _colorOf(key), child: const SizedBox.expand()),
                ),
            if (_left > 0)
              Expanded(
                flex: (_left * 100).round(),
                child: ColoredBox(color: AppColors.surfaceElevated, child: const SizedBox.expand()),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _dot(Color color) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
  );

  Widget _buildRow(String id) {
    final title = Envelope.titleOf(id, widget.controller.getCategoryById(id));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          _dot(_colorOf(id)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
                if (_hints[id] case final hint?)
                  Text(hint, style: TextStyle(fontSize: 13, height: 1.3, color: AppColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 136,
            child: Semantics(
              label: title,
              child: TextField(
                controller: _amounts[id],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_sumOnly],
                textAlign: TextAlign.end,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                decoration: const InputDecoration(
                  hintText: '0',
                  suffixText: 'сом',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
