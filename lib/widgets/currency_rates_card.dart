import 'package:flutter/material.dart';
import '../models/currency_rate.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';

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
                  const Expanded(
                    child: Text(
                      'Курсы НБКР',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (rates.isNotEmpty)
                    TextButton(
                      onPressed: () => _openConverter(rates.first),
                      child: const Text('Конвертер'),
                    )
                  else if (!widget.controller.isLoadingRates)
                    TextButton(
                      onPressed: widget.controller.refreshCurrencyRates,
                      child: const Text('Повторить'),
                    )
                  else
                    const SizedBox(height: 48),
                ],
              ),
              if (rates.isEmpty)
                _buildNote(
                  widget.controller.isLoadingRates
                      ? 'Загружаем курсы'
                      : 'Не удалось загрузить. Проверьте интернет.',
                )
              else ...[
                _buildNote(
                  'На ${AppDateFormatter.formatFullDate(rates.first.date)}',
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
    style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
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
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  rate.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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
        color: const Color(0xFF17353C).withValues(alpha: 0.98),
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
                color: Colors.white.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Конвертер в сомы',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: AppColors.textSecondary, size: 20),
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
                      color: isSelected ? AppColors.primary : Colors.white.withValues(alpha: 0.06),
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
            surfaceColor: Colors.white.withValues(alpha: 0.04),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: '0',
                      hintStyle: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                ),
                Text(
                  _toKgs ? _selectedRate.code : 'сом',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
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
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.swap_vert_rounded, color: AppColors.primary, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 6),

          GlassContainer(
            padding: const EdgeInsets.all(16),
            borderRadius: BorderRadius.circular(14),
            surfaceColor: Colors.white.withValues(alpha: 0.06),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _toKgs ? 'В сомах:' : 'В ${_selectedRate.code}:',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _toKgs
                          ? CurrencyFormatter.format(_result, currency: 'сом', withDecimals: true)
                          : '${_result.toStringAsFixed(2)} ${_selectedRate.code}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                Text(
                  '1 ${_selectedRate.code} = ${_selectedRate.label}\n'
                  'на ${AppDateFormatter.formatFullDate(_selectedRate.date)}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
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
