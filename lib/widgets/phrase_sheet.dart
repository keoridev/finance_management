import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/transaction_type.dart';
import '../services/merchant_memory_service.dart';
import '../services/phrase_parser.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

/// Looks like a field on the home screen and opens [PhraseSheet].
class PhraseField extends StatelessWidget {
  final FinanceController controller;

  const PhraseField({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          HapticFeedback.lightImpact();
          PhraseSheet.show(context, controller);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('Напишите: такси 200'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
                ),
              ),
              Icon(Icons.edit_note_rounded, size: 24, color: AppColors.accentText),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Writes down what is told in words. What was understood is shown at once.
class PhraseSheet extends StatefulWidget {
  final FinanceController controller;

  const PhraseSheet({super.key, required this.controller});

  static Future<void> show(BuildContext context, FinanceController controller) => SheetFrame.show<void>(
    context,
    title: tr('Записать фразой'),
    child: PhraseSheet(controller: controller),
  );

  @override
  State<PhraseSheet> createState() => _PhraseSheetState();
}

class _PhraseSheetState extends State<PhraseSheet> {
  final _text = TextEditingController();
  List<PhraseEntry> _entries = [];

  /// What the person has corrected, by the title of the entry.
  final Map<String, String> _categories = {};
  int? _choosing;
  String? _problem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _read(String text) => setState(() {
    _entries = PhraseParser.parse(text, accounts: widget.controller.accounts, now: DateTime.now());
    _choosing = null;
    _problem = null;
  });

  Future<void> _listen() async {
    HapticFeedback.lightImpact();
    try {
      final heard = await WidgetLaunchService.listen();
      if (heard == null || !mounted) return;
      // The second phrase is added to the first.
      final before = _text.text.trim();
      _text.text = before.isEmpty ? heard : '$before, $heard';
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
      _read(_text.text);
    } catch (_) {
      if (mounted) {
        setState(() => _problem = tr('На телефоне нет распознавания речи. Попробуйте микрофон на клавиатуре.'));
      }
    }
  }

  String _categoryOf(PhraseEntry e) => _categories[e.title] ?? e.categoryId;

  String _accountOf(PhraseEntry e) => e.accountId ?? widget.controller.accounts.first.id;

  void _save() {
    if (_entries.isEmpty) return;
    HapticFeedback.mediumImpact();
    final controller = widget.controller;
    final ids = <String>[];
    for (final e in _entries) {
      final id = FinanceController.newTransactionId();
      ids.add(id);
      if (e.isWithdrawal) {
        controller.withdrawCash(id: id, amount: e.amount, date: e.date, accountId: _accountOf(e));
        continue;
      }
      controller.addTransaction(
        id: id,
        title: e.title,
        amount: e.amount,
        date: e.date,
        type: e.type,
        categoryId: _categoryOf(e),
        accountId: _accountOf(e),
      );
      if (_categories[e.title] case final chosen?) {
        MerchantMemoryService.learnMerchant(e.title, chosen, isIncome: e.isIncome);
      }
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        content: Text(
          _entries.length == 1
              ? tr('Записано: {0}, {1}', [tr(_entries.single.title), CurrencyFormatter.format(_entries.single.amount)])
              : tr('Записано операций: {0}', [_entries.length]),
        ),
        action: SnackBarAction(label: tr('Отменить'), onPressed: () => ids.forEach(controller.deleteTransaction)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canListen = defaultTargetPlatform == TargetPlatform.android;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _text,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.sentences,
          onChanged: _read,
          onSubmitted: (_) => _save(),
          style: TextStyle(fontSize: 18, color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: tr('такси 200'),
            suffixIcon: canListen
                ? IconButton(
                    tooltip: tr('Сказать'),
                    onPressed: _listen,
                    icon: Icon(Icons.mic_none_rounded, color: AppColors.accentText),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),
        if (_problem != null)
          Text(_problem!, style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.expense))
        else if (_entries.isEmpty)
          Text(
            _text.text.trim().isEmpty
                ? tr('Можно сразу несколько: «обед 350, вчера хлеб 35». '
                      'Можно назвать счёт: «кофе 150 с MBank». Доход: «зарплата 45000» или «+500 от Айбека».'
                      '{0}', [canListen ? '' : tr(' Чтобы сказать вслух, нажмите микрофон на клавиатуре.')])
                : tr('Не хватает суммы'),
            style: TextStyle(fontSize: 14, height: 1.45, color: AppColors.textSecondary),
          ),
        for (final (index, e) in _entries.indexed) _entry(index, e),
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: _entries.isEmpty ? null : _save,
          child: Text(_entries.length < 2 ? tr('Записать') : tr('Записать все')),
        ),
      ],
    );
  }

  Widget _entry(int index, PhraseEntry e) {
    final controller = widget.controller;
    final category = controller.getCategoryById(_categoryOf(e));
    final now = DateTime.now();
    final isToday = DateTime(e.date.year, e.date.month, e.date.day) == DateTime(now.year, now.month, now.day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Icon(category?.icon ?? Icons.receipt_long_outlined, size: 22, color: AppColors.textSecondary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(e.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                    Text(
                      [
                        e.isWithdrawal
                            ? tr('{0}, теперь в наличных', [controller.getAccountById(_accountOf(e))?.name ?? ''])
                            : controller.getAccountById(_accountOf(e))?.name ?? '',
                        if (!isToday) AppDateFormatter.formatDayMonth(e.date),
                      ].join(', '),
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${e.isWithdrawal ? '' : e.isIncome ? '+ ' : '- '}${CurrencyFormatter.shown(e.amount)}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: e.isIncome ? AppColors.income : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        if (!e.isWithdrawal) Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _choosing = _choosing == index ? null : index),
            style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 36, right: 12)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: Text(category?.name ?? tr('Без категории'), overflow: TextOverflow.ellipsis)),
                Icon(_choosing == index ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20),
              ],
            ),
          ),
        ),
        if (_choosing == index)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final c in controller.categories)
                if (c.type == e.type && e.type != TransactionType.transfer)
                  ChoiceChip(
                    label: Text(c.name),
                    selected: c.id == category?.id,
                    onSelected: (_) => setState(() {
                      _categories[e.title] = c.id;
                      _choosing = null;
                    }),
                  ),
            ],
          ),
      ],
    );
  }
}
