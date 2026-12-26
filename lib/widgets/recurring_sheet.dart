import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/recurring_payment.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

/// A new regular payment.
class AddRecurringSheet extends StatefulWidget {
  final FinanceController controller;

  const AddRecurringSheet({super.key, required this.controller});

  static Future<void> show(BuildContext context, FinanceController controller) => SheetFrame.show<void>(
    context,
    title: tr('Новый платёж'),
    child: AddRecurringSheet(controller: controller),
  );

  @override
  State<AddRecurringSheet> createState() => _AddRecurringSheetState();
}

class _AddRecurringSheetState extends State<AddRecurringSheet> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  RecurringFrequency _frequency = RecurringFrequency.monthly;
  late String? _accountId = widget.controller.accounts.firstOrNull?.id;
  late DateTime _next = () {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + 7);
  }();

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  double get _sum => double.tryParse(_amount.text.replaceAll(',', '.')) ?? 0;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _next,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null && mounted) setState(() => _next = picked);
  }

  void _save() {
    HapticFeedback.mediumImpact();
    final title = _title.text.trim();
    widget.controller.addRecurringPayment(
      title: title,
      amount: _sum,
      frequency: _frequency,
      categoryId: widget.controller.expenseCategoryFor(title),
      accountId: _accountId!,
      nextDueDate: _next,
    );
    // It is told about before the money is taken.
    if (widget.controller.paymentWarnings.isOn) WidgetLaunchService.requestNotificationPermission();
    Navigator.of(context).pop();
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 2),
    child: Text(text, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+[.,]?\d{0,2}'))],
        onChanged: (_) => setState(() {}),
        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        decoration: InputDecoration(hintText: tr('Сумма'), suffixText: 'сом'),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _title,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(hintText: tr('Аренда, Netflix, интернет')),
      ),
      _label(tr('Как часто')),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final f in RecurringFrequency.values)
            ChoiceChip(
              label: Text(f.label),
              selected: _frequency == f,
              onSelected: (_) => setState(() => _frequency = f),
            ),
        ],
      ),
      _label(tr('С какого счёта')),
      Wrap(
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
      ),
      const SizedBox(height: 8),
      SurfaceRow(
        icon: Icons.event_outlined,
        title: tr('Ближайший платёж'),
        subtitle: AppDateFormatter.formatFullDate(_next),
        onTap: _pickDate,
      ),
      const SizedBox(height: 16),
      ElevatedButton(
        onPressed: _sum <= 0 || _title.text.trim().isEmpty || _accountId == null ? null : _save,
        child: Text(tr('Сохранить')),
      ),
    ],
  );
}

/// What can be done with a regular payment.
class RecurringSheet extends StatelessWidget {
  final FinanceController controller;
  final String paymentId;

  const RecurringSheet({super.key, required this.controller, required this.paymentId});

  static Future<void> show(BuildContext context, FinanceController controller, RecurringPayment payment) =>
      SheetFrame.show<void>(
        context,
        title: payment.title,
        child: RecurringSheet(controller: controller, paymentId: payment.id),
      );

  void _pay(BuildContext context, RecurringPayment payment) {
    HapticFeedback.mediumImpact();
    controller.payRecurringNow(payment.id);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(content: Text(tr('Записано: {0}, {1}', [payment.title, CurrencyFormatter.shown(payment.amount)]))),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final payment = controller.recurringPayments.where((p) => p.id == paymentId).firstOrNull;
      if (payment == null) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            CurrencyFormatter.shown(payment.amount),
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              color: AppColors.textPrimary,
            ),
          ),
          Text(
            tr('{0}, {1}. '
            'Ближайший платёж {2}.', [payment.frequency.label, controller.getAccountById(payment.accountId)?.name ?? tr('счёт удалён'), AppDateFormatter.formatDayMonth(payment.nextDueDate)]),
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Учитывать'), style: TextStyle(fontSize: 16, color: AppColors.textPrimary)),
              subtitle: Text(
                tr('Вычитать из «Можно тратить в день»'),
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              value: payment.isActive,
              onChanged: (_) => controller.toggleRecurringPayment(payment.id),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: () => _pay(context, payment), child: Text(tr('Записать оплату'))),
          TextButton(
            onPressed: () {
              HapticFeedback.mediumImpact();
              controller.deleteRecurringPayment(payment.id);
              Navigator.of(context).pop();
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: Text(tr('Удалить')),
          ),
        ],
      );
    },
  );
}
