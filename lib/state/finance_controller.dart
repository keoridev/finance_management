import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/account.dart';
import '../models/daily_allowance.dart';
import '../models/money_left.dart';
import '../models/envelope.dart';
import '../models/money_forecast.dart';
import '../models/debt.dart';
import '../models/bank.dart';
import '../models/bank_statement.dart';
import '../models/capybara_reaction.dart';
import '../models/card_background.dart';
import '../models/goal_pace.dart';
import '../models/goal_picture.dart';
import '../models/category_budget.dart';
import '../models/currency_rate.dart';
import '../models/quick_payment_shortcut.dart';
import '../models/recurring_payment.dart';
import '../models/savings_goal.dart';
import '../models/transaction.dart';
import '../models/transaction_category.dart';
import '../models/transaction_type.dart';
import '../models/workout_penalty.dart';
import '../services/attachment_service.dart';
import '../services/mbank_parser_service.dart';
import '../services/merchant_memory_service.dart';
import '../services/quick_book.dart';
import '../widgets/split_bill_sheet.dart';
import '../services/phrase_parser.dart';
import '../services/smart_categories.dart';
import '../services/nbkr_rates_service.dart';
import '../services/payment_warnings.dart';
import '../services/storage_service.dart';
import '../services/subscription_finder.dart';
import '../services/widget_launch_service.dart';
import '../utils/clock.dart';
import '../utils/formatters.dart';
import '../widgets/capybara.dart';
import 'appearance_settings.dart';
import 'debt_book.dart';
import 'envelope_book.dart';
import '../l10n/tr.dart';

/// What happened to an event received from the bank.
enum BankEventOutcome {
  /// Not a transaction, or one of our own notifications.
  ignored,

  /// The transaction is already recorded.
  duplicate,

  /// A push confirmed a transaction captured earlier from the bank screen.
  verified,

  /// A payment in a currency without a known rate. It must be entered by hand.
  unknownRate,

  /// Only the account balance was updated.
  balanceUpdated,

  /// A new transaction was recorded.
  added,
}

class BankEventResult {
  final BankEventOutcome outcome;
  final ParsedMBankNotification? parsed;

  /// The debt this transfer has given back, wholly or in part.
  final Debt? debt;

  const BankEventResult(this.outcome, [this.parsed, this.debt]);
}

enum CapybaraMoodState { zenHappy, chillNormal, shockedSpending, bankruptSad }

class FinanceController extends ChangeNotifier {
  late List<Account> _accounts;
  late List<Transaction> _transactions;
  late List<TransactionCategory> _categories;
  late List<CategoryBudget> _budgets;
  List<CurrencyRate> _currencyRates = const [];
  bool _isLoadingRates = false;
  bool _isDisposed = false;
  late List<RecurringPayment> _recurringPayments;
  late List<QuickPaymentShortcut> _quickShortcuts;
  late List<SavingsGoal> _savingsGoals;
  int _noSpendStreak = 0;
  List<Transaction> _archivedTransactions = [];

  bool _smartRoundUpEnabled = false;
  int _smartRoundUpStep = 100;
  double? _lastRoundUpAmount;
  String? _lastRoundUpGoalTitle;
  bool _capybaraFilterEnabled = true;
  bool _floatingCapyEnabled = false;
  bool _capybaraWidgetEnabled = true;
  WorkoutPenalty? _activeWorkoutPenalty;

  String? _selectedAccountId;
  bool _isLoading = false;

  final DebtBook debts = DebtBook();
  final EnvelopeBook envelopes = EnvelopeBook();
  final PaymentWarnings paymentWarnings = PaymentWarnings();

  /// What the capybara has to play. The one who shows it empties it.
  final ValueNotifier<CapybaraReaction?> reaction = ValueNotifier(null);

  /// What the capybara has just been given to wear. Emptied in the same way.
  final ValueNotifier<CapybaraItem?> gift = ValueNotifier(null);

  void _giveClothes() {
    final given = AppearanceSettings.instance.reach(
      calmDays: _noSpendStreak,
      hasFullGoal: _savingsGoals.any((g) => g.targetAmount > 0 && g.currentAmount >= g.targetAmount),
    );
    if (given.isNotEmpty) gift.value = given.first;
  }

  FinanceController() {
    _initData();
    debts.addListener(notifyListeners);
    envelopes.addListener(notifyListeners);
    debts.onClosed = () => _react(CapybaraReaction.joy);
  }

  /// Of several at once the most important one stays.
  void _react(CapybaraReaction? next) {
    final waiting = reaction.value;
    if (next != null && (waiting == null || waiting.index < next.index)) reaction.value = next;
  }

  // Getters
  List<Account> get accounts => List.unmodifiable(_accounts);
  List<Transaction> get transactions => List.unmodifiable(_transactions);
  List<Transaction> get archivedTransactions => List.unmodifiable(_archivedTransactions);
  int get archivedCount => _archivedTransactions.length;
  List<TransactionCategory> get categories => List.unmodifiable(_categories);
  List<CategoryBudget> get budgets => List.unmodifiable(_budgets);
  List<CurrencyRate> get currencyRates => List.unmodifiable(_currencyRates);
  List<RecurringPayment> get recurringPayments =>
      List.unmodifiable(_recurringPayments);
  List<QuickPaymentShortcut> get quickShortcuts =>
      List.unmodifiable(_quickShortcuts);

  /// Dynamically computes the 4 quick buttons for home screen widgets & previews,
  /// prioritizing the user's most recently entered payments and custom shortcuts.
  List<QuickPaymentShortcut> get quickButtonsForWidget {
    final List<QuickPaymentShortcut> result = [];
    final Set<String> seenTitles = {};

    // 1. Take quick shortcuts (user-configured or recently entered)
    for (final s in _quickShortcuts) {
      final normTitle = s.title.toLowerCase().trim();
      if (!seenTitles.contains(normTitle) && s.amount > 0) {
        seenTitles.add(normTitle);
        result.add(s);
      }
      if (result.length >= 4) return result;
    }

    // 2. Supplement with unique recent expense transactions
    for (final t in _transactions) {
      if (t.type != TransactionType.expense || t.amount <= 0 || t.title.trim().isEmpty) {
        continue;
      }
      final normTitle = t.title.toLowerCase().trim();
      if (!seenTitles.contains(normTitle)) {
        seenTitles.add(normTitle);
        final cat = getCategoryById(t.categoryId);
        result.add(
          QuickPaymentShortcut(
            id: 'q_recent_${t.id}',
            title: t.title.trim(),
            amount: t.amount,
            categoryId: t.categoryId,
            accountId: t.accountId,
            icon: cat?.icon ?? Icons.bolt_rounded,
            color: cat?.color ?? const Color(0xFFF0B04A),
          ),
        );
      }
      if (result.length >= 4) return result;
    }

    // 3. Fallback to classic defaults if fewer than 4
    final defaults = [
      const QuickPaymentShortcut(
        id: 'q_default_marshrutka',
        title: 'Маршрутка',
        amount: 25.0,
        categoryId: 'cat_transport',
        accountId: 'acc_mbank',
        icon: Icons.airport_shuttle_rounded,
        color: Color(0xFF7FC4CE),
      ),
      const QuickPaymentShortcut(
        id: 'q_default_coffee',
        title: 'Кофе',
        amount: 150.0,
        categoryId: 'cat_restaurants',
        accountId: 'acc_mbank',
        icon: Icons.coffee_rounded,
        color: Color(0xFFF0B04A),
      ),
      const QuickPaymentShortcut(
        id: 'q_default_lunch',
        title: 'Обед',
        amount: 350.0,
        categoryId: 'cat_restaurants',
        accountId: 'acc_mbank',
        icon: Icons.restaurant_rounded,
        color: Color(0xFFEC7A68),
      ),
      const QuickPaymentShortcut(
        id: 'q_default_taxi',
        title: 'Такси',
        amount: 180.0,
        categoryId: 'cat_transport',
        accountId: 'acc_mbank',
        icon: Icons.local_taxi_rounded,
        color: Color(0xFFF6D27A),
      ),
    ];

    for (final def in defaults) {
      final normTitle = def.title.toLowerCase().trim();
      if (!seenTitles.contains(normTitle)) {
        seenTitles.add(normTitle);
        result.add(def);
      }
      if (result.length >= 4) break;
    }

    return result;
  }

  List<SavingsGoal> get savingsGoals => List.unmodifiable(_savingsGoals);
  int get noSpendStreak => _noSpendStreak;
  bool get isLoading => _isLoading;

  bool get smartRoundUpEnabled => _smartRoundUpEnabled;
  int get smartRoundUpStep => _smartRoundUpStep;
  double? get lastRoundUpAmount => _lastRoundUpAmount;
  String? get lastRoundUpGoalTitle => _lastRoundUpGoalTitle;
  bool get capybaraFilterEnabled => _capybaraFilterEnabled;
  bool get floatingCapyEnabled => _floatingCapyEnabled;
  bool get capybaraWidgetEnabled => _capybaraWidgetEnabled;
  WorkoutPenalty? get activeWorkoutPenalty => _activeWorkoutPenalty;
  bool get isSocialBlockerActive => _activeWorkoutPenalty != null;

  String? get selectedAccountId => _selectedAccountId;

  void setSelectedAccount(String? accountId) {
    _selectedAccountId = accountId;
    notifyListeners();
  }

  Future<void> simulateLoading({
    Duration duration = const Duration(milliseconds: 900),
  }) async {
    _isLoading = true;
    notifyListeners();
    await Future.delayed(duration);
    _isLoading = false;
    notifyListeners();
  }

  double get totalBalance {
    return _accounts.fold(0.0, (sum, acc) => sum + acc.balance);
  }

  double get activeBalance {
    if (_selectedAccountId != null) {
      final acc = getAccountById(_selectedAccountId!);
      if (acc != null) return acc.balance;
    }
    return totalBalance;
  }

  String get activeAccountLabel {
    if (_selectedAccountId != null) {
      final acc = getAccountById(_selectedAccountId!);
      if (acc != null) return acc.bankName;
    }
    return tr('Общий баланс');
  }

  double get totalMonthlyRecurring => _monthlySum(_recurringPayments);

  static double _monthlySum(Iterable<RecurringPayment> payments) {
    return payments.where((r) => r.isActive).fold(0.0, (sum, r) {
      switch (r.frequency) {
        case RecurringFrequency.daily:
          return sum + (r.amount * 30);
        case RecurringFrequency.weekly:
          return sum + (r.amount * 4.33);
        case RecurringFrequency.monthly:
          return sum + r.amount;
        case RecurringFrequency.yearly:
          return sum + (r.amount / 12);
      }
    });
  }

  /// The income of this month on the chosen account.
  double get periodIncome => _monthSum(TransactionType.income);

  /// The spending of this month on the chosen account.
  double get periodExpense => _monthSum(TransactionType.expense);

  double _monthSum(TransactionType type) {
    final now = DateTime.now();
    final account = _selectedAccountId;
    return _transactions.fold(
      0.0,
      (sum, t) => t.type != type ||
              t.date.year != now.year ||
              t.date.month != now.month ||
              account != null && t.accountId != account && t.toAccountId != account
          ? sum
          : sum + t.amount,
    );
  }

  DailyAllowance get dailyAllowance => _allowanceOf(_selectedAccountId);

  /// For the widget on the home screen, which knows nothing of the selection.
  DailyAllowance get widgetAllowance => _allowanceOf(null);

  /// What the island says after a payment while the app is closed.
  MoneyLeft get moneyLeft {
    final now = DateTime.now();
    final allowance = widgetAllowance;
    final planned = {
      for (final p in _recurringPayments)
        if (p.isActive) p.title: p.amount,
    };
    final aside = {
      for (final e in envelopeStates)
        if (Envelope.isSetAside(e.id)) ...Envelope.categoriesOf(e.id),
    };
    final spendable = {
      for (final a in _accounts)
        if (a.type == AccountType.card || a.type == AccountType.cash) a.id,
    };
    final spent = {for (final b in _budgets) b.categoryId: 0.0};
    final seen = <String, String>{};
    final left = MoneyLeft(
      day: now, free: allowance.free, until: allowance.until, isToSalary: allowance.isToSalary,
      planned: planned, aside: aside,
    );
    var today = 0.0;
    final recently = now.subtract(const Duration(days: 3));
    for (final t in _transactions) {
      if (t.id.startsWith('bank_') && t.date.isAfter(recently)) seen[t.id] = t.categoryId;
      if (t.type != TransactionType.expense || t.date.year != now.year || t.date.month != now.month) continue;
      if (spent.containsKey(t.categoryId)) spent[t.categoryId] = spent[t.categoryId]! + t.amount;
      if (t.date.day != now.day || !spendable.contains(t.accountId) || aside.contains(t.categoryId)) continue;
      if (!left.isPlanned(t.title, t.amount, SubscriptionFinder.isSame)) today += t.amount;
    }
    for (final t in _archivedTransactions) {
      if (t.id.startsWith('bank_') && t.date.isAfter(recently)) seen[t.id] = '';
    }
    return MoneyLeft(
      day: now, free: left.free, until: left.until, isToSalary: left.isToSalary,
      spentToday: today, planned: planned, aside: aside, seen: seen,
      limits: {
        for (final b in _budgets)
          if (b.monthlyLimit > 0) b.categoryId: (limit: b.monthlyLimit, spent: spent[b.categoryId]!),
      },
    );
  }

  DailyAllowance _allowanceOf(String? id) {
    final spendable = {
      for (final a in _accounts)
        if (id == null
            ? a.type == AccountType.card || a.type == AccountType.cash
            : a.id == id)
          a.id: a.balance,
    };
    return DailyAllowance.of(
      balance: spendable.values.fold(0, (sum, b) => sum + b),
      payments: _recurringPayments.where((p) => spendable.containsKey(p.accountId)),
      now: DateTime.now(),
      payDays: _payDays,
      setAside: id == null ? _setAside : const {},
    );
  }

  /// Whether the money for spending lasts to the end of the month. Null while
  /// too little is written down to tell.
  MoneyForecast? get forecast {
    final spendable = {
      for (final a in _accounts)
        if (a.type == AccountType.card || a.type == AccountType.cash) a.id: a.balance,
    };
    return MoneyForecast.of(
      transactions: _transactions.where((t) => spendable.containsKey(t.accountId)),
      balance: spendable.values.fold(0, (sum, b) => sum + b),
      payments: _recurringPayments.where((p) => spendable.containsKey(p.accountId)),
      now: DateTime.now(),
      notEveryday: const {savingsCategoryId},
    );
  }

  /// The salary to put into envelopes, if it has come lately.
  NewSalary? get newSalary => envelopes.newSalary(_transactions, DateTime.now());

  /// What is in the envelopes now; empty when there are none.
  List<EnvelopeState> get envelopeStates => switch (envelopes.plan) {
    final plan? => plan.states(_transactions.takeWhile((t) => !t.date.isBefore(plan.from))),
    null => const [],
  };

  Map<String, double> get _setAside => {
    for (final e in envelopeStates)
      if (Envelope.isSetAside(e.id) && e.left > 0) Envelope.faceOf(e.id): e.left,
  };

  /// How much goes a month to the categories of an envelope: the regular
  /// payments, or the average of the last three months. Null when too little
  /// is written down to tell.
  double? usualFor(String envelopeId) {
    final categories = Envelope.categoriesOf(envelopeId);
    final regular = _monthlySum(_recurringPayments.where((p) => categories.contains(p.categoryId)));
    final now = DateTime.now();
    final from = DateTime(now.year, now.month, now.day - 90);
    var sum = 0.0;
    var first = now;
    for (final t in _transactions) {
      if (t.date.isBefore(from)) {
        first = from;
        break;
      }
      first = t.date;
      if (t.type == TransactionType.expense && categories.contains(t.categoryId)) sum += t.amount;
    }
    final days = now.difference(first).inDays;
    final usual = math.max(regular, days < 25 ? 0.0 : sum / days * 30);
    return usual < 100 ? null : (usual / 100).roundToDouble() * 100;
  }

  static const String _seenRugKey = 'arc_seen_rug';
  String _seenRug = '';

  static String _rugName(DateTime month) => '${month.year}-${month.month}';

  /// The last month, if its rug has been finished these days and not seen yet.
  DateTime? get finishedRug {
    final now = Clock.now();
    final month = DateTime(now.year, now.month - 1);
    if (now.day > 5 || _seenRug == _rugName(month)) return null;
    final end = DateTime(now.year, now.month);
    final days = {
      for (final t in _transactions.skipWhile((t) => !t.date.isBefore(end)).takeWhile((t) => !t.date.isBefore(month)))
        if (t.type == TransactionType.expense) t.date.day,
    };
    // An almost empty one is nothing to look at.
    return days.length < 8 ? null : month;
  }

  void seeRug(DateTime month) {
    _seenRug = _rugName(month);
    _saveToStorage();
    notifyListeners();
  }

  static const String _payDaysKey = 'arc_pay_days';
  Set<int> _payDays = {};

  /// The days of the month when the salary comes. Empty: not told.
  Set<int> get payDays => Set.unmodifiable(_payDays);

  void setPayDays(Set<int> days) {
    _payDays = {...days};
    _saveToStorage();
    notifyListeners();
  }

  /// The day of the month of the last salary written down.
  int? get lastSalaryDay => _transactions
      .where((t) => t.type == TransactionType.income && t.categoryId == 'cat_salary')
      .firstOrNull
      ?.date
      .day;

  /// Whether a payment of this sum was written down lately, so that a shared
  /// receipt of an already imported push is not counted twice.
  bool looksRecorded(double amount, TransactionType type) {
    final since = DateTime.now().subtract(const Duration(days: 1));
    return _transactions.any(
      (t) => t.type == type && t.date.isAfter(since) && (t.amount - amount).abs() < 0.005,
    );
  }

  /// The balance already includes what a statement tells about, so these never
  /// change it: neither when recorded nor when deleted.
  static bool _isFromStatement(Transaction tx) => tx.id.startsWith('stmt_');

  /// Which [rows] of a statement of this account are written down already, by
  /// their numbers. Every record stands for one row only.
  Set<int> recordedRows(List<StatementRow> rows, String accountId, {double rate = 1}) {
    int day(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
    final known = [..._transactions, ..._archivedTransactions];
    final pairs = <(int, int, int)>[];
    for (final (i, row) in rows.indexed) {
      final amount = row.amount * rate;
      for (final (j, tx) in known.indexed) {
        if ((tx.amount - amount).abs() > (rate == 1 ? 0.005 : amount * 0.02)) continue;
        final isTransfer = tx.type == TransactionType.transfer;
        final isSameAccount = (isTransfer && row.isIncome ? tx.toAccountId : tx.accountId) == accountId;
        if (isTransfer ? !isSameAccount : tx.type != row.type) continue;
        // Banks write a payment down up to three days after it was made.
        final late = day(row.date) - day(tx.date);
        if (late < -1 || late > 3) continue;
        // Written down by hand, perhaps to another account.
        if (!isSameAccount && late != 0) continue;
        pairs.add((late.abs() * 2 + (isSameAccount ? 0 : 1), i, j));
      }
    }
    pairs.sort((a, b) => a.$1.compareTo(b.$1));
    final found = <int>{};
    final used = <int>{};
    for (final (_, i, j) in pairs) {
      if (found.contains(i) || used.contains(j)) continue;
      found.add(i);
      used.add(j);
    }
    return found;
  }

  /// The official rate, 1 for som, null when it is not known.
  double? rateOf(String currency) => currency == 'KGS'
      ? 1
      : _currencyRates.where((r) => r.code == currency).firstOrNull?.officialRate;

  /// Writes the operations down and returns their ids. A new [balance] is set
  /// only when the statement is fresh.
  List<String> importStatement(
    List<StatementRow> rows, {
    required String accountId,
    String currency = 'KGS',
    double? balance,
  }) {
    final rate = rateOf(currency);
    if (rate == null || rows.isEmpty) return const [];
    final ids = <String>[];
    // The oldest first: of two at one moment the last inserted stands higher.
    final isCash = getAccountById(accountId)?.type == AccountType.cash;
    for (final row in rows.reversed) {
      final id = 'stmt_${newTransactionId()}';
      ids.add(id);
      final isWithdrawal =
          !isCash && !row.isIncome && MBankParserService.isCashWithdrawal('${row.title} ${row.text}');
      _insertTransaction(
        Transaction(
          id: id,
          title: isWithdrawal ? MBankParserService.withdrawalTitle : row.title,
          amount: (row.amount * rate * 100).roundToDouble() / 100,
          date: row.date,
          type: isWithdrawal ? TransactionType.transfer : row.type,
          categoryId: isWithdrawal
              ? TransactionCategory.transfer.id
              : _resolveCategoryId(row.categoryId, row.type),
          accountId: accountId,
          // The cash of the old withdrawals is spent long ago.
          toAccountId: isWithdrawal ? _cashAccount().id : null,
          note: [
            if (currency != 'KGS')
              '${CurrencyFormatter.format(row.amount, currency: currency)} по курсу НБКР',
            'Выписка банка: ${row.text}',
          ].join('. '),
        ),
      );
    }
    if (balance != null) {
      getAccountById(accountId)?.balance = balance * rate;
      _overspent.remove(accountId);
    }
    for (final id in ids) {
      noteImported(_transactions.firstWhere((t) => t.id == id));
    }
    _statementChanged();
    return ids;
  }

  /// Takes [importStatement] back.
  void undoStatement(List<String> ids, {required String accountId, required double balance}) {
    final gone = ids.toSet();
    _transactions.removeWhere((t) => gone.contains(t.id));
    ids.forEach(debts.forgetTransaction);
    getAccountById(accountId)?.balance = balance;
    _statementChanged();
  }

  void _statementChanged() {
    invalidateCapybaraHealthCache();
    _saveToStorage();
    notifyListeners();
  }

  TransactionCategory? getCategoryById(String id) {
    if (id == TransactionCategory.transfer.id) return TransactionCategory.transfer;
    try {
      return _categories.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  Account? getAccountById(String id) {
    try {
      return _accounts.firstWhere((a) => a.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Limits are monthly whatever period is chosen on the screen.
  double getMonthSpending(String categoryId) {
    final now = DateTime.now();
    return _transactions.fold(
      0.0,
      (sum, t) => t.categoryId == categoryId &&
              t.type == TransactionType.expense &&
              t.date.year == now.year &&
              t.date.month == now.month
          ? sum + t.amount
          : sum,
    );
  }

  bool get isLoadingRates => _isLoadingRates;

  /// Shows the saved rates at once, then asks the National Bank for new ones.
  /// Without a connection the saved rates stay.
  Future<void> refreshCurrencyRates() async {
    if (_isLoadingRates) return;
    _isLoadingRates = true;
    if (_currencyRates.isEmpty) {
      _currencyRates = await NbkrRatesService.readCache();
      if (_isDisposed) return;
    }
    notifyListeners();

    final fresh = await NbkrRatesService.fetch();
    if (_isDisposed) return;
    if (fresh.isNotEmpty) {
      _currencyRates = fresh;
      NbkrRatesService.writeCache(fresh);
    }
    _isLoadingRates = false;
    notifyListeners();
  }

  // Transactions Actions
  static const String savingsCategoryId = 'cat_savings';

  /// Falls back to «Другие расходы» / «Прочий доход» when the category does not
  /// exist, so that no amount disappears from the category statistics.
  String _resolveCategoryId(String categoryId, TransactionType type) {
    if (type == TransactionType.transfer || getCategoryById(categoryId) != null) {
      return categoryId;
    }
    return type == TransactionType.income
        ? 'cat_other_income'
        : 'cat_other_expense';
  }

  /// Keeps the list sorted by date, newest first.
  void _insertTransaction(Transaction tx) {
    final index = _transactions.indexWhere((t) => !t.date.isAfter(tx.date));
    _transactions.insert(index == -1 ? _transactions.length : index, tx);
  }

  static int _txCounter = 0;
  static String newTransactionId() =>
      'tx_${DateTime.now().microsecondsSinceEpoch}_${_txCounter++}';

  void addTransaction({
    required String title,
    required double amount,
    required DateTime date,
    required TransactionType type,
    required String categoryId,
    required String accountId,
    String? toAccountId,
    String? note,
    String? comment,
    bool isAutoBank = false,
    String? id,
  }) {
    categoryId = _resolveCategoryId(categoryId, type);
    final newTransaction = Transaction(
      id: id ?? newTransactionId(),
      title: title,
      amount: amount,
      date: date,
      type: type,
      categoryId: categoryId,
      accountId: accountId,
      toAccountId: toAccountId,
      note: note,
      comment: comment,
    );

    _shiftBalances(newTransaction, amount);
    _insertTransaction(newTransaction);

    // The bank dictates the balance of auto-imported payments, so only manual
    // expenses are rounded up.
    if (type == TransactionType.expense &&
        !isAutoBank &&
        categoryId != savingsCategoryId) {
      _applySmartRoundUp(amount, accountId, date);
    }

    // Streetlifting Workout Penalty trigger for Entertainment limit breach
    if (type == TransactionType.expense &&
        categoryId == 'cat_entertainment') {
      final budget = _budgets.firstWhere(
        (b) => b.categoryId == 'cat_entertainment',
        orElse: () => const CategoryBudget(categoryId: 'cat_entertainment', monthlyLimit: 0),
      );
      final spent = getMonthSpending('cat_entertainment');
      if (budget.monthlyLimit > 0 && spent > budget.monthlyLimit) {
        final excess = spent - budget.monthlyLimit;
        _activeWorkoutPenalty = WorkoutPenalty(
          id: 'wp_${DateTime.now().millisecondsSinceEpoch}',
          title: '25 подтягиваний',
          reps: 25,
          exercise: 'подтягиваний',
          reason: 'Превышен лимит на «Развлечения»',
          excessAmount: excess,
          timestamp: DateTime.now(),
        );
      }
    }

    // Dynamically update quick buttons with latest entered expense
    if (type == TransactionType.expense && amount > 0 && title.trim().isNotEmpty) {
      _updateQuickShortcutsWithRecentExpense(
        title: title,
        amount: amount,
        categoryId: categoryId,
        accountId: accountId,
      );
    }

    // Intelligently learn merchant -> category association for future auto-categorization
    if (!isAutoBank && type != TransactionType.transfer && !categoryId.startsWith('cat_other')) {
      MerchantMemoryService.learnMerchant(
        title,
        categoryId,
        isIncome: type == TransactionType.income,
      );
    }

    _react(CapybaraReaction.to(newTransaction, _transactions, DateTime.now()));
    invalidateCapybaraHealthCache();
    HapticFeedback.mediumImpact();
    _saveToStorage();
    notifyListeners();
  }

  /// The account for cash. The first withdrawal opens it.
  Account _cashAccount() {
    final known = _accounts.where((a) => a.type == AccountType.cash).firstOrNull;
    if (known != null) return known;
    final cash = Account(
      id: 'acc_${DateTime.now().microsecondsSinceEpoch}_${_txCounter++}',
      name: 'Наличные',
      bankName: 'Наличные',
      balance: 0,
      type: AccountType.cash,
      color: const Color(0xFF3E7C52),
    );
    _accounts.add(cash);
    return cash;
  }

  /// Cash taken from the card: it moves to the account for cash.
  void withdrawCash({
    required double amount,
    required DateTime date,
    required String accountId,
    String? id,
    String? note,
    bool isAutoBank = false,
  }) => addTransaction(
    id: id,
    title: MBankParserService.withdrawalTitle,
    amount: amount,
    date: date,
    type: TransactionType.transfer,
    categoryId: TransactionCategory.transfer.id,
    accountId: accountId,
    toAccountId: _cashAccount().id,
    note: note,
    isAutoBank: isAutoBank,
  );

  /// What was told in words, in the app or without opening it.
  void recordPhrase(PhraseEntry entry, {required String id, String? chosenCategory, String? note}) {
    final account = _accounts.where((a) => a.id == entry.accountId).firstOrNull ?? _accounts.first;
    if (entry.isWithdrawal) {
      return withdrawCash(id: id, amount: entry.amount, date: entry.date, accountId: account.id, note: note);
    }
    final category = chosenCategory ?? entry.categoryId;
    addTransaction(
      id: id,
      title: entry.title,
      amount: entry.amount,
      date: entry.date,
      type: entry.type,
      categoryId: getCategoryById(category) != null
          ? category
          : entry.isIncome
          ? 'cat_other_income'
          : 'cat_other_expense',
      accountId: account.id,
      note: note,
    );
    if (chosenCategory != null) {
      MerchantMemoryService.learnMerchant(entry.title, chosenCategory, isIncome: entry.isIncome);
    }
  }

  /// A phrase from the shade of the phone, from Siri or from the watch.
  BankEventResult _importPhrase(Map<String, dynamic> event) {
    final eventId = event['eventId'] as String? ?? '';
    final amount = (event['amount'] as num?)?.toDouble() ?? 0;
    if (eventId.isEmpty || amount <= 0) return const BankEventResult(BankEventOutcome.ignored);
    final type = TransactionType.values.asNameMap()[event['type']] ?? TransactionType.expense;
    final entry = PhraseEntry(
      title: event['title'] as String? ?? 'Расход',
      amount: amount,
      type: type,
      categoryId: event['categoryId'] as String? ?? 'cat_other_expense',
      accountId: event['accountId'] as String?,
      date: DateTime.fromMillisecondsSinceEpoch(
        (event['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
    final parsed = ParsedMBankNotification(
      amount: amount,
      type: type,
      title: entry.title,
      categoryId: entry.categoryId,
      rawText: event['body'] as String? ?? '',
      timestamp: entry.date,
    );
    if (_isBankEventRecorded(eventId)) return BankEventResult(BankEventOutcome.duplicate, parsed);
    recordPhrase(
      entry,
      id: _bankTxId(eventId),
      chosenCategory: event['isChosen'] == true ? entry.categoryId : null,
      note: event['from'] == 'widget' ? tr('Записано с виджета') : tr('Записано фразой: {0}', [parsed.rawText]),
    );
    return BankEventResult(BankEventOutcome.added, parsed);
  }

  /// The bank did not say that an expense was a withdrawal, but the person did.
  bool turnIntoWithdrawal(String id) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) return false;
    final tx = _transactions[index];
    final cash = _cashAccount();
    if (tx.type != TransactionType.expense || tx.accountId == cash.id) return false;
    _transactions[index] = Transaction(
      id: tx.id,
      title: MBankParserService.withdrawalTitle,
      amount: tx.amount,
      date: tx.date,
      type: TransactionType.transfer,
      categoryId: TransactionCategory.transfer.id,
      accountId: tx.accountId,
      toAccountId: cash.id,
      note: tx.note,
      comment: tx.comment,
    );
    // The card has paid already.
    if (!_isFromStatement(tx)) cash.balance += tx.amount;
    _transfersChanged();
    return true;
  }

  /// Takes [turnIntoWithdrawal] of [expense] back.
  void undoWithdrawal(Transaction expense) {
    final index = _transactions.indexWhere((t) => t.id == expense.id);
    if (index == -1) return;
    final now = _transactions[index];
    if (now.type != TransactionType.transfer || now.toAccountId == null) return;
    if (!_isFromStatement(now)) getAccountById(now.toAccountId!)?.balance -= now.amount;
    _transactions[index] = expense;
    _transfersChanged();
  }

  /// Marks that [amount] of a debt came back. With an account the money is
  /// written down there as well.
  void payDebt(Debt debt, double amount, {String? accountId}) {
    String? id;
    if (accountId != null) {
      id = newTransactionId();
      _addDebtMoney(debt, amount, accountId, id: id, isGivenBack: true);
    }
    debts.pay(debt.id, amount, transactionId: id);
  }

  /// Writes down a debt. With an account the money that was given or taken is
  /// written down there as well.
  Debt addDebt({
    required String person,
    required double amount,
    required bool isMine,
    DateTime? due,
    String note = '',
    String? accountId,
  }) {
    final id = accountId == null ? null : newTransactionId();
    final debt = debts.add(person: person, amount: amount, isMine: isMine, due: due, note: note, transactionId: id);
    if (accountId != null) _addDebtMoney(debt, amount, accountId, id: id);
    return debt;
  }

  void _addDebtMoney(Debt debt, double amount, String accountId, {String? id, bool isGivenBack = false}) {
    final isIncome = debt.isMine != isGivenBack;
    addTransaction(
      id: id,
      title: '${isGivenBack ? tr('Возврат долга') : tr('Долг')}: ${debt.person}',
      amount: amount,
      date: DateTime.now(),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      categoryId: isIncome ? 'cat_other_income' : 'cat_other_expense',
      accountId: accountId,
    );
  }

  /// Moves the "change" of a manual expense into the first savings goal.
  void _applySmartRoundUp(double amount, String accountId, DateTime date) {
    _lastRoundUpAmount = null;
    _lastRoundUpGoalTitle = null;
    if (!_smartRoundUpEnabled || _smartRoundUpStep <= 0 || _savingsGoals.isEmpty) {
      return;
    }

    final rounded = (amount / _smartRoundUpStep).ceil() * _smartRoundUpStep;
    final change = double.parse((rounded - amount).toStringAsFixed(2));
    final account = getAccountById(accountId);
    if (change <= 0 || account == null || account.balance < change) return;

    final goal = _savingsGoals.first;
    account.balance -= change;
    _putInto(0, change);
    _insertTransaction(
      Transaction(
        id: newTransactionId(),
        title: 'Округление: ${goal.title}',
        amount: change,
        date: date,
        type: TransactionType.expense,
        categoryId: savingsCategoryId,
        accountId: accountId,
        toAccountId: goal.id,
        note: tr('Сдача с расхода отложена в копилку'),
      ),
    );
    _lastRoundUpAmount = change;
    _lastRoundUpGoalTitle = goal.title;
  }

  /// Deposits to a goal are expenses whose [Transaction.toAccountId] is the goal.
  /// Deleting or restoring one has to move the goal progress as well.
  void _shiftGoalProgress(Transaction tx, {required bool isRemoved}) {
    if (tx.type != TransactionType.expense || tx.toAccountId == null) return;
    final index = _savingsGoals.indexWhere((g) => g.id == tx.toAccountId);
    if (index == -1) return;
    final goal = _savingsGoals[index];
    final shifted = goal.currentAmount + (isRemoved ? -tx.amount : tx.amount);
    _savingsGoals[index] = goal.copyWith(
      currentAmount: shifted < 0 ? 0.0 : shifted,
    );
  }

  /// Applies [delta] som of [tx] to its accounts: a positive value repeats the
  /// transaction, a negative one takes it back.
  void _shiftBalances(Transaction tx, double delta) {
    if (_isFromStatement(tx)) return;
    final from = tx.type == TransactionType.income ? delta : -delta;
    if (tx.type == TransactionType.transfer && tx.toAccountId == null) return;
    final account = getAccountById(tx.accountId);
    if (account != null && !_isInBankBalance(tx, account.id)) {
      _shift(account, from, isBank: _isFromBank(tx));
    }
    if (tx.type == TransactionType.transfer) {
      final to = getAccountById(tx.toAccountId!);
      if (to != null) _shift(to, delta, isBank: false);
    }
  }

  // ---- What the bank says about its balance ----

  /// When the bank itself last told the balance of an account. Its payments
  /// before that moment are in the balance already.
  Map<String, DateTime> _bankBalanceAt = {};

  /// How much more the bank has taken from an account than the app knew to be
  /// there. The balance shows zero then: a card does not go below it, the app
  /// has just not seen the money come.
  Map<String, double> _overspent = {};

  /// The last change of a balance read from the bank, by the account.
  final Map<String, ({double change, DateTime at})> _bankJumps = {};

  static const String _bankBalanceAtKey = 'arc_bank_balance_at';
  static const String _overspentKey = 'arc_overspent';

  /// The balance of the account is not known until the bank or the person tells it.
  bool isBalanceUnsure(String accountId) => _overspent.containsKey(accountId);

  /// Payments reported by a bank, not the phrases and sums told by the person.
  static bool _isFromBank(Transaction tx) =>
      tx.id.startsWith('bank_') && !tx.id.startsWith('bank_phrase_') && !tx.id.startsWith('bank_sheet_');

  bool _isInBankBalance(Transaction tx, String accountId) {
    final at = _bankBalanceAt[accountId];
    return at != null && _isFromBank(tx) && tx.date.isBefore(at);
  }

  void _shift(Account account, double delta, {required bool isBank}) {
    final missing = _overspent.remove(account.id);
    final next = account.balance - (missing ?? 0) + delta;
    final isBelow = next < -0.005 && account.balance >= 0 && (isBank || missing != null);
    if (isBelow) _overspent[account.id] = -next;
    account.balance = isBelow ? 0 : next;
  }

  /// The push of a payment may come after the balance was read from the screen
  /// of the bank: then the balance has just changed by the same sum.
  void _countLatePush(Transaction tx, String accountId) {
    final jump = _bankJumps[accountId];
    final change = tx.type == TransactionType.income ? tx.amount : -tx.amount;
    if (jump == null || (jump.change - change).abs() > 0.005) return;
    final wait = tx.date.difference(jump.at);
    if (wait.isNegative || wait > const Duration(minutes: 10)) return;
    _bankJumps.remove(accountId);
    _bankBalanceAt[accountId] = tx.date.add(_moment);
  }

  /// The clock of the messages. A payment that names the balance is in it.
  static const Duration _moment = Duration(milliseconds: 1);

  /// The balance told by the bank or by the person, true [at] that moment.
  void _stateBalance(Account account, double balance, DateTime at) {
    account.balance = balance;
    _overspent.remove(account.id);
    _bankBalanceAt[account.id] = DateTime.fromMillisecondsSinceEpoch(at.millisecondsSinceEpoch);
  }

  void _loadBankBalances(SharedPreferences prefs) {
    Map<String, num> read(String key) =>
        (jsonDecode(prefs.getString(key) ?? '{}') as Map).cast<String, num>();
    _bankBalanceAt = {
      for (final e in read(_bankBalanceAtKey).entries) e.key: DateTime.fromMillisecondsSinceEpoch(e.value.toInt()),
    };
    _overspent = {for (final e in read(_overspentKey).entries) e.key: e.value.toDouble()};
    // Earlier versions took the payments of the bank from a balance they did not know.
    for (final account in _accounts) {
      if (account.balance < 0 &&
          !_bankBalanceAt.containsKey(account.id) &&
          _transactions.any((t) => t.accountId == account.id && _isFromBank(t))) {
        _overspent[account.id] = -account.balance;
        account.balance = 0;
      }
    }
  }

  /// Corrects the amount of a recorded transaction together with the account
  /// balance and, for a deposit, the savings goal.
  bool updateTransactionAmount(String id, double newAmount) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1 || !newAmount.isFinite || newAmount <= 0) return false;

    final tx = _transactions[index];
    final updated = tx.copyWith(amount: newAmount);
    _shiftBalances(tx, newAmount - tx.amount);
    _shiftGoalProgress(tx, isRemoved: true);
    _shiftGoalProgress(updated, isRemoved: false);
    _transactions[index] = updated;

    invalidateCapybaraHealthCache();
    _saveToStorage();
    notifyListeners();
    return true;
  }

  /// Saves the text of the person. An empty one removes it.
  bool updateTransactionComment(String id, String comment) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) return false;
    _transactions[index] = _transactions[index].copyWith(comment: comment.trim());
    _saveToStorage();
    notifyListeners();
    return true;
  }

  /// Path to the photo of a transaction, or null.
  String? photoOf(String transactionId) => AttachmentService.pathOf(transactionId);

  /// Copies the photo from [sourcePath], or removes the photo when it is null.
  Future<bool> setTransactionPhoto(String id, String? sourcePath) async {
    var isDone = true;
    if (sourcePath == null) {
      await AttachmentService.remove(id);
    } else {
      isDone = await AttachmentService.save(id, sourcePath);
    }
    if (!_isDisposed) notifyListeners();
    return isDone;
  }

  /// Moves a payment to the account it was really made from. The card named in
  /// it belongs to that account from now on, and its other payments go along.
  /// Returns how many of them did, or null when nothing was moved.
  int? moveToAccount(String transactionId, String accountId) {
    final tx = _transactions.where((t) => t.id == transactionId).firstOrNull;
    if (tx == null || tx.type == TransactionType.transfer || getAccountById(accountId) == null) return null;
    final card = _cardOf(tx);
    _putOn(tx, accountId);
    var moved = 0;
    if (card != null) {
      _cardAccounts[card] = accountId;
      for (final other in _transactions.toList()) {
        if (other.id == tx.id || other.accountId != tx.accountId || other.type == TransactionType.transfer) continue;
        if (_cardOf(other) != card) continue;
        _putOn(other, accountId);
        moved++;
      }
    }
    invalidateCapybaraHealthCache();
    _saveToStorage();
    notifyListeners();
    return moved;
  }

  void _putOn(Transaction tx, String accountId) {
    final index = _transactions.indexWhere((t) => t.id == tx.id);
    if (index == -1 || tx.accountId == accountId) return;
    final moved = tx.copyWith(accountId: accountId);
    _shiftBalances(tx, -tx.amount);
    _shiftBalances(moved, moved.amount);
    _transactions[index] = moved;
  }

  /// The card named in the message of the bank.
  static String? _cardOf(Transaction tx) =>
      _isFromBank(tx) && tx.note != null ? MBankParserService.cardIn(tx.note!) : null;

  /// Cards the person has put on an account: the digits and the account.
  Map<String, String> _cardAccounts = {};
  static const String _cardAccountsKey = 'arc_card_accounts';
  static const String _walletRepairKey = 'arc_wallet_payments_repaired';

  static final RegExp _walletCard = RegExp(r'с карты ([^.\n]{2,30}?)\s*[•*·]{2}\s?\d{4}');

  /// Earlier versions put the payments of Google Wallet with an unknown card on
  /// the first account, although the name of the card has the bank in it.
  bool _repairWalletPayments() {
    var isAny = false;
    for (final tx in _transactions.toList()) {
      if (tx.type != TransactionType.expense || !_isFromBank(tx)) continue;
      final bank = Bank.of(_walletCard.firstMatch(tx.note ?? '')?.group(1));
      if (bank == null || Bank.of(getAccountById(tx.accountId)?.bankName) == bank || _isBankHidden(bank)) continue;
      final index = _findBankAccount(bank, _cardOf(tx), isPayment: true);
      if (index == -1) continue;
      _putOn(tx, _accounts[index].id);
      isAny = true;
    }
    return isAny;
  }

  /// Moves a transaction to another category and remembers it for this shop.
  bool updateTransactionCategory(String transactionId, String newCategoryId) {
    final idx = _transactions.indexWhere((t) => t.id == transactionId);
    if (idx == -1 || getCategoryById(newCategoryId) == null) return false;
    final tx = _transactions[idx];
    final updated = tx.copyWith(categoryId: newCategoryId);
    _shiftGoalProgress(tx, isRemoved: true);
    _shiftGoalProgress(updated, isRemoved: false);
    _transactions[idx] = updated;
    MerchantMemoryService.learnMerchant(
      tx.title,
      newCategoryId,
      isIncome: tx.type == TransactionType.income,
    );
    invalidateCapybaraHealthCache();
    _saveToStorage();
    notifyListeners();
    return true;
  }

  /// The payment of a receipt, when a bank has already told about it.
  Transaction? paymentOfReceipt(double total, DateTime date) => _transactions
      .where((t) =>
          t.type == TransactionType.expense &&
          (t.amount - total).abs() < 0.01 &&
          t.date.difference(date).inHours.abs() < 36 &&
          photoOf(t.id) == null)
      .firstOrNull;

  /// Other payments to the shop of this one that stand in another category.
  List<Transaction> strayPayments(String transactionId, String categoryId) {
    final tx = _transactions.where((t) => t.id == transactionId).firstOrNull;
    if (tx == null || tx.type != TransactionType.expense) return const [];
    final words = MerchantMemoryService.wordsOf(tx.title);
    if (words.isEmpty) return const [];
    return [
      for (final t in _transactions)
        if (t.id != transactionId &&
            t.type == tx.type &&
            t.categoryId != categoryId &&
            MerchantMemoryService.isSameShop(t.title, tx.title))
          t,
    ];
  }

  int moveStrayPayments(String transactionId, String categoryId) {
    final ids = {for (final t in strayPayments(transactionId, categoryId)) t.id};
    if (ids.isEmpty || getCategoryById(categoryId) == null) return 0;
    for (var i = 0; i < _transactions.length; i++) {
      final old = _transactions[i];
      if (!ids.contains(old.id)) continue;
      final moved = old.copyWith(categoryId: categoryId);
      _shiftGoalProgress(old, isRemoved: true);
      _shiftGoalProgress(moved, isRemoved: false);
      _transactions[i] = moved;
    }
    invalidateCapybaraHealthCache();
    _saveToStorage();
    notifyListeners();
    return ids.length;
  }

  void toggleSmartRoundUp(bool value) {
    _smartRoundUpEnabled = value;
    SharedPreferences.getInstance().then((prefs) {
      prefs.setBool('arc_smart_round_up_enabled', value);
      prefs.setBool('rounding_enabled', value);
    }).catchError((_) {});
    _saveToStorage();
    notifyListeners();
  }

  static const double capybaraFilterThreshold = 50.0;

  /// Stands in for the goal in sentences like «накопить на …».
  static const String noGoalTitle = 'свою цель';

  void toggleCapybaraFilter(bool value) {
    _capybaraFilterEnabled = value;
    final dreamGoal = _savingsGoals.isNotEmpty ? _savingsGoals.first.title : noGoalTitle;
    final remaining = _savingsGoals.isNotEmpty
        ? (_savingsGoals.first.targetAmount - _savingsGoals.first.currentAmount).clamp(0.0, 99999999.0)
        : 0.0;
    WidgetLaunchService.syncCapybaraFilterConfig(
      enabled: value,
      threshold: capybaraFilterThreshold,
      dreamGoal: dreamGoal,
      remainingGoal: remaining,
    );
    _saveToStorage();
    notifyListeners();
  }

  void toggleFloatingCapy(bool value) {
    _floatingCapyEnabled = value;
    WidgetLaunchService.syncFloatingCapyConfig(enabled: value);
    _saveToStorage();
    notifyListeners();
  }

  void toggleCapybaraWidget(bool value) {
    _capybaraWidgetEnabled = value;
    SharedPreferences.getInstance().then((prefs) {
      prefs.setBool('arc_capybara_widget_enabled', value);
    }).catchError((_) {});
    _saveToStorage();
    notifyListeners();
  }

  void setSmartRoundUpStep(int step) {
    _smartRoundUpStep = step;
    _saveToStorage();
    notifyListeners();
  }

  void clearLastRoundUp() {
    _lastRoundUpAmount = null;
    _lastRoundUpGoalTitle = null;
    notifyListeners();
  }

  void completeWorkoutPenalty() {
    if (_activeWorkoutPenalty != null) {
      _winterShields++;
      _activeWorkoutPenalty = null;
      HapticFeedback.heavyImpact();
      _saveToStorage();
      notifyListeners();
    }
  }

  void dismissWorkoutPenalty() {
    _activeWorkoutPenalty = null;
    _saveToStorage();
    notifyListeners();
  }

  void deleteTransaction(String id, {bool moveToArchive = true}) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) return;

    final tx = _transactions[index];

    _shiftBalances(tx, -tx.amount);
    _shiftGoalProgress(tx, isRemoved: true);
    _transactions.removeAt(index);
    debts.forgetTransaction(tx.id);
    invalidateCapybaraHealthCache();
    if (moveToArchive) {
      _archivedTransactions.removeWhere((t) => t.id == tx.id);
      _archivedTransactions.insert(0, tx);
    }
    HapticFeedback.mediumImpact();
    _saveToStorage();
    notifyListeners();
  }

  /// Restores an archived/deleted transaction back to active history,
  /// re-applying its financial balance change to the corresponding account.
  void restoreTransaction(String id) {
    final index = _archivedTransactions.indexWhere((t) => t.id == id);
    if (index == -1) return;

    final tx = _archivedTransactions[index];

    // Find account to re-apply balance impact
    int accIndex = _accounts.indexWhere((a) => a.id == tx.accountId);
    if (accIndex == -1 && _accounts.isNotEmpty) {
      accIndex = 0; // fallback if account was removed
    }

    if (accIndex != -1) _shiftBalances(tx.copyWith(accountId: _accounts[accIndex].id), tx.amount);

    _shiftGoalProgress(tx, isRemoved: false);
    _archivedTransactions.removeAt(index);
    _insertTransaction(tx);
    invalidateCapybaraHealthCache();
    HapticFeedback.mediumImpact();
    _saveToStorage();
    notifyListeners();
  }

  /// Permanently removes a transaction from archive (cannot be restored)
  void permanentlyDeleteTransaction(String id) {
    _archivedTransactions.removeWhere((t) => t.id == id);
    AttachmentService.remove(id);
    HapticFeedback.selectionClick();
    _saveToStorage();
    notifyListeners();
  }

  /// Completely empties the archive of deleted transactions
  void clearArchive() {
    for (final tx in _archivedTransactions) {
      AttachmentService.remove(tx.id);
    }
    _archivedTransactions.clear();
    HapticFeedback.heavyImpact();
    _saveToStorage();
    notifyListeners();
  }

  // Savings Goals & Winter Arc Streak Actions
  void _putInto(int index, double amount) {
    final goal = _savingsGoals[index];
    final fuller = goal.copyWith(currentAmount: goal.currentAmount + amount);
    _savingsGoals[index] = fuller;
    if (fuller.isCompleted && !goal.isCompleted) _react(CapybaraReaction.joy);
  }

  /// When [goal] is reached at the pace of the last months, null while unknown.
  GoalPace? paceOf(SavingsGoal goal) => GoalPace.of(goal, _transactions, DateTime.now());

  void editSavingsGoal(
    String id, {
    required String title,
    required double targetAmount,
    required GoalPicture picture,
  }) {
    final index = _savingsGoals.indexWhere((g) => g.id == id);
    if (index == -1) return;
    _savingsGoals[index] = _savingsGoals[index].copyWith(
      title: title,
      targetAmount: targetAmount,
      picture: picture,
    );
    _saveToStorage();
    notifyListeners();
  }

  /// The records of what was put aside stay among the operations.
  void deleteSavingsGoal(String id) {
    _savingsGoals.removeWhere((g) => g.id == id);
    _saveToStorage();
    notifyListeners();
  }

  bool depositToGoal({
    required String goalId,
    required double amount,
    required String fromAccountId,
  }) {
    final goalIndex = _savingsGoals.indexWhere((g) => g.id == goalId);
    final accIndex = _accounts.indexWhere((a) => a.id == fromAccountId);
    if (goalIndex == -1 || accIndex == -1) return false;

    // Check if account has sufficient funds
    if (_accounts[accIndex].balance < amount) {
      HapticFeedback.heavyImpact();
      return false;
    }

    _accounts[accIndex].balance -= amount;
    final current = _savingsGoals[goalIndex];
    _putInto(goalIndex, amount);

    _transactions.insert(
      0,
      Transaction(
        id: newTransactionId(),
        title: 'Копилка: ${current.title}',
        amount: amount,
        date: DateTime.now(),
        type: TransactionType.expense,
        categoryId: savingsCategoryId,
        accountId: fromAccountId,
        toAccountId: goalId,
        note: tr('Пополнение цели'),
      ),
    );

    HapticFeedback.mediumImpact();
    _saveToStorage();
    notifyListeners();
    return true;
  }

  void addSavingsGoal({
    required String title,
    required double targetAmount,
    required IconData icon,
    required Color color,
    GoalPicture? picture,
  }) {
    _savingsGoals.add(
      SavingsGoal(
        id: 'goal_${DateTime.now().millisecondsSinceEpoch}',
        title: title,
        targetAmount: targetAmount,
        currentAmount: 0.0,
        icon: icon,
        color: color,
        targetDate: DateTime.now().add(const Duration(days: 60)),
        picture: picture,
      ),
    );
    HapticFeedback.mediumImpact();
    _saveToStorage();
    notifyListeners();
  }

  void incrementStreak() => checkInWinterDay(force: true);

  void duplicateTransaction(Transaction tx) {
    addTransaction(
      title: tx.title,
      amount: tx.amount,
      date: DateTime.now(),
      type: tx.type,
      categoryId: tx.categoryId,
      accountId: tx.accountId,
      toAccountId: tx.toAccountId,
      note: tx.note,
    );
  }

  void executeShortcut(QuickPaymentShortcut shortcut) {
    addTransaction(
      title: shortcut.title,
      amount: shortcut.amount,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: shortcut.categoryId,
      accountId: shortcut.accountId,
      note: tr('Быстрый 1-тап платеж'),
    );
  }

  // Custom Categories Management
  void addCategory({
    required String name,
    required IconData icon,
    required Color color,
    required TransactionType type,
  }) {
    final newCategory = TransactionCategory(
      id: 'cat_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      icon: icon,
      color: color,
      type: type,
    );
    _categories.add(newCategory);
    _saveToStorage();
    notifyListeners();
  }

  void deleteCategory(String id) {
    _categories.removeWhere((c) => c.id == id);
    _saveToStorage();
    notifyListeners();
  }

  void _updateQuickShortcutsWithRecentExpense({
    required String title,
    required double amount,
    required String categoryId,
    required String accountId,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty || amount <= 0) return;

    final existingIdx = _quickShortcuts.indexWhere(
      (s) => s.title.toLowerCase().trim() == cleanTitle.toLowerCase(),
    );

    final cat = getCategoryById(categoryId);
    final icon = cat?.icon ?? Icons.bolt_rounded;
    final color = cat?.color ?? const Color(0xFFF0B04A);

    if (existingIdx != -1) {
      final existing = _quickShortcuts.removeAt(existingIdx);
      _quickShortcuts.insert(
        0,
        existing.copyWith(
          amount: amount,
          categoryId: categoryId,
          accountId: accountId,
          icon: icon,
          color: color,
        ),
      );
    } else {
      _quickShortcuts.insert(
        0,
        QuickPaymentShortcut(
          id: 'q_last_${DateTime.now().millisecondsSinceEpoch}',
          title: cleanTitle,
          amount: amount,
          categoryId: categoryId,
          accountId: accountId,
          icon: icon,
          color: color,
        ),
      );
      if (_quickShortcuts.length > 10) {
        _quickShortcuts = _quickShortcuts.sublist(0, 10);
      }
    }
  }

  // Quick Payment Shortcuts Actions
  void addQuickShortcut({
    required String title,
    required double amount,
    required String categoryId,
    required String accountId,
    required IconData icon,
    required Color color,
  }) {
    final shortcut = QuickPaymentShortcut(
      id: 'q_${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      amount: amount,
      categoryId: categoryId,
      accountId: accountId,
      icon: icon,
      color: color,
    );
    _quickShortcuts.insert(0, shortcut);
    _saveToStorage();
    notifyListeners();
  }

  void deleteQuickShortcut(String id) {
    _quickShortcuts.removeWhere((q) => q.id == id);
    _saveToStorage();
    notifyListeners();
  }

  /// Returns the id, to undo it.
  String executeQuickShortcut(QuickPaymentShortcut shortcut) {
    final id = newTransactionId();
    addTransaction(
      id: id,
      title: shortcut.title,
      amount: shortcut.amount,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: shortcut.categoryId,
      accountId: shortcut.accountId,
      note: tr('Быстрый 1-тап платеж'),
    );
    return id;
  }

  // Recurring Payments Actions
  void addRecurringPayment({
    required String title,
    required double amount,
    required RecurringFrequency frequency,
    required String categoryId,
    required String accountId,
    required DateTime nextDueDate,
    String? note,
    IconData? icon,
  }) {
    final payment = RecurringPayment(
      id: 'rec_${DateTime.now().microsecondsSinceEpoch}',
      title: title,
      amount: amount,
      frequency: frequency,
      categoryId: categoryId,
      accountId: accountId,
      nextDueDate: nextDueDate,
      note: note,
      customIcon: icon,
    );
    _recurringPayments.add(payment);
    _saveToStorage();
    notifyListeners();
  }

  /// A payment goes to a debt or to a subscription when it is about them. For
  /// what came from a bank, not for what is written by hand.
  Debt? noteImported(Transaction tx) {
    if (tx.type == TransactionType.expense) _noteCharge(tx);
    return debts.settleWith(tx);
  }

  /// The bank has taken the money of a subscription: the next one is in a month.
  void _noteCharge(Transaction tx) {
    for (final p in _recurringPayments) {
      final early = switch (p.frequency) {
        RecurringFrequency.daily => 0,
        RecurringFrequency.weekly => 2,
        _ => 7,
      };
      if (tx.date.isBefore(p.nextDueDate.subtract(Duration(days: early)))) continue;
      if ((tx.amount - p.amount).abs() > p.amount * 0.1) continue;
      if (!SubscriptionFinder.isSame(p.title, tx.title)) continue;
      do {
        p.nextDueDate = p.frequency.computeNextDate(p.nextDueDate, anchorDay: p.anchorDay);
      } while (!p.nextDueDate.isAfter(tx.date));
      _saveToStorage();
      notifyListeners();
      return;
    }
  }

  static const String _ignoredSubscriptionsKey = 'arc_ignored_subscriptions';
  static const String _toldSubscriptionsKey = 'arc_told_subscriptions';
  Set<String> _ignoredSubscriptions = {};
  Set<String> _toldSubscriptions = {};
  List<FoundSubscription>? _found;

  /// The same sum every month that is not among the regular payments.
  List<FoundSubscription> get foundSubscriptions => _found ??= SubscriptionFinder.find(
    _transactions,
    known: _recurringPayments,
    now: DateTime.now(),
    ignored: _ignoredSubscriptions,
  );

  /// A found one the person has not been told about. Gives each only once.
  FoundSubscription? takeNewSubscription() {
    final found = foundSubscriptions.where((f) => !_toldSubscriptions.contains(f.key)).firstOrNull;
    if (found == null) return null;
    _toldSubscriptions.add(found.key);
    _saveToStorage();
    return found;
  }

  void addFoundSubscription(FoundSubscription found) => addRecurringPayment(
    title: found.title,
    amount: found.amount,
    frequency: RecurringFrequency.monthly,
    categoryId: found.last.categoryId,
    accountId: found.last.accountId,
    nextDueDate: found.nextDate,
  );

  void ignoreSubscription(FoundSubscription found) {
    _ignoredSubscriptions.add(found.key);
    _saveToStorage();
    notifyListeners();
  }

  /// What the name says about the category. Null when it says nothing.
  String? guessCategoryFor(String title, TransactionType type) {
    if (title.trim().isEmpty) return null;
    final guess = type == TransactionType.income
        ? MerchantMemoryService.learnedCategory(title, isIncome: true)
        : MerchantMemoryService.learnedCategory(title) ??
              MerchantMemoryService.guessCategory(title) ??
              SmartCategories.guess(title);
    return _categories.where((c) => c.type == type && c.id == guess).firstOrNull?.id;
  }

  /// The category of a new payment, by its name.
  String expenseCategoryFor(String title) =>
      guessCategoryFor(title, TransactionType.expense) ??
      _categories.firstWhere((c) => c.type == TransactionType.expense).id;

  @override
  void notifyListeners() {
    _found = null;
    super.notifyListeners();
  }

  void toggleRecurringPayment(String id) {
    final index = _recurringPayments.indexWhere((r) => r.id == id);
    if (index != -1) {
      _recurringPayments[index].isActive = !_recurringPayments[index].isActive;
      _saveToStorage();
      notifyListeners();
    }
  }

  void deleteRecurringPayment(String id) {
    _recurringPayments.removeWhere((r) => r.id == id);
    _saveToStorage();
    notifyListeners();
  }

  void payRecurringNow(String id) {
    final index = _recurringPayments.indexWhere((r) => r.id == id);
    if (index == -1) return;

    final item = _recurringPayments[index];

    addTransaction(
      title: 'Регулярный платеж: ${item.title}',
      amount: item.amount,
      date: DateTime.now(),
      type: TransactionType.expense,
      categoryId: item.categoryId,
      accountId: item.accountId,
      note: tr('Оплата подписки ({0})', [item.frequency.label]),
    );

    item.nextDueDate = item.frequency.computeNextDate(
      item.nextDueDate,
      anchorDay: item.anchorDay,
    );
    _saveToStorage();
    notifyListeners();
  }

  // Account & Bank Actions
  void updateAccountBalance(String id, double newBalance) {
    final index = _accounts.indexWhere((a) => a.id == id);
    if (index != -1) {
      _stateBalance(_accounts[index], newBalance, DateTime.now());
      _saveToStorage();
      notifyListeners();
    }
  }

  /// What the person changed by hand. An empty [lastDigits] removes the number.
  void editAccount(
    String id, {
    required String name,
    required String lastDigits,
    required Color color,
    double? balance,
    CardBackground? background,
    String? photo,
  }) {
    final index = _accounts.indexWhere((a) => a.id == id);
    if (index == -1) return;
    _accounts[index] = _accounts[index].copyWith(
      name: name,
      lastDigits: lastDigits,
      color: color,
      background: background,
    );
    if (balance != null) _stateBalance(_accounts[index], balance, DateTime.now());
    final photoId = _accounts[index].photoId;
    if (photo != null && background == CardBackground.photo) {
      setTransactionPhoto(photoId, photo);
    } else if (background != null && background != CardBackground.photo) {
      AttachmentService.remove(photoId);
    }
    _saveToStorage();
    notifyListeners();
  }

  /// Whether a balance of [bankName] without a card number fits several
  /// accounts, so it is not known which one to change.
  bool isAccountUnclear(String bankName) {
    final bank = Bank.of(bankName);
    final own = _accounts.where((a) => Bank.of(a.bankName) == bank);
    return bank != null && own.length > 1 && own.where((a) => a.lastDigits?.isEmpty ?? true).length != 1;
  }

  void addAccount({
    required String name,
    String bankName = 'Банк',
    String? lastDigits,
    required double initialBalance,
    required AccountType type,
    required Color color,
    String currency = 'сом',
  }) {
    final newAcc = Account(
      id: 'acc_${DateTime.now().microsecondsSinceEpoch}_${_txCounter++}',
      name: name,
      bankName: bankName,
      lastDigits: lastDigits,
      balance: initialBalance,
      currency: currency,
      type: type,
      color: color,
    );
    _accounts.add(newAcc);
    final bank = Bank.of(bankName);
    if (bank != null) {
      _hiddenAccounts.removeWhere((key) => key.startsWith('${bank.name}|'));
    }
    _saveToStorage();
    notifyListeners();
  }

  /// Sets the monthly limit of a category. Zero removes it.
  void updateBudget(String categoryId, double limit) {
    if (limit <= 0) {
      _budgets.removeWhere((b) => b.categoryId == categoryId);
      invalidateCapybaraHealthCache();
      _saveToStorage();
      notifyListeners();
      return;
    }
    final index = _budgets.indexWhere((b) => b.categoryId == categoryId);
    if (index != -1) {
      _budgets[index] = _budgets[index].copyWith(monthlyLimit: limit);
    } else {
      _budgets.add(CategoryBudget(categoryId: categoryId, monthlyLimit: limit));
    }
    _saveToStorage();
    notifyListeners();
  }

  // Winter Arc Protocol Logic
  DateTime? _lastWinterCheckInDate;
  int _winterShields = 1;

  DateTime? get lastWinterCheckInDate => _lastWinterCheckInDate;
  int get winterShields => _winterShields;
  int get winterArcTargetDays => 90;
  double get winterArcProgress => (_noSpendStreak / 90.0).clamp(0.0, 1.0);

  bool get isWinterCheckedToday {
    if (_lastWinterCheckInDate == null) return false;
    final now = DateTime.now();
    return _lastWinterCheckInDate!.year == now.year &&
        _lastWinterCheckInDate!.month == now.month &&
        _lastWinterCheckInDate!.day == now.day;
  }

  String get winterArcRankTitle {
    if (_noSpendStreak < 8) return tr('Начало');
    if (_noSpendStreak < 22) return tr('Фокус');
    if (_noSpendStreak < 61) return tr('Железная воля');
    return tr('Мастер зимы');
  }

  void checkInWinterDay({bool force = false}) {
    if (force || !isWinterCheckedToday) {
      _noSpendStreak++;
      _lastWinterCheckInDate = DateTime.now();
      _saveToStorage();
      notifyListeners();
    }
  }

  void useWinterShield() {
    if (_winterShields > 0) {
      _winterShields--;
      _lastWinterCheckInDate = DateTime.now();
      _saveToStorage();
      notifyListeners();
    }
  }

  void resetWinterStreak() {
    _noSpendStreak = 0;
    _lastWinterCheckInDate = null;
    HapticFeedback.heavyImpact();
    _saveToStorage();
    notifyListeners();
  }

  Future<void> resetAllData() async {
    _initData();
    _noSpendStreak = 0;
    _lastWinterCheckInDate = null;
    _winterShields = 1;
    _dailyDisciplineSteps = 0;
    _dailyDisciplineDate = null;
    _activeWorkoutPenalty = null;
    _selectedAccountId = null;
    invalidateCapybaraHealthCache();
    _savingsGoals = [];
    _payDays = {};
    _seenRug = '';
    _ignoredSubscriptions = {};
    _toldSubscriptions = {};
    debts.clear();
    envelopes.clear();
    await StorageService.clearAll();
    await AttachmentService.clear();
    _saveToStorage();
    notifyListeners();
  }

  // Daily 2-Step Discipline Habit Tracker
  int _dailyDisciplineSteps = 0;
  DateTime? _dailyDisciplineDate;

  int get dailyDisciplineSteps {
    final now = DateTime.now();
    if (_dailyDisciplineDate == null ||
        _dailyDisciplineDate!.year != now.year ||
        _dailyDisciplineDate!.month != now.month ||
        _dailyDisciplineDate!.day != now.day) {
      return 0;
    }
    return _dailyDisciplineSteps;
  }

  bool get isDailyDisciplineComplete => dailyDisciplineSteps >= 2;

  int completeNextDisciplineStep() {
    final now = DateTime.now();
    if (_dailyDisciplineDate == null ||
        _dailyDisciplineDate!.year != now.year ||
        _dailyDisciplineDate!.month != now.month ||
        _dailyDisciplineDate!.day != now.day) {
      _dailyDisciplineSteps = 0;
      _dailyDisciplineDate = now;
    }

    if (_dailyDisciplineSteps < 2) {
      _dailyDisciplineSteps++;
      _dailyDisciplineDate = now;
      if (_dailyDisciplineSteps == 2) {
        checkInWinterDay();
      }
      _saveToStorage();
      notifyListeners();
    }
    return _dailyDisciplineSteps;
  }

  // Capybara Health & Spending-Dependent States (Optimized with high-performance memoization)
  int? _cachedCapybaraHealth;
  DateTime? _lastCapybaraHealthCalcTime;

  void invalidateCapybaraHealthCache() {
    _cachedCapybaraHealth = null;
    _lastCapybaraHealthCalcTime = null;
  }

  int get capybaraHealth {
    final now = DateTime.now();
    if (_cachedCapybaraHealth != null &&
        _lastCapybaraHealthCalcTime != null &&
        now.difference(_lastCapybaraHealthCalcTime!).inMilliseconds < 1500) {
      return _cachedCapybaraHealth!;
    }

    int score = 80;
    // 1. Balance impact
    if (totalBalance <= 0) {
      score -= 45;
    } else if (totalBalance < 1000) {
      score -= 20;
    } else if (totalBalance > 20000) {
      score += 15;
    }

    // 2. Period cash flow (income vs expense)
    if (periodExpense > periodIncome && periodExpense > 0) {
      score -= 25;
    } else if (periodIncome > periodExpense && periodIncome > 0) {
      score += 15;
    }

    // 3. Today's rapid spending impact (single pass, early exit)
    int todayExpenseCount = 0;
    for (final t in _transactions) {
      if (t.type == TransactionType.expense &&
          t.date.year == now.year &&
          t.date.month == now.month &&
          t.date.day == now.day) {
        todayExpenseCount++;
        if (todayExpenseCount >= 3) {
          score -= 15;
          break;
        }
      }
    }

    // 4. Exceeded category budgets
    if (_budgets.isNotEmpty) {
      for (final b in _budgets) {
        if (b.monthlyLimit <= 0) continue;
        final spent = getMonthSpending(b.categoryId);
        if (spent > b.monthlyLimit) {
          score -= 20;
          break;
        }
      }
    }

    // 5. Discipline & streak bonus
    if (isDailyDisciplineComplete || isWinterCheckedToday) {
      score += 15;
    }
    if (_noSpendStreak >= 7) {
      score += 10;
    }

    final computed = score.clamp(5, 100);
    _cachedCapybaraHealth = computed;
    _lastCapybaraHealthCalcTime = now;
    return computed;
  }

  CapybaraMoodState get capybaraMood {
    final h = capybaraHealth;
    if (h >= 75) return CapybaraMoodState.zenHappy;
    if (h >= 50) return CapybaraMoodState.chillNormal;
    if (h >= 25) return CapybaraMoodState.shockedSpending;
    return CapybaraMoodState.bankruptSad;
  }

  bool get isCapybaraAlertState {
    return capybaraMood == CapybaraMoodState.shockedSpending ||
        capybaraMood == CapybaraMoodState.bankruptSad;
  }

  String get capybaraMoodTitle => switch (capybaraMood) {
    CapybaraMoodState.zenHappy => tr('Всё спокойно'),
    CapybaraMoodState.chillNormal => tr('В пределах нормы'),
    CapybaraMoodState.shockedSpending => tr('Много трат'),
    CapybaraMoodState.bankruptSad => tr('Денег почти нет'),
  };

  String get capybaraMoodComment => switch (capybaraMood) {
    CapybaraMoodState.zenHappy =>
      tr('Доходов хватает на расходы. Хороший момент, чтобы отложить часть.'),
    CapybaraMoodState.chillNormal =>
      tr('Расходы под контролем. Следите за лимитами, чтобы так и осталось.'),
    CapybaraMoodState.shockedSpending =>
      tr('Траты растут быстрее, чем обычно. Посмотрите в аналитике, на что '
          'уходит больше всего.'),
    CapybaraMoodState.bankruptSad =>
      tr('Расходы обогнали доходы. Отложите необязательные покупки до '
          'следующего поступления.'),
  };

  // Dream Savings ("Деньги на мечту")
  void depositToDreamGoal(double amount, {String? accountId}) {
    if (_savingsGoals.isEmpty) {
      final now = DateTime.now();
      _savingsGoals.add(
        SavingsGoal(
          id: 'goal_dream',
          title: 'Моя мечта',
          targetAmount: 50000.0,
          currentAmount: 0.0,
          icon: Icons.star_rounded,
          color: const Color(0xFF7FC4CE),
          targetDate: DateTime(now.year, now.month + 3, 1),
        ),
      );
    }

    final targetAccId =
        accountId ?? (_accounts.isNotEmpty ? _accounts.first.id : '');
    final goal = _savingsGoals.first;
    _putInto(0, amount);

    if (targetAccId.isNotEmpty) {
      addTransaction(
        title: 'Отложено на мечту: ${goal.title}',
        amount: amount,
        date: DateTime.now(),
        type: TransactionType.expense,
        categoryId: savingsCategoryId,
        accountId: targetAccId,
        toAccountId: goal.id,
        note: tr('Пополнение копилки мечты'),
      );
    }
    notifyListeners();
  }

  void _initData() {
    _categories = List.from(TransactionCategory.defaultCategories);

    _bankBalanceAt = {};
    _overspent = {};
    _bankJumps.clear();

    // Initial Banks / Accounts (clean start requested by user)
    _accounts = [
      Account(
        id: 'acc_mbank',
        name: 'MBank',
        bankName: 'MBank',
        balance: 0.0,
        currency: 'сом',
        type: AccountType.card,
        color: const Color(0xFF7FC4CE),
      ),
    ];

    // Quick Payment Shortcuts
    _quickShortcuts = [
      const QuickPaymentShortcut(
        id: 'q_transport_van',
        title: 'Маршрутка',
        amount: 25.0,
        categoryId: 'cat_transport',
        accountId: 'acc_mbank',
        icon: Icons.airport_shuttle_rounded,
        color: Color(0xFF7FC4CE),
      ),
      const QuickPaymentShortcut(
        id: 'q_coffee',
        title: 'Кофе',
        amount: 150.0,
        categoryId: 'cat_restaurants',
        accountId: 'acc_mbank',
        icon: Icons.coffee_rounded,
        color: Color(0xFFF0B04A),
      ),
    ];

    // The person sets the limits in the analytics.
    _budgets = [];

    final now = DateTime.now();

    _savingsGoals = [
      SavingsGoal(
        id: 'goal_dream',
        title: 'Моя мечта',
        targetAmount: 50000.0,
        currentAmount: 0.0,
        icon: Icons.star_rounded,
        color: const Color(0xFF7FC4CE),
        targetDate: DateTime(now.year, now.month + 3, 1),
      ),
    ];

    _recurringPayments = [];

    // Clean transactions list to start from scratch
    _transactions = [];
    _archivedTransactions = [];
  }

  bool _isStorageLoaded = false;
  bool get isStorageLoaded => _isStorageLoaded;

  Future<void> loadFromStorage() async {
    final data = await StorageService.loadAll();
    if (data != null) {
      if (data['accounts'] != null && (data['accounts'] as List).isNotEmpty) {
        _accounts = List<Account>.from(data['accounts']);
      }
      if (data['transactions'] != null) {
        _transactions = List<Transaction>.from(data['transactions']);
      }
      if (data['archivedTransactions'] != null) {
        _archivedTransactions = List<Transaction>.from(data['archivedTransactions']);
      }
      if (data['categories'] != null && (data['categories'] as List).isNotEmpty) {
        _categories = List<TransactionCategory>.from(data['categories']);
      }
      if (data['budgets'] != null) {
        _budgets = List<CategoryBudget>.from(data['budgets']);
      }
      if (data['savingsGoals'] != null) {
        _savingsGoals = List<SavingsGoal>.from(data['savingsGoals']);
      }
      if (data['recurringPayments'] != null) {
        _recurringPayments = List<RecurringPayment>.from(
          data['recurringPayments'],
        );
      }
      if (data['shortcuts'] != null) {
        _quickShortcuts = List<QuickPaymentShortcut>.from(data['shortcuts']);
      }
      _repairCategories();
      if (data['noSpendStreak'] != null) {
        _noSpendStreak = data['noSpendStreak'] as int;
      }
      if (data.containsKey('lastWinterCheckInDate')) {
        _lastWinterCheckInDate = data['lastWinterCheckInDate'] as DateTime?;
      }
      if (data['winterShields'] != null) {
        _winterShields = data['winterShields'] as int;
      }
    }

    await AttachmentService.init();
    await debts.load();
    await envelopes.load();
    await paymentWarnings.load();

    var isWalletRepaired = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _smartRoundUpEnabled = prefs.getBool('arc_smart_round_up_enabled') ??
          prefs.getBool('rounding_enabled') ??
          false;
      _smartRoundUpStep = prefs.getInt('arc_smart_round_up_step') ?? 100;
      _capybaraFilterEnabled = prefs.getBool('arc_capybara_filter_enabled') ?? true;
      _floatingCapyEnabled = prefs.getBool('arc_floating_capy_enabled') ?? false;
      _capybaraWidgetEnabled = prefs.getBool('arc_capybara_widget_enabled') ?? true;
      // Earlier versions gave the first account a made-up card number.
      final first = _accounts.indexWhere((a) => a.id == 'acc_mbank' && a.lastDigits == '4820');
      if (first != -1) _accounts[first] = _accounts[first].copyWith(lastDigits: '');
      _payDays = {for (final d in prefs.getStringList(_payDaysKey) ?? <String>[]) ?int.tryParse(d)};
      _seenRug = prefs.getString(_seenRugKey) ?? '';
      _ignoredSubscriptions = {...?prefs.getStringList(_ignoredSubscriptionsKey)};
      _toldSubscriptions = {...?prefs.getStringList(_toldSubscriptionsKey)};
      _hiddenAccounts = (prefs.getStringList(_hiddenAccountsKey) ?? []).toSet();
      _joinedBankEvents = (prefs.getStringList(_joinedKey) ?? []).toSet();
      _loadBankBalances(prefs);
      _cardAccounts = Map<String, String>.from(jsonDecode(prefs.getString(_cardAccountsKey) ?? '{}') as Map);
      isWalletRepaired = prefs.getBool(_walletRepairKey) ?? false;
      // Needed at once for queued payments in a foreign currency.
      _currencyRates = await NbkrRatesService.readCache();
      _dailyDisciplineSteps = prefs.getInt(_disciplineStepsKey) ?? 0;
      _dailyDisciplineDate = DateTime.tryParse(
        prefs.getString(_disciplineDateKey) ?? '',
      );
      final penaltyJson = prefs.getString(_penaltyKey);
      _activeWorkoutPenalty = penaltyJson == null
          ? null
          : WorkoutPenalty.fromMap(
              Map<String, dynamic>.from(jsonDecode(penaltyJson) as Map),
            );
    } catch (_) {}

    _isStorageLoaded = true;
    if (!isWalletRepaired && _repairWalletPayments()) _saveToStorage();
    _giveClothes();
    paymentWarnings.update(_recurringPayments, _accounts);
    notifyListeners();

    // If initial first boot on fresh device, persist default data
    if (data == null || data['needsSave'] == true) {
      _saveToStorage();
    }

    // Immediately keep Android native widgets up to date with loaded data
    WidgetLaunchService.syncBalanceToWidget(
      totalBalance,
      streak: _noSpendStreak,
      isWinterChecked: isWinterCheckedToday,
      lastWinterCheckIn: _lastWinterCheckInDate,
      accountName: activeAccountLabel,
      todaySpent: todaySpentLabel,
      spentToday: todayExpense,
      quickButtons: quickButtonsForWidget,
      allowance: widgetAllowance,
      left: moneyLeft,
    );
  }

  static const String _disciplineStepsKey = 'arc_daily_discipline_steps';
  static const String _disciplineDateKey = 'arc_daily_discipline_date';
  static const String _penaltyKey = 'arc_active_workout_penalty';

  /// Data saved by earlier versions may lack the savings category and refer to
  /// categories that never existed.
  void _repairCategories() {
    if (getCategoryById(savingsCategoryId) == null) {
      _categories.add(
        TransactionCategory.defaultCategories.firstWhere(
          (c) => c.id == savingsCategoryId,
        ),
      );
    }
    // Built-in categories used to share one amber colour.
    for (final builtIn in TransactionCategory.defaultCategories) {
      final i = _categories.indexWhere((c) => c.id == builtIn.id);
      if (i != -1) _categories[i] = builtIn;
    }
    for (var i = 0; i < _transactions.length; i++) {
      final tx = _transactions[i];
      final resolved = _resolveCategoryId(tx.categoryId, tx.type);
      if (resolved != tx.categoryId) {
        _transactions[i] = tx.copyWith(categoryId: resolved);
      }
    }
  }

  double get todayExpense {
    final now = DateTime.now();
    return _transactions
        .where((t) =>
            t.type == TransactionType.expense &&
            t.date.year == now.year &&
            t.date.month == now.month &&
            t.date.day == now.day)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  /// Shows the money on the home screen as it is now, or hides it.
  void syncWidgets() {
    if (!_isStorageLoaded) return;
    WidgetLaunchService.syncBalanceToWidget(
      totalBalance,
      streak: noSpendStreak,
      isWinterChecked: isWinterCheckedToday,
      lastWinterCheckIn: _lastWinterCheckInDate,
      accountName: activeAccountLabel,
      todaySpent: todaySpentLabel,
      spentToday: todayExpense,
      quickButtons: quickButtonsForWidget,
      allowance: widgetAllowance,
      left: moneyLeft,
    );
  }

  /// The set reminders keep their texts, so they get new ones when the language
  /// changes or the sums are hidden.
  void renewReminders() {
    debts.setReminders();
    if (_isStorageLoaded) paymentWarnings.update(_recurringPayments, _accounts);
  }

  void languageChanged() {
    renewReminders();
    _saveToStorage();
  }

  Future<void> warnAboutPayments(bool isOn) async {
    await paymentWarnings.setOn(isOn);
    notifyListeners();
    await paymentWarnings.update(_recurringPayments, _accounts);
  }

  ChargeOutlook outlookOf(RecurringPayment payment) => ChargeOutlook.of(payment, _recurringPayments, _accounts);

  String get todaySpentLabel {
    final exp = todayExpense;
    if (exp <= 0.0) {
      return tr('Сегодня без трат');
    }
    return tr('Сегодня −{0}', [CurrencyFormatter.shown(exp)]);
  }

  /// Records an event captured by the Android services. The live broadcast and
  /// the queue read after a restart carry the same event, so it is recognised
  /// by its `eventId` rather than by the amount.
  BankEventResult importBankEvent(Map<String, dynamic> event) {
    if (event['source'] == 'phrase') return _importPhrase(event);
    if (event['source'] == 'undo') {
      final id = _bankTxId('${event['target']}');
      if (_transactions.any((t) => t.id == id)) {
        _dropDebtsOf(id);
        deleteTransaction(id);
      }
      return const BankEventResult(BankEventOutcome.ignored);
    }
    if (event['source'] == 'category') {
      _takeChosenCategory(event);
      return const BankEventResult(BankEventOutcome.ignored);
    }
    if (event['source'] == 'debt') {
      _takeDebt(event);
      return const BankEventResult(BankEventOutcome.ignored);
    }
    var parsed = MBankParserService.fromEvent(event);
    if (parsed == null) return const BankEventResult(BankEventOutcome.ignored);

    final bank = MBankParserService.detectBank(event);
    final digits = parsed.cardLastDigits;
    if (parsed.isBalanceOnly) {
      final updated = updateScrapedBankBalance(
        bank?.name ?? '',
        parsed.balanceAfter ?? 0.0,
        digits: digits,
        isTrusted: true,
        at: parsed.timestamp,
      );
      return BankEventResult(
        updated ? BankEventOutcome.balanceUpdated : BankEventOutcome.ignored,
        parsed,
      );
    }

    final eventId = event['eventId'] as String?;
    final isVerification = event['status'] == 'VERIFIED_BY_PUSH';
    if (eventId != null && _isBankEventRecorded(eventId)) {
      if (!isVerification) {
        return BankEventResult(BankEventOutcome.duplicate, parsed);
      }
      _setBalance(_findBankAccount(bank, digits, isPayment: true), parsed.balanceAfter, at: parsed.timestamp.add(_moment));
      return BankEventResult(BankEventOutcome.verified, parsed);
    }

    // The balances are kept in som.
    String? original;
    if (parsed.currency != 'KGS') {
      final foreign = parsed;
      final rate = _currencyRates
          .where((r) => r.code == foreign.currency)
          .firstOrNull
          ?.officialRate;
      if (rate == null) return BankEventResult(BankEventOutcome.unknownRate, foreign);
      original = '${CurrencyFormatter.format(foreign.amount, currency: foreign.currency)} по курсу НБКР';
      parsed = foreign.copyWith(
        amount: (foreign.amount * rate * 100).roundToDouble() / 100,
        currency: 'KGS',
      );
    }

    final text = parsed.rawText;
    final isScreen =
        event['source'] == 'screen' || event['status'] == 'CONFIRMED_UI';
    final note = [
      ?original,
      if (event['source'] == 'quick_sheet')
        tr('Записано через кнопку поверх банка')
      else
        '${isScreen ? tr('Чек с экрана') : tr('Уведомление банка')}: $text',
    ].join('. ');

    if (_isBankHidden(bank)) {
      return BankEventResult(BankEventOutcome.ignored, parsed);
    }
    final added = addMBankAutoTransaction(
      title: parsed.title,
      amount: parsed.amount,
      type: parsed.type,
      categoryId: parsed.categoryId,
      note: note,
      balanceAfter: parsed.balanceAfter,
      date: parsed.timestamp,
      eventId: eventId,
      bankName: bank?.name,
      cardDigits: digits,
      // There the same payment may come twice, with different ids.
      isToldTwice: event['source'] == 'iphone',
    );
    final recorded = !added || eventId == null
        ? null
        : _transactions.where((t) => t.id == _bankTxId(eventId)).firstOrNull;
    return BankEventResult(
      added ? BankEventOutcome.added : BankEventOutcome.duplicate,
      parsed,
      recorded == null ? null : noteImported(recorded),
    );
  }

  /// The category was chosen in the island or in the notification. A payment
  /// that has become a transfer meanwhile stays one.
  void _takeChosenCategory(Map<String, dynamic> event) {
    final tx = _targetOf(event);
    final category = getCategoryById('${event['categoryId']}');
    if (tx == null || category == null || tx.type != category.type) return;
    updateTransactionCategory(tx.id, category.id);
  }

  /// The operation a choice in the island is about.
  Transaction? _targetOf(Map<String, dynamic> event) {
    final id = _bankTxId('${event['target']}');
    final known = _sameAs[id] ?? id;
    return _transactions.where((t) => t.id == known).firstOrNull;
  }

  /// Payments that were told twice, by Apple Pay and by an SMS: the second to
  /// the first.
  final Map<String, String> _sameAs = {};

  /// «Это долг» or «На троих», pressed in the island or in the notification.
  /// With `isUndone` it is taken back.
  void _takeDebt(Map<String, dynamic> event) {
    final tx = _targetOf(event);
    if (tx == null || tx.type != TransactionType.expense) return;
    // Another answer takes the place of the first one.
    _dropDebtsOf(tx.id);
    if (event['isUndone'] == true) return;
    final people = (event['people'] as num?)?.toInt() ?? 0;
    if (people > 1) {
      splitWithFriends(
        tx,
        [for (var i = 1; i < people; i++) tr('Друг {0}', [i])],
        SplitBillSheet.partOf(tx.amount, people),
      );
      return;
    }
    debts.add(
      person: QuickBook.borrowerOf(tx.title, tx.date),
      amount: tx.amount,
      isMine: false,
      due: DebtBook.endOfMonth(tx.date),
      date: tx.date,
      transactionId: tx.id,
    );
  }

  /// Only those nobody has given anything back of.
  void _dropDebtsOf(String id) {
    for (final debt in debts.all.where((d) => d.transactionId == id && d.payments.isEmpty).toList()) {
      debts.remove(debt.id);
    }
  }

  /// Writes down that every one of [names] owes a [part] of [tx].
  void splitWithFriends(Transaction tx, List<String> names, double part) {
    for (final name in names) {
      debts.add(
        person: name, amount: part, isMine: false, note: tx.title, date: tx.date, transactionId: tx.id,
      );
    }
  }

  static const String _joinedKey = 'arc_joined_bank_events';

  /// Bank events that became the second half of a transfer: they must not be
  /// imported again.
  Set<String> _joinedBankEvents = {};

  /// The other half when money left one own account and came to another within
  /// minutes: banks report it as an expense and an income.
  Transaction? counterpartOf(Transaction tx) {
    if (tx.type == TransactionType.transfer || tx.toAccountId != null) return null;
    if (DateTime.now().difference(tx.date).inDays > 7) return null;
    for (final other in _transactions) {
      if (tx.date.difference(other.date) > const Duration(minutes: 10)) break;
      if (other.type != TransactionType.transfer &&
          other.type != tx.type &&
          other.toAccountId == null &&
          other.accountId != tx.accountId &&
          (other.amount - tx.amount).abs() < 0.005 &&
          other.date.difference(tx.date).abs() <= const Duration(minutes: 10)) {
        return other;
      }
    }
    return null;
  }

  /// Makes one transfer of the two halves. The balances already are right.
  void joinAsTransfer(Transaction a, Transaction b) {
    final (expense, income) = a.type == TransactionType.expense ? (a, b) : (b, a);
    final index = _transactions.indexWhere((t) => t.id == expense.id);
    if (index == -1 || !_transactions.any((t) => t.id == income.id)) return;
    _transactions[index] = Transaction(
      id: expense.id,
      title: transferTitle(income.accountId),
      amount: expense.amount,
      date: expense.date,
      type: TransactionType.transfer,
      categoryId: TransactionCategory.transfer.id,
      accountId: expense.accountId,
      toAccountId: income.accountId,
      note: expense.note,
      comment: expense.comment ?? income.comment,
    );
    _transactions.removeWhere((t) => t.id == income.id);
    _joinedBankEvents.add(income.id);
    _transfersChanged();
  }

  /// Takes [joinAsTransfer] back.
  void splitTransfer(Transaction a, Transaction b) {
    final (expense, income) = a.type == TransactionType.expense ? (a, b) : (b, a);
    final index = _transactions.indexWhere((t) => t.id == expense.id);
    if (index == -1 || _transactions[index].type != TransactionType.transfer) return;
    _transactions[index] = expense;
    _insertTransaction(income);
    _joinedBankEvents.remove(income.id);
    _transfersChanged();
  }

  void _transfersChanged() {
    invalidateCapybaraHealthCache();
    _saveToStorage();
    notifyListeners();
  }

  String transferTitle(String toAccountId) =>
      'Перевод на ${getAccountById(toAccountId)?.bankName ?? 'счёт'}';

  static String _bankTxId(String eventId) => 'bank_$eventId';

  bool _isBankEventRecorded(String eventId) {
    final id = _bankTxId(eventId);
    return _joinedBankEvents.contains(id) ||
        _transactions.any((t) => t.id == id) ||
        _archivedTransactions.any((t) => t.id == id);
  }

  static const String _hiddenAccountsKey = 'arc_hidden_bank_accounts';

  /// Accounts the person has deleted, as «bank|digits». They are not created
  /// again when the bank is opened.
  Set<String> _hiddenAccounts = {};

  bool _isBankHidden(Bank? bank) =>
      bank != null &&
      _hiddenAccounts.contains('${bank.name}|') &&
      !_accounts.any((a) => Bank.of(a.bankName) == bank);

  /// Index of the account for a message or a screen of [bank], or -1.
  ///
  /// The card number decides first. An account without a number takes the first
  /// one it meets. A bank or a card that is seen for the first time gets an
  /// account of its own, so that no bank changes the balance of another.
  int _findBankAccount(Bank? bank, String? digits, {required bool isPayment, double? balance}) {
    // The person knows better, unless the bank is another one.
    final told = isPayment ? _accounts.indexWhere((a) => a.id == _cardAccounts[digits]) : -1;
    if (told != -1 && (bank == null || Bank.of(_accounts[told].bankName) == bank)) return told;
    if (bank == null) {
      if (!isPayment) return -1;
      // A wallet names the card, but not always the bank.
      final byCard = digits == null ? -1 : _accounts.indexWhere((a) => a.lastDigits == digits);
      if (byCard != -1) return byCard;
      final primary = _accounts.indexWhere((a) => a.id == 'acc_mbank');
      if (primary != -1) return primary;
      final card = _accounts.indexWhere((a) => a.type == AccountType.card);
      return card != -1 ? card : (_accounts.isEmpty ? -1 : 0);
    }

    final own = [
      for (var i = 0; i < _accounts.length; i++)
        if (Bank.of(_accounts[i].bankName) == bank) i,
    ];
    if (digits != null) {
      for (final i in own) {
        if (_accounts[i].lastDigits == digits) return i;
      }
      for (final i in own) {
        if (_accounts[i].lastDigits?.isNotEmpty ?? false) continue;
        _accounts[i] = _accounts[i].copyWith(lastDigits: digits);
        return i;
      }
    }
    if (own.isNotEmpty) {
      if (isPayment || digits == null) {
        if (isPayment || own.length == 1) return own.first;
        // Without a number it is the only account without one, or it is unclear.
        final unnumbered = own.where((i) => _accounts[i].lastDigits?.isEmpty ?? true);
        return unnumbered.length == 1 ? unnumbered.first : -1;
      }
      // Two cards of one account show the same balance. It must count once.
      if (balance != null && balance > 0 && own.any((i) => (_accounts[i].balance - balance).abs() < 0.005)) {
        return -1;
      }
    }
    if (_hiddenAccounts.contains('${bank.name}|${digits ?? ''}')) return -1;
    return _createBankAccount(bank, digits);
  }

  static const List<Color> _accountColors = [
    Color(0xFF7FC4CE),
    Color(0xFF8BD3A0),
    Color(0xFFC3A0D8),
    Color(0xFFF0B04A),
    Color(0xFF9FA8DC),
    Color(0xFFE58FA6),
  ];

  int _createBankAccount(Bank bank, String? digits) {
    _accounts.add(
      Account(
        id: 'acc_${DateTime.now().microsecondsSinceEpoch}_${_txCounter++}',
        name: digits == null ? bank.name : '${bank.name} $digits',
        bankName: bank.name,
        lastDigits: digits,
        balance: 0,
        type: AccountType.card,
        color: _accountColors[_accounts.length % _accountColors.length],
      ),
    );
    return _accounts.length - 1;
  }

  /// Deletes an account. Its transactions stay in the history.
  bool deleteAccount(String id) {
    final index = _accounts.indexWhere((a) => a.id == id);
    if (index == -1 || _accounts.length == 1) return false;
    final removed = _accounts.removeAt(index);
    AttachmentService.remove(removed.photoId);
    final bank = Bank.of(removed.bankName);
    if (bank != null) {
      _hiddenAccounts.add('${bank.name}|${removed.lastDigits ?? ''}');
      if (!_accounts.any((a) => Bank.of(a.bankName) == bank)) {
        _hiddenAccounts.add('${bank.name}|');
      }
    }
    if (_selectedAccountId == id) _selectedAccountId = null;

    final other = _accounts.first.id;
    _quickShortcuts = [
      for (final s in _quickShortcuts) s.accountId == id ? s.copyWith(accountId: other) : s,
    ];
    _recurringPayments = [
      for (final r in _recurringPayments) r.accountId == id ? r.copyWith(accountId: other) : r,
    ];
    _saveToStorage();
    notifyListeners();
    return true;
  }

  /// The balance named by the bank itself is authoritative.
  void _setBalance(int index, double? balance, {DateTime? at}) {
    if (index == -1 || balance == null || balance < 0) return;
    // A new object: the form of the account compares its field with the old one.
    final account = _accounts[index].copyWith();
    final time = DateTime.fromMillisecondsSinceEpoch((at ?? DateTime.now()).millisecondsSinceEpoch);
    final known = _bankBalanceAt[account.id];
    // An older message must not replace what the bank said later.
    if (known != null && time.isBefore(known)) return;
    _accounts[index] = account;
    _bankJumps[account.id] = (change: balance - account.balance, at: time);
    _stateBalance(account, balance, time);
    // The payments after that moment are recorded, but not in this balance.
    for (final tx in _transactions) {
      if (tx.accountId == account.id && _isFromBank(tx) && !tx.date.isBefore(time)) _shiftBalances(tx, tx.amount);
    }
    invalidateCapybaraHealthCache();
    _saveToStorage();
    notifyListeners();
  }

  static final RegExp _wordRegex = RegExp(r'[a-zа-яё0-9]{4,}');
  static const Set<String> _genericTitleWords = {
    'mbank', 'банк', 'оплата', 'покупка', 'перевод', 'платеж', 'расход',
    'экран', 'пополнение', 'счета', 'входящий',
  };

  static Set<String> _titleWords(String title) => _wordRegex
      .allMatches(title.toLowerCase())
      .map((m) => m.group(0)!)
      .where((w) => !_genericTitleWords.contains(w))
      .toSet();

  /// Fallback for events without an id: the same amount at the same merchant
  /// within 15 minutes. Different merchants are different purchases.
  Transaction? _similarRecentTransaction(
    String title,
    double amount,
    TransactionType type,
    DateTime date,
  ) {
    final words = _titleWords(title);
    return _transactions.where((tx) {
      if (tx.type != type || (tx.amount - amount).abs() >= 0.01) return false;
      if (date.difference(tx.date).abs() > const Duration(minutes: 15)) {
        return false;
      }
      return tx.title.toLowerCase().trim() == title.toLowerCase().trim() ||
          _titleWords(tx.title).intersection(words).isNotEmpty;
    }).firstOrNull;
  }

  /// Records a bank transaction. Returns false when nothing new was recorded.
  bool addMBankAutoTransaction({
    required String title,
    required double amount,
    required TransactionType type,
    String? categoryId,
    String? note,
    double? balanceAfter,
    bool isBalanceOnly = false,
    DateTime? date,
    String? eventId,
    String? bankName = 'MBank',
    String? cardDigits,
    bool isToldTwice = false,
  }) {
    final bank = Bank.of(bankName);
    if (isBalanceOnly || amount <= 0) {
      _setBalance(_findBankAccount(bank, cardDigits, isPayment: false), balanceAfter, at: date);
      return false;
    }

    final txDate = date ?? DateTime.now();
    final similar = eventId == null || isToldTwice
        ? _similarRecentTransaction(title, amount, type, txDate)
        : null;
    if (similar != null || eventId != null && _isBankEventRecorded(eventId)) {
      debugPrint('[FinanceController] Ignored duplicate bank transaction');
      if (similar != null) {
        if (eventId != null) _sameAs[_bankTxId(eventId)] = similar.id;
        _setBalance(_findBankAccount(bank, cardDigits, isPayment: true), balanceAfter);
      }
      return false;
    }

    final knownAccounts = _accounts.length;
    final accountIndex = _findBankAccount(bank, cardDigits, isPayment: true);
    if (accountIndex == -1) return false;
    final isNewAccount = _accounts.length > knownAccounts;
    final account = _accounts[accountIndex];
    // Tells whether the message named the card or only the bank.
    final isExact = cardDigits != null && account.lastDigits == cardDigits ||
        bank != null && _accounts.where((a) => Bank.of(a.bankName) == bank).length == 1;

    final id = eventId == null ? null : _bankTxId(eventId);
    if (id != null) {
      _countLatePush(
        Transaction(id: id, title: title, amount: amount, date: txDate, type: type, categoryId: '', accountId: account.id),
        account.id,
      );
    }
    if (type == TransactionType.transfer) {
      withdrawCash(
        id: id,
        amount: amount,
        date: txDate,
        accountId: account.id,
        note: note ?? tr('Из уведомления банка'),
        isAutoBank: true,
      );
    } else {
      addTransaction(
        id: id,
        title: title,
        amount: amount,
        date: txDate,
        type: type,
        categoryId:
            categoryId ??
            (type == TransactionType.income
                ? 'cat_other_income'
                : 'cat_other_expense'),
        accountId: account.id,
        note: note ?? tr('Из уведомления банка'),
        isAutoBank: true,
      );
    }
    // A new account starts from zero until the bank names its balance.
    if (isExact) {
      if (isNewAccount && balanceAfter == null) account.balance = 0;
      _setBalance(accountIndex, balanceAfter, at: txDate.add(_moment));
    }
    return true;
  }

  double? _suspiciousBalance;
  DateTime? _suspiciousBalanceTime;

  /// A sudden drop of more than 90% is usually a price or a promo banner read
  /// from the bank screen. It is accepted only when the same value is still
  /// there a minute later.
  bool _isSuspiciousDrop(double current, double next) {
    if (current - next < 1000 || next >= current * 0.1) {
      _suspiciousBalance = null;
      return false;
    }
    final now = DateTime.now();
    if (_suspiciousBalance != next) {
      _suspiciousBalance = next;
      _suspiciousBalanceTime = now;
      return true;
    }
    return now.difference(_suspiciousBalanceTime!) < const Duration(minutes: 1);
  }

  /// Whether [balance] was just refused as a sudden drop. The person can then
  /// confirm it.
  bool isRefusedAsDrop(double balance) => _suspiciousBalance == balance;

  /// Updates the balance read from the bank app screen, or, when [isTrusted],
  /// from a message of the bank itself. A balance under a card number needs no
  /// check: prices and adverts have none.
  bool updateScrapedBankBalance(
    String bankName,
    double newBalance, {
    String? digits,
    bool isTrusted = false,
    DateTime? at,
  }) {
    if (!_isStorageLoaded || newBalance < 0) return false;
    final index = _findBankAccount(
      Bank.of(bankName),
      digits,
      isPayment: false,
      balance: newBalance,
    );
    if (index == -1) return false;
    if (!isTrusted &&
        digits == null &&
        _isSuspiciousDrop(_accounts[index].balance, newBalance)) {
      debugPrint('[FinanceController] Rejected a suspicious scraped balance');
      return false;
    }
    _suspiciousBalance = null;
    _setBalance(index, newBalance, at: at);
    return true;
  }

  /// Writes the pending changes right away, e.g. when the app is minimised.
  Future<void> saveToStorage() => _saveToStorage(immediate: true);

  Timer? _saveDebounceTimer;

  Future<void> _saveToStorage({bool immediate = false}) async {
    if (!_isStorageLoaded) {
      debugPrint('[FinanceController] Skipping saveToStorage: storage not loaded yet');
      return;
    }

    Future<void> executeSave() async {
      _giveClothes();
      paymentWarnings.update(_recurringPayments, _accounts);
      try {
        final saved = StorageService.saveAll(
          accounts: List.of(_accounts),
          transactions: List.of(_transactions),
          archivedTransactions: List.of(_archivedTransactions),
          categories: List.of(_categories),
          budgets: List.of(_budgets),
          savingsGoals: List.of(_savingsGoals),
          recurringPayments: List.of(_recurringPayments),
          shortcuts: List.of(_quickShortcuts),
          noSpendStreak: _noSpendStreak,
          lastWinterCheckInDate: _lastWinterCheckInDate,
          winterShields: _winterShields,
          withMirror: immediate,
        );
        syncWidgets();

        // Sync active dream goal & threshold to Android Capybara Pre-Transaction filter
        final dreamGoal = _savingsGoals.isNotEmpty ? _savingsGoals.first.title : noGoalTitle;
        final remaining = _savingsGoals.isNotEmpty
            ? (_savingsGoals.first.targetAmount - _savingsGoals.first.currentAmount).clamp(0.0, 99999999.0)
            : 0.0;
        WidgetLaunchService.syncCapybaraFilterConfig(
          enabled: _capybaraFilterEnabled,
          threshold: capybaraFilterThreshold,
          dreamGoal: dreamGoal,
          remainingGoal: remaining,
        );
        WidgetLaunchService.syncFloatingCapyConfig(
          enabled: _floatingCapyEnabled,
        );

        final hasActivePenalty = _activeWorkoutPenalty != null && !_activeWorkoutPenalty!.isCompleted;
        WidgetLaunchService.syncSocialBlocker(
          hasPenalty: hasActivePenalty,
          dreamGoal: dreamGoal,
          pullupsRequired: 20,
        );

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('arc_smart_round_up_enabled', _smartRoundUpEnabled);
        await prefs.setBool('rounding_enabled', _smartRoundUpEnabled);
        await prefs.setInt('arc_smart_round_up_step', _smartRoundUpStep);
        await prefs.setBool('arc_capybara_filter_enabled', _capybaraFilterEnabled);
        await prefs.setBool('arc_floating_capy_enabled', _floatingCapyEnabled);
        await prefs.setBool('arc_capybara_widget_enabled', _capybaraWidgetEnabled);
        await prefs.setStringList(_payDaysKey, [for (final d in _payDays) '$d']);
        await prefs.setString(_seenRugKey, _seenRug);
        await prefs.setStringList(_ignoredSubscriptionsKey, _ignoredSubscriptions.toList());
        await prefs.setStringList(_toldSubscriptionsKey, _toldSubscriptions.toList());
        await prefs.setStringList(_hiddenAccountsKey, _hiddenAccounts.toList());
        await prefs.setStringList(_joinedKey, _joinedBankEvents.toList());
        await prefs.setString(
          _bankBalanceAtKey,
          jsonEncode({for (final e in _bankBalanceAt.entries) e.key: e.value.millisecondsSinceEpoch}),
        );
        await prefs.setString(_overspentKey, jsonEncode(_overspent));
        await prefs.setString(_cardAccountsKey, jsonEncode(_cardAccounts));
        await prefs.setBool(_walletRepairKey, true);
        await prefs.setInt(_disciplineStepsKey, _dailyDisciplineSteps);
        await prefs.setString(
          _disciplineDateKey,
          _dailyDisciplineDate?.toIso8601String() ?? '',
        );
        final penalty = _activeWorkoutPenalty;
        if (penalty == null) {
          await prefs.remove(_penaltyKey);
        } else {
          await prefs.setString(_penaltyKey, jsonEncode(penalty.toMap()));
        }
        await saved;
      } catch (e) {
        debugPrint('[FinanceController] Error saving to storage: $e');
      }
    }

    if (immediate) {
      _saveDebounceTimer?.cancel();
      await executeSave();
    } else {
      _saveDebounceTimer?.cancel();
      // 90ms micro-debounce frees the current UI animation frame completely!
      _saveDebounceTimer = Timer(const Duration(milliseconds: 90), executeSave);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _saveDebounceTimer?.cancel();
    debts.dispose();
    envelopes.dispose();
    reaction.dispose();
    super.dispose();
  }
}
