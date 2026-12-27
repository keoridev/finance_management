import 'dart:math' as math;
import 'package:flutter/material.dart' show Color;
import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import 'transaction.dart';
import 'transaction_category.dart';
import 'transaction_type.dart';

/// A part of the salary put aside for something. The money itself stays on the
/// card: an envelope only counts what is spent of it.
class Envelope {
  static const rentId = 'rent';
  static const foodId = 'food';
  static const savingsId = 'savings';

  /// Everything the other envelopes do not take.
  static const restId = 'rest';

  /// The three that are always offered.
  static const List<String> usualIds = [rentId, foodId, savingsId];

  /// One of the above, or the id of a category.
  final String id;
  final double amount;

  const Envelope({required this.id, required this.amount});

  static Set<String> categoriesOf(String id) => switch (id) {
    rentId => const {'cat_housing'},
    foodId => const {'cat_groceries', 'cat_restaurants'},
    savingsId => const {'cat_savings'},
    restId => const {},
    _ => {id},
  };

  /// The category whose name, icon and colour it takes.
  static String faceOf(String id) => switch (id) {
    rentId => 'cat_housing',
    foodId => 'cat_groceries',
    savingsId => 'cat_savings',
    restId => 'cat_other_expense',
    _ => id,
  };

  /// The savings have the colour of the food in the lists, here they are side
  /// by side.
  static Color colorOf(String id, TransactionCategory? category) =>
      id == savingsId ? AppColors.shown(AppColors.accountYellow) : category?.color ?? AppColors.catOther;

  static String titleOf(String id, TransactionCategory? category) => switch (id) {
    rentId => tr('Аренда'),
    foodId => tr('Еда'),
    savingsId => tr('Копилка'),
    restId => tr('Остальное'),
    _ => category?.name ?? tr('Без категории'),
  };

  /// Paid at once, so it is not for spending day by day.
  static bool isSetAside(String id) => id == rentId || id == savingsId;

  Map<String, dynamic> toMap() => {'id': id, 'amount': amount};
  factory Envelope.fromMap(Map<String, dynamic> map) =>
      Envelope(id: map['id'] as String, amount: (map['amount'] as num).toDouble());
}

/// What is in one envelope now.
class EnvelopeState {
  final Envelope envelope;

  /// The latest first.
  final List<Transaction> expenses;
  const EnvelopeState(this.envelope, this.expenses);

  String get id => envelope.id;
  double get spent => expenses.fold(0, (sum, t) => sum + t.amount);

  /// Below zero when more was spent than put in.
  double get left => ((envelope.amount - spent) * 100).round() / 100;

  /// From 1 for a full envelope to 0 for an empty one.
  double get share => envelope.amount <= 0 ? 0 : (left / envelope.amount).clamp(0.0, 1.0);
}

/// How one salary is divided.
class EnvelopePlan {
  /// Spending is counted from here.
  final DateTime from;

  /// All the money that was divided.
  final double total;

  /// Without the rest, which is what remains of [total].
  final List<Envelope> envelopes;

  const EnvelopePlan({required this.from, required this.total, required this.envelopes});

  double get rest => math.max(0, total - envelopes.fold(0.0, (sum, e) => sum + e.amount));

  /// Every envelope with what was spent of it, the rest is the last.
  List<EnvelopeState> states(Iterable<Transaction> transactions) {
    final byCategory = {
      for (final e in envelopes)
        for (final category in Envelope.categoriesOf(e.id)) category: e.id,
    };
    final spent = {for (final e in envelopes) e.id: <Transaction>[], Envelope.restId: <Transaction>[]};
    for (final t in transactions) {
      if (t.type != TransactionType.expense || t.date.isBefore(from)) continue;
      spent[byCategory[t.categoryId] ?? Envelope.restId]!.add(t);
    }
    return [
      for (final e in [...envelopes, Envelope(id: Envelope.restId, amount: rest)]) EnvelopeState(e, spent[e.id]!),
    ];
  }

  Map<String, dynamic> toMap() => {
    'from': from.toIso8601String(),
    'total': total,
    'envelopes': [for (final e in envelopes) e.toMap()],
  };

  factory EnvelopePlan.fromMap(Map<String, dynamic> map) => EnvelopePlan(
    from: DateTime.parse(map['from'] as String),
    total: (map['total'] as num).toDouble(),
    envelopes: [
      for (final e in map['envelopes'] as List) Envelope.fromMap(Map<String, dynamic>.from(e as Map)),
    ],
  );
}
