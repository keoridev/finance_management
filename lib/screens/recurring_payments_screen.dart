import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/recurring_payment.dart';
import '../services/subscription_finder.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/glass_container.dart';
import '../widgets/recurring_sheet.dart';
import '../widgets/surface_list.dart';
import '../l10n/tr.dart';

class RecurringPaymentsScreen extends StatelessWidget {
  final FinanceController controller;

  const RecurringPaymentsScreen({super.key, required this.controller});

  static Future<void> open(BuildContext context, FinanceController controller) => Navigator.of(context).push(
    CupertinoPageRoute(builder: (_) => RecurringPaymentsScreen(controller: controller)),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final payments = [...controller.recurringPayments]..sort((a, b) => a.nextDueDate.compareTo(b.nextDueDate));
      final found = controller.foundSubscriptions;
      return GlassBackgroundScaffold(
        appBar: AppBar(title: Text(tr('Подписки и платежи'))),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: [
                      if (payments.isEmpty && found.isEmpty)
                        Text(
                          tr('Аренда, интернет, Netflix. Эти суммы вычитаются из «Можно тратить в день». '
                          'Если одна и та же сумма списывается каждый месяц, приложение заметит это '
                          'и предложит записать её сюда.'),
                          style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
                        ),
                      if (payments.isNotEmpty) ...[
                        Text(tr('В месяц'), style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
                        Text(
                          CurrencyFormatter.shown(controller.totalMonthlyRecurring),
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SurfaceRow.toggle(
                          icon: Icons.notifications_none_rounded,
                          title: tr('Предупреждать за 3 дня'),
                          subtitle: tr('В 10 утра, и хватит ли денег на карте'),
                          value: controller.paymentWarnings.isOn,
                          onChanged: (isOn) {
                            if (isOn) WidgetLaunchService.requestNotificationPermission();
                            controller.warnAboutPayments(isOn);
                          },
                        ),
                      ],
                      if (found.isNotEmpty) ...[
                        SectionTitle(tr('Похоже на подписки')),
                        for (final f in found) _FoundRow(found: f, controller: controller),
                        if (payments.isNotEmpty) SectionTitle(tr('Записанные')),
                      ],
                      for (final p in payments) _PaymentRow(payment: p, controller: controller),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => AddRecurringSheet.show(context, controller),
                        child: Text(tr('Добавить платёж')),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _FoundRow extends StatelessWidget {
  final FoundSubscription found;
  final FinanceController controller;

  const _FoundRow({required this.found, required this.controller});

  @override
  Widget build(BuildContext context) {
    final times = found.charges.length;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  found.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                CurrencyFormatter.shown(found.amount),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            tr('Списано {0} {1} с промежутком в месяц, '
            'последний {2}', [times, plural(times, tr('раз'), tr('раза'), tr('раз')), AppDateFormatter.formatDayMonth(found.last.date)]),
            style: TextStyle(fontSize: 13, height: 1.35, color: AppColors.textSecondary),
          ),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  HapticFeedback.mediumImpact();
                  controller.addFoundSubscription(found);
                },
                style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 16)),
                child: Text(tr('Добавить')),
              ),
              TextButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  controller.ignoreSubscription(found);
                },
                style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                child: Text(tr('Это не подписка')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  final RecurringPayment payment;
  final FinanceController controller;

  const _PaymentRow({required this.payment, required this.controller});

  @override
  Widget build(BuildContext context) {
    final isActive = payment.isActive;
    final due = AppDateFormatter.formatDaysRemaining(payment.nextDueDate);
    final outlook = controller.outlookOf(payment);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          RecurringSheet.show(context, controller, payment);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Icon(
                controller.getCategoryById(payment.categoryId)?.icon ?? Icons.repeat_rounded,
                size: 22,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      payment.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: isActive ? AppColors.textPrimary : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isActive ? '${payment.frequency.label}, ${due.toLowerCase()}' : tr('Не учитывается'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: isActive && payment.daysUntilDue < 0 ? AppColors.expense : AppColors.textSecondary,
                      ),
                    ),
                    if (isActive && payment.daysUntilDue >= 0 && payment.daysUntilDue <= 7 && outlook.isShort)
                      Text(
                        tr('На карте не хватает {0}', [CurrencyFormatter.shown(outlook.shortBy)]),
                        style: TextStyle(fontSize: 13, height: 1.35, color: AppColors.expense),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                CurrencyFormatter.shown(payment.amount),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isActive ? AppColors.textPrimary : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
