import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/bank.dart';
import '../models/bank_statement.dart';
import '../services/statement_parser.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/glass_container.dart';
import '../widgets/shared_reading_sheet.dart';
import '../l10n/tr.dart';

/// The operations of a statement, to look through before they are written down.
class StatementScreen extends StatefulWidget {
  final FinanceController controller;
  final BankStatement statement;

  const StatementScreen({super.key, required this.controller, required this.statement});

  /// Opens what was shared: a statement, or a receipt when it is not one.
  static void openReading(
    BuildContext context,
    FinanceController controller,
    Map<String, dynamic> reading,
  ) {
    final words = StatementWord.fromNative(reading['words'] as Map?);
    final statement = StatementParser.parse(words);
    // One operation with a clear sum is a receipt.
    if (statement == null || statement.rows.length < 2 && reading['amount'] != null) {
      SharedReadingSheet.show(context, controller, reading);
      return;
    }
    Navigator.of(context).push(
      CupertinoPageRoute(
        builder: (_) => StatementScreen(controller: controller, statement: statement),
      ),
    );
  }

  /// Shows that the file is being read, then what is in it.
  static Future<void> read(
    BuildContext context,
    FinanceController controller,
    Future<Map<String, dynamic>?> Function() source, {
    bool isPicked = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(isPicked ? tr('Читаю выписку…') : tr('Читаю файл…')),
        // Every page of a scanned statement takes seconds.
        duration: const Duration(minutes: 3),
      ),
    );
    try {
      final reading = await source();
      messenger.hideCurrentSnackBar();
      if (reading == null || !context.mounted) return;
      openReading(context, controller, reading);
    } catch (e) {
      final isLocked = e is PlatformException && e.message == 'locked';
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isLocked
                ? tr('Файл закрыт паролем. Откройте его, сохраните без пароля и отправьте ещё раз.')
                : isPicked
                ? tr('Не получилось прочитать этот файл. Нужна выписка в PDF.')
                : tr('Не получилось прочитать. Попробуйте скриншот чека или выписку в PDF.'),
          ),
        ),
      );
    }
  }

  static Future<void> pick(BuildContext context, FinanceController controller) =>
      read(context, controller, WidgetLaunchService.pickStatement, isPicked: true);

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  late final BankStatement _statement = widget.statement;
  late final List<StatementRow> _rows = _statement.rows;

  /// The rows whose direction the person has turned over.
  final Set<int> _turned = {};
  late String _accountId = _guessAccount();
  late Set<int> _recorded;
  late Set<int> _chosen;
  late bool _setsBalance;

  FinanceController get _controller => widget.controller;

  double? get _closing => _statement.closing ?? _rows.first.balance;

  late final double? _rate = _controller.rateOf(_statement.currency);

  @override
  void initState() {
    super.initState();
    _compare();
  }

  String _guessAccount() {
    final accounts = _controller.accounts;
    final digits = _statement.cardDigits;
    final bank = _statement.bank;
    return (accounts.where((a) => digits != null && a.lastDigits == digits).firstOrNull ??
            accounts.where((a) => bank != null && Bank.of(a.bankName) == bank).firstOrNull ??
            accounts.where((a) => a.id == _controller.selectedAccountId).firstOrNull ??
            accounts.first)
        .id;
  }

  /// Finds what this account already has, and offers the rest.
  void _compare() {
    _recorded = _controller.recordedRows(
      [for (var i = 0; i < _rows.length; i++) _row(i)],
      _accountId,
      rate: _rate ?? 1,
    );
    _chosen = {
      for (var i = 0; i < _rows.length; i++)
        if (!_recorded.contains(i)) i,
    };
    final now = DateTime.now();
    final last = _statement.until ?? _rows.first.date;
    final isFresh = DateTime(now.year, now.month, now.day).difference(last).inDays <= 1;
    final isLast = !_controller.transactions.any(
      (t) => t.accountId == _accountId && t.date.isAfter(last.add(const Duration(days: 1))),
    );
    _setsBalance = _closing != null && _rate != null && isFresh && isLast;
  }

  StatementRow _row(int i) {
    final row = _rows[i];
    if (!_turned.contains(i)) return row;
    return StatementRow(
      date: row.date,
      amount: row.amount,
      isIncome: !row.isIncome,
      isSignKnown: false,
      title: row.title,
      // Of the other kind; the controller finds the right «other».
      categoryId: '',
      text: row.text,
    );
  }

  String _money(double amount, {bool showSign = false}) => CurrencyFormatter.format(
    amount,
    showSign: showSign,
    currency: _statement.currency == 'KGS' ? null : _statement.currency,
  );

  void _save() {
    final account = _controller.getAccountById(_accountId)!;
    final before = account.balance;
    final accountId = _accountId;
    HapticFeedback.mediumImpact();
    final ids = _controller.importStatement(
      [for (var i = 0; i < _rows.length; i++) if (_chosen.contains(i)) _row(i)],
      accountId: accountId,
      currency: _statement.currency,
      balance: _setsBalance ? _closing : null,
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        persist: false,
        content: Text(tr('Записано: {0}', [_count(ids.length)])),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: tr('Отменить'),
          onPressed: () => _controller.undoStatement(ids, accountId: accountId, balance: before),
        ),
      ),
    );
  }

  static String _count(int n) => '$n ${plural(n, tr('операция'), tr('операции'), tr('операций'))}';

  @override
  Widget build(BuildContext context) {
    final hasUnsure = _rows.any((r) => !r.isSignKnown);
    return GlassBackgroundScaffold(
      appBar: AppBar(title: Text(tr('Выписка'))),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: _rows.length + 1,
                  itemBuilder: (context, i) =>
                      i == 0 ? _buildHead(hasUnsure) : _buildRow(i - 1, hasUnsure),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _chosen.isEmpty || _rate == null ? null : _save,
                      child: Text(
                        _chosen.isEmpty ? tr('Всё уже записано') : tr('Записать: {0}', [_count(_chosen.length)]),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _note(String text, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(
      text,
      style: TextStyle(fontSize: 14, height: 1.4, color: color ?? AppColors.textSecondary),
    ),
  );

  Widget _buildHead(bool hasUnsure) {
    final from = _rows.last.date;
    final to = _rows.first.date;
    var income = 0.0, expense = 0.0;
    for (var i = 0; i < _rows.length; i++) {
      final row = _row(i);
      row.isIncome ? income += row.amount : expense += row.amount;
    }
    final closing = _closing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_statement.bank?.name ?? tr('Банк не указан')}, '
          '${AppDateFormatter.formatDay(from)} – ${AppDateFormatter.formatDay(to)}',
          style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 28,
          runSpacing: 10,
          children: [
            _total(tr('Потрачено'), expense, AppColors.textPrimary),
            _total(tr('Пришло'), income, AppColors.income),
          ],
        ),
        if (_statement.addsUp == true)
          _note(tr('Сходится с остатком на конец периода: {0}.', [_money(_statement.closing!)])),
        if (_statement.addsUp == false)
          _note(
            tr('Операции не сходятся с остатком в выписке. Возможно, прочитались не все строки: '
            'сравните список с файлом.'),
            color: AppColors.expense,
          ),
        if (_rate == null)
          _note(
            tr('Счёт в {0}, а курса пока нет. Обновите курсы в настройках и откройте выписку снова.', [_statement.currency]),
            color: AppColors.expense,
          )
        else if (_statement.currency != 'KGS')
          _note(tr('Суммы запишутся в сомах по курсу НБКР: {0}.', [CurrencyFormatter.format(_rate, withDecimals: true)])),
        if (hasUnsure)
          _note(
            tr('У части операций не указано, расход это или приход. Проверьте знак, его можно поменять касанием суммы.'),
          ),
        if (_recorded.isNotEmpty)
          _note(
            tr('{0} уже {1}, '
            '{2} снята отметка.', [_count(_recorded.length), plural(_recorded.length, tr('записана'), tr('записаны'), tr('записаны')), _recorded.length == 1 ? tr('с неё') : tr('с них')]),
          ),
        const SizedBox(height: 16),
        Text(tr('Счёт'), style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final a in _controller.accounts)
              ChoiceChip(
                label: Text(a.name),
                selected: a.id == _accountId,
                onSelected: (_) => setState(() {
                  _accountId = a.id;
                  _compare();
                }),
              ),
          ],
        ),
        if (closing != null && _rate != null)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppColors.primary,
            activeThumbColor: AppColors.onHoney,
            value: _setsBalance,
            onChanged: (on) => setState(() => _setsBalance = on),
            title: Text(
              tr('Поставить остаток {0}', [_money(closing)]),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            ),
            subtitle: Text(
              tr('Сейчас на счёте {0}. '
              'Операции из выписки баланс не меняют.', [CurrencyFormatter.shownBalance(_controller.getAccountById(_accountId)!.balance)]),
              style: TextStyle(fontSize: 13, height: 1.35, color: AppColors.textSecondary),
            ),
          )
        else
          _note(tr('Баланс счёта не изменится: эти операции в нём уже учтены.')),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _total(String label, double amount, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
      Text(
        _money(amount),
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: color),
      ),
    ],
  );

  Widget _buildRow(int i, bool hasUnsure) {
    final row = _row(i);
    final isChosen = _chosen.contains(i);
    final category = _controller.getCategoryById(row.categoryId);
    void toggle() {
      HapticFeedback.selectionClick();
      setState(() => isChosen ? _chosen.remove(i) : _chosen.add(i));
    }

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: toggle,
        child: Opacity(
          opacity: isChosen ? 1 : 0.55,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Checkbox(
                  value: isChosen,
                  onChanged: (_) => toggle(),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AppDateFormatter.formatDay(row.date)}, '
                        '${_recorded.contains(i) ? tr('уже записано') : category?.name ?? tr('Прочее')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _rows[i].isSignKnown
                      ? null
                      : () => setState(() => _turned.contains(i) ? _turned.remove(i) : _turned.add(i)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_rows[i].isSignKnown)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Icon(Icons.swap_vert_rounded, size: 18, color: AppColors.accentText),
                          ),
                        Text(
                          _money(row.isIncome ? row.amount : -row.amount, showSign: true),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: row.isIncome ? AppColors.income : AppColors.textPrimary,
                          ),
                        ),
                      ],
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
