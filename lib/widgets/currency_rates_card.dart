import 'package:flutter/material.dart';
import '../models/currency_rate.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';
import '../l10n/tr.dart';

/// Official rates of the National Bank with a converter.
class CurrencyRatesCard extends StatefulWidget {
  final FinanceController controller;

  const CurrencyRatesCard({super.key, required this.controller});

  @override
  State<CurrencyRatesCard> createState() => _CurrencyRatesCardState();
}

class _CurrencyRatesCardState extends State<CurrencyRatesCard> {
  @override
  void initState() {
    super.initState();
    // The controller notifies its listeners, which is not allowed mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.refreshCurrencyRates();
    });
  }

  void _openConverter(CurrencyRate rate) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CurrencyConverterSheet(
        controller: widget.controller,
        initialRate: rate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final rates = widget.controller.currencyRates;
        return GlassContainer(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr('Курсы НБКР'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (rates.isNotEmpty)
                    TextButton(
                      onPressed: () => _openConverter(rates.first),
                      child: Text(tr('Конвертер')),
                    )
                  else if (!widget.controller.isLoadingRates)
                    TextButton(
                      onPressed: widget.controller.refreshCurrencyRates,
                      child: Text(tr('Повторить')),
                    )
                  else
                    const SizedBox(height: 48),
                ],
              ),
              if (rates.isEmpty)
                _buildNote(
                  widget.controller.isLoadingRates
                      ? tr('Загружаем курсы')
                      : tr('Не удалось загрузить. Проверьте интернет.'),
                )
              else ...[
                _buildNote(
                  tr('На {0}', [AppDateFormatter.formatFullDate(rates.first.date)]),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 66,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: rates.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, index) => _buildRate(rates[index]),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildNote(String text) => Text(
    text,
    style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
  );

  Widget _buildRate(CurrencyRate rate) {
    return Material(
      color: AppColors.surfaceElevated,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => _openConverter(rate),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 112,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${rate.symbol} ${rate.code}',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  rate.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CurrencyConverterSheet extends StatefulWidget {
  final FinanceController controller;
  final CurrencyRate initialRate;

  const _CurrencyConverterSheet({
    required this.controller,
    required this.initialRate,
  });

  @override
  State<_CurrencyConverterSheet> createState() => _CurrencyConverterSheetState();
}

class _CurrencyConverterSheetState extends State<_CurrencyConverterSheet> {
  late CurrencyRate _selectedRate;
  final _amountController = TextEditingController(text: '100');
  bool _toKgs = true;

  @override
  void initState() {
    super.initState();
    _selectedRate = widget.initialRate;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double get _result {
    final amount = double.tryParse(_amountController.text.replaceAll(',', '.')) ?? 0.0;
    if (_toKgs) {
      return amount * _selectedRate.officialRate;
    } else {
      return _selectedRate.officialRate > 0 ? amount / _selectedRate.officialRate : 0.0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rates = widget.controller.currencyRates;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 12,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textPrimary.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tr('Конвертер в сомы'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close, color: AppColors.textSecondary, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),

          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: rates.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final r = rates[index];
                final isSelected = r.code == _selectedRate.code;
                return InkWell(
                  onTap: () => setState(() => _selectedRate = r),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primary : AppColors.textPrimary.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Text(r.symbol, style: const TextStyle(fontSize: 13)),
                        const SizedBox(width: 4),
                        Text(
                          r.code,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? AppColors.onHoney : AppColors.textLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          GlassContainer(
            padding: const EdgeInsets.all(14),
            borderRadius: BorderRadius.circular(14),
            surfaceColor: AppColors.textPrimary.withValues(alpha: 0.04),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: '0',
                      hintStyle: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                ),
                Text(
                  _toKgs ? _selectedRate.code : 'сом',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accentText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          Center(
            child: IconButton(
              onPressed: () => setState(() => _toKgs = !_toKgs),
              icon: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.textPrimary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.swap_vert_rounded, color: AppColors.accentText, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 6),

          GlassContainer(
            padding: const EdgeInsets.all(16),
            borderRadius: BorderRadius.circular(14),
            surfaceColor: AppColors.textPrimary.withValues(alpha: 0.06),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _toKgs ? tr('В сомах:') : tr('В {0}:', [_selectedRate.code]),
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _toKgs
                          ? CurrencyFormatter.format(_result, currency: 'сом', withDecimals: true)
                          : '${_result.toStringAsFixed(2)} ${_selectedRate.code}',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                Text(
                  tr('1 {0} = {1}\n'
                  'на {2}', [_selectedRate.code, _selectedRate.label, AppDateFormatter.formatFullDate(_selectedRate.date)]),
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}
