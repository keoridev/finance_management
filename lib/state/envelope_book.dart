import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/envelope.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';

/// A salary that has come and is not in the envelopes yet.
typedef NewSalary = ({double amount, DateTime date, Set<String> ids});

/// The salary divided into envelopes.
class EnvelopeBook extends ChangeNotifier {
  static const storageKey = 'arc_envelopes_v1';

  /// An advance comes about two weeks before the rest of the salary: money that
  /// follows sooner than this goes to the same envelopes.
  static const _sameSalaryDays = 20;

  /// After so many days it is late to divide it.
  static const _freshDays = 5;

  EnvelopePlan? _plan;

  /// The salaries that are divided already or that the person has declined.
  Set<String> _done = {};

  EnvelopePlan? get plan => _plan;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _plan = null;
    _done = {};
    try {
      final map = jsonDecode(prefs.getString(storageKey) ?? '{}') as Map<String, dynamic>;
      if (map['plan'] case final Map plan) _plan = EnvelopePlan.fromMap(Map<String, dynamic>.from(plan));
      _done = {for (final id in map['done'] as List? ?? const []) id as String};
    } catch (e) {
      debugPrint('[EnvelopeBook] Envelopes are not readable: $e');
    }
    notifyListeners();
  }

  /// [transactions] come with the newest first.
  NewSalary? newSalary(Iterable<Transaction> transactions, DateTime now) {
    final since = DateTime(now.year, now.month, now.day - _freshDays);
    final fresh = [
      for (final t in transactions.takeWhile((t) => !t.date.isBefore(since)))
        if (t.type == TransactionType.income && t.categoryId == 'cat_salary' && !_done.contains(t.id)) t,
    ];
    if (fresh.isEmpty) return null;
    return (
      amount: fresh.fold(0.0, (sum, t) => sum + t.amount),
      // What was bought after the first of them is paid with it.
      date: fresh.last.date,
      ids: {for (final t in fresh) t.id},
    );
  }

  /// Whether money that came on [date] is added to the envelopes there are.
  bool isMore(DateTime date) => _plan != null && date.difference(_plan!.from).inDays < _sameSalaryDays;

  void decline(NewSalary salary) {
    _done.addAll(salary.ids);
    _changed();
  }

  /// Begins anew with [amounts] by the id of the envelope.
  void divide({
    required double total,
    required DateTime from,
    required Map<String, double> amounts,
    Set<String> salaries = const {},
  }) {
    _plan = EnvelopePlan(
      // Banks tell the time to the minute.
      from: DateTime(from.year, from.month, from.day, from.hour, from.minute),
      total: total,
      envelopes: _full(amounts),
    );
    _done.addAll(salaries);
    _changed();
  }

  /// Puts more money into the same envelopes.
  void add({required double total, required Map<String, double> amounts, Set<String> salaries = const {}}) {
    final plan = _plan;
    if (plan == null) return;
    final sum = {for (final e in plan.envelopes) e.id: e.amount};
    amounts.forEach((id, amount) => sum.update(id, (v) => v + amount, ifAbsent: () => amount));
    _plan = EnvelopePlan(from: plan.from, total: plan.total + total, envelopes: _full(sum));
    _done.addAll(salaries);
    _changed();
  }

  /// Moves the money between the envelopes.
  void change(Map<String, double> amounts) {
    final plan = _plan;
    if (plan == null) return;
    _plan = EnvelopePlan(from: plan.from, total: plan.total, envelopes: _full(amounts));
    _changed();
  }

  static List<Envelope> _full(Map<String, double> amounts) => [
    for (final MapEntry(:key, :value) in amounts.entries)
      if (value > 0) Envelope(id: key, amount: value),
  ];

  /// The envelopes go away, the operations stay.
  VoidCallback remove() {
    final plan = _plan;
    _plan = null;
    _changed();
    return () {
      _plan = plan;
      _changed();
    };
  }

  void clear() {
    _plan = null;
    _done = {};
    _changed();
  }

  Future<void> _changed() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode({'plan': _plan?.toMap(), 'done': _done.toList()}));
  }
}
