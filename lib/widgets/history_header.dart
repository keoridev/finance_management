import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/history.dart';
import '../models/transaction_type.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'felt_ornament.dart';
import 'history_bars.dart';

extension HistoryPeriodTitle on HistoryPeriod {
  String get title {
    switch (scale) {
      case HistoryScale.all:
        return tr('Всё время');
      case HistoryScale.month:
        return AppDateFormatter.formatMonthTitle(from);
      case HistoryScale.week:
        if (contains(DateTime.now())) return tr('Эта неделя');
        final last = DateTime(from.year, from.month, from.day + 6);
        return '${AppDateFormatter.formatDay(from)} – ${AppDateFormatter.formatDay(last)}';
    }
  }
}

/// The line that stays on top of the history: the period, or the search.
class HistoryTopBar extends StatelessWidget {
  final HistoryQuery query;
  final TextEditingController words;
  final bool hasFilter;
  final ValueChanged<int> onMove;
  final VoidCallback onPeriod;
  final ValueChanged<String?> onWords;
  final VoidCallback onFilter;

  const HistoryTopBar({
    super.key,
    required this.query,
    required this.words,
    required this.hasFilter,
    required this.onMove,
    required this.onPeriod,
    required this.onWords,
    required this.onFilter,
  });

  static const _ink = AppColors.onHoney;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemBars.copyWith(
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
      ),
      child: Material(
        color: AppColors.primary,
        child: IconTheme.merge(
          data: const IconThemeData(color: _ink),
          child: Padding(
            padding: EdgeInsets.fromLTRB(4, MediaQuery.paddingOf(context).top + 4, 6, 0),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  if (query.isSearching) ..._buildSearch() else ..._buildPeriod(),
                  IconButton(
                    tooltip: tr('Фильтр'),
                    onPressed: onFilter,
                    color: _ink,
                    icon: Badge(
                      isLabelVisible: hasFilter,
                      backgroundColor: _ink,
                      smallSize: 8,
                      child: const Icon(Icons.tune_rounded, size: 23),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSearch() => [
    IconButton(
      tooltip: tr('Закрыть поиск'),
      onPressed: () => onWords(null),
      color: _ink,
      icon: const Icon(Icons.arrow_back_rounded, size: 23),
    ),
    Expanded(
      child: TextField(
        controller: words,
        autofocus: true,
        textInputAction: TextInputAction.search,
        cursorColor: _ink,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: _ink),
        decoration: InputDecoration(
          hintText: tr('Название, банк или сумма'),
          hintStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: _ink.withValues(alpha: 0.7)),
          filled: false,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
        onChanged: onWords,
      ),
    ),
    if (query.words!.isNotEmpty)
      IconButton(
        tooltip: tr('Стереть'),
        onPressed: () {
          words.clear();
          onWords('');
        },
        color: _ink,
        icon: const Icon(Icons.close_rounded, size: 21),
      ),
  ];

  List<Widget> _buildPeriod() {
    final period = query.period;
    final hasArrows = period.scale != HistoryScale.all;
    final isLast = period.end.isAfter(DateTime.now());
    Widget arrow(int by, String tooltip, IconData icon) => IconButton(
      tooltip: tooltip,
      onPressed: by > 0 && isLast ? null : () => onMove(by),
      color: _ink,
      disabledColor: _ink.withValues(alpha: 0.3),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 48),
      icon: Icon(icon, size: 26),
    );

    return [
      Expanded(
        child: Row(
          children: [
            if (hasArrows) arrow(-1, tr('Раньше'), Icons.chevron_left_rounded) else const SizedBox(width: 12),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onPeriod,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      period.title,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: _ink),
                    ),
                  ),
                ),
              ),
            ),
            if (hasArrows)
              arrow(1, tr('Позже'), Icons.chevron_right_rounded)
            else
              IconButton(
                tooltip: tr('За какое время'),
                onPressed: onPeriod,
                color: _ink,
                icon: const Icon(Icons.expand_more_rounded, size: 24),
              ),
          ],
        ),
      ),
      IconButton(
        tooltip: tr('Поиск'),
        onPressed: () => onWords(''),
        color: _ink,
        icon: const Icon(Icons.search_rounded, size: 24),
      ),
    ];
  }
}

/// The sums of the period, which are the filter by themselves, and its days.
class HistorySums extends StatelessWidget {
  final History history;
  final HistoryQuery query;
  final ValueChanged<TransactionType?> onType;
  final ValueChanged<DateSpan?> onPicked;

  const HistorySums({
    super.key,
    required this.history,
    required this.query,
    required this.onType,
    required this.onPicked,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.primary,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 14),
            child: Row(
              children: [
                Expanded(child: _buildSum(tr('Расходы'), -history.spent, TransactionType.expense)),
                Expanded(child: _buildSum(tr('Доходы'), history.income, TransactionType.income)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: HistoryBars(
              history: history,
              scale: query.shownPeriod.scale,
              picked: query.picked,
              onPicked: onPicked,
            ),
          ),
          const SizedBox(height: 12),
          RotatedBox(
            quarterTurns: FeltPattern.current.isUpright ? 0 : 2,
            child: FeltOrnament(color: AppColors.background, height: 22),
          ),
        ],
      ),
    );
  }

  Widget _buildSum(String label, double sum, TransactionType type) {
    const ink = AppColors.onHoney;
    final isOnly = query.type == type;
    return Semantics(
      button: true,
      selected: isOnly,
      child: Material(
        color: isOnly ? ink : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            HapticFeedback.selectionClick();
            onType(isOnly ? null : type);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: isOnly ? AppColors.primary : ink.withValues(alpha: 0.78)),
                      ),
                    ),
                    if (isOnly) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.close_rounded, size: 15, color: AppColors.primary),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    CurrencyFormatter.shown(sum, showSign: true),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: isOnly ? AppColors.primary : ink,
                    ),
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
