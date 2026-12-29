import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/history.dart';
import '../models/transaction.dart';
import '../state/finance_controller.dart';
import '../utils/formatters.dart';
import '../widgets/add_transaction_modal.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/history_header.dart';
import '../widgets/history_sheets.dart';
import '../widgets/surface_list.dart';
import '../widgets/transaction_group.dart';
import 'archived_transactions_screen.dart';

/// The history of a month: its sums, its days and the operations. The search
/// looks through all the months.
class TransactionsScreen extends StatefulWidget {
  final FinanceController controller;

  const TransactionsScreen({super.key, required this.controller});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late final _query = ValueNotifier(HistoryQuery(period: HistoryPeriod.month(DateTime.now())));
  final _words = TextEditingController();
  final _scroll = ScrollController();

  /// The month that was the current one when the screen last looked.
  HistoryPeriod _today = HistoryPeriod.month(DateTime.now());

  FinanceController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _query.addListener(_onQuery);
  }

  @override
  void dispose() {
    _query.dispose();
    _words.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onQuery() {
    if (_scroll.hasClients && _scroll.offset > 0) _scroll.jumpTo(0);
    setState(() {});
  }

  History _read() {
    final now = DateTime.now();
    final names = {
      for (final c in _controller.categories) c.id: c.name,
    };
    final accounts = {
      for (final a in _controller.accounts) a.id: '${a.name} ${tr(a.name)} ${a.bankName}',
    };
    return History.of(
      _controller.transactions,
      _query.value,
      now: now,
      accountId: _controller.selectedAccountId,
      textOf: (tx) => '${tr(tx.title)}\n${names[tx.categoryId] ?? ''}\n${accounts[tx.accountId] ?? ''}',
    );
  }

  void _setWords(String? words) {
    if (words == null) {
      _words.clear();
      FocusScope.of(context).unfocus();
    }
    _query.value = _query.value.withWords(words);
  }

  Future<void> _pickPeriod() async {
    final period = await HistoryPeriodSheet.show(context, _controller, _query.value.period);
    if (period != null && mounted) _query.value = _query.value.withPeriod(period);
  }

  void _clearFilters() {
    _controller.setSelectedAccount(null);
    _query.value = HistoryQuery(period: _query.value.period, words: _query.value.words);
  }

  @override
  Widget build(BuildContext context) {
    // The app may stay open over midnight of the last day.
    final today = HistoryPeriod.month(DateTime.now());
    if (today != _today) {
      if (_query.value.period == _today) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _query.value = _query.value.withPeriod(today);
        });
      }
      _today = today;
    }

    final query = _query.value;
    final history = _read();
    final account = _controller.selectedAccountId;
    final rows = <Object>[
      for (final day in history.days) ...[day, ...day],
    ];
    final isEveryAccount = account == null && _controller.accounts.length > 1;

    return PopScope(
      // The other tabs do not close the search of this one.
      canPop: !query.isSearching || !TickerMode.valuesOf(context).enabled,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _setWords(null);
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: CustomScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            PinnedHeaderSliver(
              child: HistoryTopBar(
                query: query,
                words: _words,
                hasFilter: account != null || query.categoryIds.isNotEmpty,
                onMove: (by) {
                  HapticFeedback.selectionClick();
                  _query.value = query.withPeriod(query.period.shifted(by));
                },
                onPeriod: _pickPeriod,
                onWords: _setWords,
                onFilter: () => HistoryFilterSheet.show(context, _controller, _query, _read),
              ),
            ),
            SliverToBoxAdapter(
              child: HistorySums(
                history: history,
                query: query,
                onType: (type) => _query.value = query.withType(type),
                onPicked: (span) => _query.value = query.withPicked(span),
              ),
            ),
            SliverToBoxAdapter(child: _buildChips(query)),
            if (rows.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.only(top: 48),
                sliver: SliverToBoxAdapter(child: _buildEmpty(query)),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, i) => switch (rows[i]) {
                    final Transaction tx => TransactionGroup(
                      key: ValueKey(tx.id),
                      controller: _controller,
                      transactions: [tx],
                      showAccount: isEveryAccount,
                    ),
                    final day => DayTitle(day as List<Transaction>),
                  },
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 110 + MediaQuery.viewInsetsOf(context).bottom),
              sliver: SliverToBoxAdapter(
                child: _controller.archivedCount == 0 || query.isSearching
                    ? null
                    : SurfaceRow(
                        icon: Icons.inventory_2_outlined,
                        title: tr('Архив операций'),
                        subtitle: tr('Удалённых: {0}. Их можно вернуть.', [_controller.archivedCount]),
                        onTap: () => Navigator.of(context).push(
                          CupertinoPageRoute(builder: (_) => ArchivedTransactionsScreen(controller: _controller)),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// What narrows the list now. A tap takes it off.
  Widget _buildChips(HistoryQuery query) {
    final picked = query.picked;
    final account = _controller.selectedAccountId;
    final chips = <(String, VoidCallback)>[
      if (picked != null)
        (
          query.shownPeriod.scale == HistoryScale.all
              ? AppDateFormatter.formatMonthTitle(picked.from)
              : AppDateFormatter.formatDayMonth(picked.from),
          () => _query.value = query.withPicked(null),
        ),
      if (account != null)
        if (_controller.getAccountById(account) case final a?)
          (tr(a.name), () => _controller.setSelectedAccount(null)),
      for (final id in query.categoryIds)
        if (_controller.getCategoryById(id) case final category?)
          (category.name, () => _query.value = query.withCategories({...query.categoryIds}..remove(id))),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Wrap(
        spacing: 8,
        children: [
          for (final (label, onRemove) in chips)
            InputChip(
              label: Text(label),
              onPressed: onRemove,
              onDeleted: onRemove,
              deleteIcon: const Icon(Icons.close_rounded, size: 17),
              deleteButtonTooltipMessage: tr('Убрать'),
            ),
        ],
      ),
    );
  }

  Widget _buildEmpty(HistoryQuery query) {
    final isNarrowed =
        query.type != null ||
        query.picked != null ||
        query.categoryIds.isNotEmpty ||
        _controller.selectedAccountId != null;
    if (isNarrowed) {
      return EmptyStateView(
        icon: Icons.filter_alt_off_outlined,
        title: tr('Ничего не нашлось'),
        subtitle: tr('Таких операций за это время нет. Уберите фильтр, чтобы увидеть остальные.'),
        actionLabel: tr('Убрать фильтр'),
        actionIcon: Icons.close_rounded,
        onAction: _clearFilters,
      );
    }
    if (query.isSearching && query.words!.trim().isNotEmpty) {
      return EmptyStateView(
        icon: Icons.search_off_rounded,
        title: tr('Ничего не нашлось'),
        subtitle: tr('Искали по всем месяцам. Попробуйте часть слова или сумму.'),
      );
    }
    return EmptyStateView(
      icon: Icons.receipt_long_rounded,
      title: tr('Пока нет операций'),
      subtitle: tr('За это время ничего не записано.'),
      actionLabel: tr('Добавить операцию'),
      onAction: () => AddTransactionModal.show(context, _controller),
    );
  }
}
