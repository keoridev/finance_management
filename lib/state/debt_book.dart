import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/debt.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../services/widget_launch_service.dart';
import '../utils/formatters.dart';
import '../l10n/tr.dart';

/// Who owes whom. The operations live apart: a debt never moves money itself.
class DebtBook extends ChangeNotifier {
  static const storageKey = 'arc_debts_v1';

  /// Reminders of other parts of the app have smaller numbers.
  static const _firstId = 20000;

  List<Debt> _debts = [];

  /// The last som of a debt has come back.
  VoidCallback? onClosed;

  /// The newest first, the closed ones too.
  List<Debt> get all => List.unmodifiable(_debts);

  /// What has to be given back sooner comes first.
  List<Debt> open({required bool isMine}) => sorted(_debts.where((d) => d.isOpen && d.isMine == isMine));

  static List<Debt> sorted(Iterable<Debt> debts) => debts.toList()
    ..sort((a, b) {
      if (a.due == null || b.due == null) return a.due == b.due ? b.date.compareTo(a.date) : (a.due == null ? 1 : -1);
      return a.due!.compareTo(b.due!);
    });

  List<Debt> get closed => _debts.where((d) => !d.isOpen).toList();

  double total({required bool isMine}) => open(isMine: isMine).fold(0, (sum, d) => sum + d.left);

  /// The debts one operation has begun or paid; several when a bill was split.
  List<Debt> ofTransaction(String id) => [
    for (final d in _debts)
      if (d.transactionId == id || d.payments.any((p) => p.transactionId == id)) d,
  ];

  /// At ten in the morning of the day to give back.
  static DateTime reminderAt(DateTime due) => DateTime(due.year, due.month, due.day, 10);

  /// The people of the debts, the latest first.
  List<String> get people => {for (final d in _debts) d.person}.toList();

  /// The last day of the month. When it is here already there is no time to
  /// remind, so it is the end of the next one.
  static DateTime endOfMonth(DateTime now) {
    final end = DateTime(now.year, now.month + 1, 0);
    return now.day == end.day ? DateTime(now.year, now.month + 2, 0) : end;
  }

  Debt? byId(int id) => _debts.where((d) => d.id == id).firstOrNull;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      _debts = [
        for (final map in jsonDecode(prefs.getString(storageKey) ?? '[]') as List)
          Debt.fromMap(Map<String, dynamic>.from(map as Map)),
      ];
    } catch (e) {
      _debts = [];
      debugPrint('[DebtBook] Debts are not readable: $e');
    }
    notifyListeners();
  }

  Debt add({
    required String person,
    required double amount,
    required bool isMine,
    DateTime? due,
    String note = '',
    DateTime? date,
    String? transactionId,
  }) {
    final debt = Debt(
      id: _debts.fold(_firstId, (last, d) => math.max(last, d.id)) + 1,
      person: person.trim(),
      amount: amount,
      isMine: isMine,
      date: date ?? DateTime.now(),
      due: due,
      note: note.trim(),
      transactionId: transactionId,
    );
    _debts.insert(0, debt);
    _remind(debt);
    _changed();
    return debt;
  }

  void update(Debt debt) {
    final index = _debts.indexWhere((d) => d.id == debt.id);
    if (index == -1) return;
    final isClosing = _debts[index].isOpen && !debt.isOpen;
    _debts[index] = debt;
    if (isClosing) onClosed?.call();
    _remind(debt);
    _changed();
  }

  void remove(int id) {
    _debts.removeWhere((d) => d.id == id);
    WidgetLaunchService.cancelScheduledNotification(id);
    _changed();
  }

  /// Puts back what [remove] has taken.
  void restore(Debt debt) {
    if (byId(debt.id) != null) return;
    _debts.insert(0, debt);
    _remind(debt);
    _changed();
  }

  void setReminders() => _debts.forEach(_remind);

  void forgetReminders() {
    for (final debt in _debts) {
      WidgetLaunchService.cancelScheduledNotification(debt.id);
    }
  }

  void clear() {
    forgetReminders();
    _debts = [];
    _changed();
  }

  void pay(int id, double amount, {DateTime? date, String? transactionId}) {
    final debt = byId(id);
    if (debt == null || amount <= 0) return;
    update(debt.copyWith(payments: [
      ...debt.payments,
      DebtPayment(
        amount: math.min(amount, debt.left),
        date: date ?? DateTime.now(),
        transactionId: transactionId,
      ),
    ]));
  }

  /// The operation was deleted, so the debt is not paid with it any more.
  void forgetTransaction(String transactionId) {
    for (final debt in [..._debts]) {
      if (debt.payments.any((p) => p.transactionId == transactionId)) {
        update(debt.copyWith(
          payments: [for (final p in debt.payments) if (p.transactionId != transactionId) p],
        ));
      }
    }
  }

  /// Finds the debt that [tx], a transfer from a bank, gives back, and marks
  /// it. The name decides; a transfer without a name must have the exact sum of
  /// one debt only.
  Debt? settleWith(Transaction tx) {
    if (tx.type == TransactionType.transfer || tx.categoryId == 'cat_salary') return null;
    if (_debts.any((d) => d.payments.any((p) => p.transactionId == tx.id))) return null;
    final day = DateTime(tx.date.year, tx.date.month, tx.date.day);
    final waiting = open(isMine: tx.type == TransactionType.expense)
        .where((d) => !day.isBefore(DateTime(d.date.year, d.date.month, d.date.day)))
        .toList();
    final named = waiting.where((d) => isNamed(d.person, tx.title)).toList();
    final exact = (named.isEmpty ? waiting : named).where((d) => (d.left - tx.amount).abs() < 0.005).toList();

    Debt? debt;
    if (named.isNotEmpty) {
      debt = exact.firstOrNull ?? named.first;
      // Not every payment to a friend is about the debt.
      if (tx.amount > debt.left + 0.005) return null;
    } else if (exact.length == 1 && _nameless.contains(tx.title)) {
      debt = exact.single;
    }
    if (debt == null) return null;
    pay(debt.id, tx.amount, date: tx.date, transactionId: tx.id);
    return byId(debt.id);
  }

  static const _nameless = {'Входящий перевод', 'Исходящий перевод', 'Поступление'};

  static final RegExp _word = RegExp(r'[\p{L}]+', unicode: true);

  /// «Перевод: Айбек Б.» and «Перевод Айбеку» are both about «Айбек».
  static bool isNamed(String person, String text) {
    final words = [for (final m in _word.allMatches(text.toLowerCase())) m[0]!];
    final names = [
      for (final m in _word.allMatches(person.toLowerCase()))
        if (m[0]!.length > 2) m[0]!,
    ];
    if (names.isEmpty) return false;
    // «Айбек Токтогулов» and «Айбек Т.»: the first name and what is written of
    // the last one have to agree.
    final first = names.first;
    final stem = first.length > 3 ? first.replaceFirst(RegExp(r'[аяуюеоыиьй]$'), '') : first;
    final at = words.indexWhere((w) => w.startsWith(stem) && w.length <= stem.length + 3);
    if (at < 0) return false;
    final next = at + 1 < words.length ? words[at + 1] : null;
    if (names.length < 2 || next == null) return true;
    return next.startsWith(names[1][0]);
  }

  void _remind(Debt debt) {
    WidgetLaunchService.cancelScheduledNotification(debt.id);
    final due = debt.due;
    if (due == null || !debt.isOpen) return;
    final at = reminderAt(due);
    if (!at.isAfter(DateTime.now())) return;
    final sum = CurrencyFormatter.shown(debt.left);
    WidgetLaunchService.scheduleAt(
      id: debt.id,
      at: at,
      title: debt.isMine ? tr('Сегодня вернуть долг') : tr('Сегодня вам должны вернуть долг'),
      body: '${debt.person}: $sum',
      action: 'open_debts',
    );
  }

  Future<void> _changed() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode([for (final d in _debts) d.toMap()]));
  }
}
