import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/period_report.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/budget_limits_section.dart';
import '../widgets/category_band.dart';
import '../widgets/export_sheet.dart';
import '../widgets/forecast_section.dart';
import '../widgets/recap_sheet.dart';
import '../widgets/shyrdak_rows.dart';
import '../widgets/spending_calendar.dart';
import '../widgets/transaction_group.dart';
import '../widgets/tunduk_chart.dart';

class AnalyticsScreen extends StatefulWidget {
  final FinanceController controller;

  const AnalyticsScreen({super.key, required this.controller});

  /// «На 12% меньше, чем месяц назад к этому дню»
  static String? comparison(PeriodReport report) {
    final change = report.change;
    if (change == null || report.spent <= 0) return null;
    final percent = (change.abs() * 100).round();
    final isHalf = report.begun < report.parts.length;
    final then = report.isYear
        ? (isHalf ? tr('год назад к этому дню') : tr('годом раньше'))
        : (isHalf ? tr('месяц назад к этому дню') : tr('месяцем раньше'));
    if (percent == 0) return tr('Столько же, сколько {0}', [then]);
    // «На 900%» is hard to picture.
    if (change >= 2) {
      final times = (change + 1).round();
      return tr('В {0} {1} больше, чем {2}', [times, plural(times, tr('раз'), tr('раза'), tr('раз')), then]);
    }
    return change > 0
        ? tr('На {0}% больше, чем {1}', [percent, then])
        : tr('На {0}% меньше, чем {1}', [percent, then]);
  }

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _isYear = false;
  int? _picked;

  void _move(int by) {
    HapticFeedback.selectionClick();
    setState(() {
      _month = _isYear ? DateTime(_month.year + by, _month.month) : DateTime(_month.year, _month.month + by);
      _picked = null;
    });
  }

  void _setYear(bool isYear) {
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    setState(() {
      _isYear = isYear;
      _picked = null;
      // From a whole year back to a month that has not come yet.
      if (_month.isAfter(now)) _month = DateTime(now.year, now.month);
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final now = DateTime.now();
    final account = controller.selectedAccountId;
    final report = PeriodReport.of(
      controller.transactions,
      month: _month,
      isYear: _isYear,
      now: now,
      accountId: account,
    );
    final isNow = _isYear ? _month.year == now.year : _month.year == now.year && _month.month == now.month;
    final accountName = account == null ? null : controller.getAccountById(account)?.name;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(tr('Аналитика')),
        actions: [
          IconButton(
            tooltip: tr('Выгрузить в Excel'),
            onPressed: () => ExportSheet.show(context, controller, month: _month),
            icon: const Icon(Icons.table_chart_outlined, size: 22),
          ),
          IconButton(
            tooltip: tr('Итоги картинкой'),
            onPressed: report.isEmpty ? null : () => RecapSheet.show(context, controller, report),
            icon: const Icon(Icons.ios_share_rounded, size: 22),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
        children: [
          _buildPeriod(isNow),
          if (accountName != null)
            Text(
              tr('Только счёт «{0}»', [tr(accountName)]),
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          const SizedBox(height: 10),
          TundukChart(
            values: report.parts,
            begun: report.begun,
            selected: _picked,
            onSelected: (part) => setState(() => _picked = part),
            label: tr('Траты по дням. Всего {0}', [CurrencyFormatter.shown(report.spent)]),
            child: _buildMiddle(report),
          ),
          const SizedBox(height: 8),
          _buildUnder(report),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _figure(tr('Пришло'), CurrencyFormatter.shown(report.income), AppColors.income),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _figure(
                  report.net < 0 ? tr('Не хватило') : tr('Осталось'),
                  CurrencyFormatter.shown(report.net.abs()),
                  report.net < 0 ? AppColors.expense : AppColors.textPrimary,
                ),
              ),
            ],
          ),
          if (isNow && !_isYear && account == null) ...[
            const SizedBox(height: 32),
            ForecastSection(forecast: controller.forecast),
          ],
          const SizedBox(height: 32),
          _header(tr('На что ушло')),
          const SizedBox(height: 12),
          if (report.spent <= 0)
            Text(tr('За это время трат нет.'), style: TextStyle(fontSize: 15, color: AppColors.textSecondary))
          else ...[
            CategoryBand(controller: controller, report: report),
            const SizedBox(height: 28),
            _header(tr('Самые крупные')),
            const SizedBox(height: 4),
            TransactionGroup(
              controller: controller,
              transactions: report.largest.take(3).toList(),
              showDate: true,
            ),
          ],
          if (!_isYear) ...[
            // The rug is made of all the accounts.
            if (account == null) ...[
              const SizedBox(height: 28),
              ShyrdakSection(controller: controller, month: _month),
            ],
            const SizedBox(height: 28),
            SpendingCalendar(controller: controller, month: _month),
          ],
          const SizedBox(height: 28),
          BudgetLimitsSection(controller: controller),
        ],
      ),
    );
  }

  Widget _header(String text) => Text(
    text,
    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
  );

  Widget _buildPeriod(bool isNow) {
    final title = _isYear ? '${_month.year}' : AppDateFormatter.formatMonthYear(_month);
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              IconButton(
                tooltip: _isYear ? tr('Предыдущий год') : tr('Предыдущий месяц'),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                onPressed: () => _move(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title[0].toUpperCase() + title.substring(1),
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                ),
              ),
              IconButton(
                tooltip: _isYear ? tr('Следующий год') : tr('Следующий месяц'),
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                onPressed: isNow ? null : () => _move(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
        for (final (isYear, label) in [(false, tr('Месяц')), (true, tr('Год'))])
          Semantics(
            selected: _isYear == isYear,
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: _isYear == isYear ? null : () => _setYear(isYear),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: _isYear == isYear ? AppColors.primary : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  label,
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _isYear == isYear ? AppColors.onHoney : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMiddle(PeriodReport report) {
    final picked = _picked;
    final label = picked == null
        ? tr('Потрачено')
        : _isYear
        ? AppDateFormatter.formatMonthYear(report.dateOf(picked))
        : AppDateFormatter.formatDayMonth(report.dateOf(picked));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            CurrencyFormatter.shown(
              picked == null ? report.spent : report.parts[picked],
              withDecimals: false,
            ),
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  /// The comparison, or the way into the picked day.
  Widget _buildUnder(PeriodReport report) {
    final style = TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary);
    if (_picked case final picked?) {
      final from = report.dateOf(picked);
      return Center(
        child: TextButton(
          onPressed: _isYear
              ? () => setState(() {
                  _month = from;
                  _isYear = false;
                  _picked = null;
                })
              : () => SpendingCalendar.openDay(context, widget.controller, from),
          child: Text(_isYear ? tr('Открыть месяц') : tr('Операции этого дня')),
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Center(
        child: Text(
          AnalyticsScreen.comparison(report) ??
              (report.spent > 0
                  ? (_isYear
                        ? tr('Коснитесь луча, чтобы увидеть месяц')
                        : tr('Коснитесь луча, чтобы увидеть день'))
                  : tr('Трат пока нет')),
          textAlign: TextAlign.center,
          style: style,
        ),
      ),
    );
  }

  Widget _figure(String label, String value, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: color),
        ),
      ),
    ],
  );
}
