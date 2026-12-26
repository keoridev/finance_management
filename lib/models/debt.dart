/// A part of a debt that came back.
class DebtPayment {
  final double amount;
  final DateTime date;

  /// The operation it was paid with, if there is one.
  final String? transactionId;

  const DebtPayment({required this.amount, required this.date, this.transactionId});

  Map<String, dynamic> toMap() => {
    'amount': amount,
    'date': date.toIso8601String(),
    if (transactionId != null) 'transactionId': transactionId,
  };

  factory DebtPayment.fromMap(Map<String, dynamic> map) => DebtPayment(
    amount: (map['amount'] as num).toDouble(),
    date: DateTime.parse(map['date'] as String),
    transactionId: map['transactionId'] as String?,
  );
}

class Debt {
  /// Also the number of its reminder.
  final int id;
  final String person;
  final double amount;

  /// True when the person of this phone owes, false when they are owed.
  final bool isMine;
  final DateTime date;

  /// The day to give it back.
  final DateTime? due;
  final String note;
  final List<DebtPayment> payments;

  /// The operation the money was given or taken with, if there is one.
  final String? transactionId;

  const Debt({
    required this.id,
    required this.person,
    required this.amount,
    required this.isMine,
    required this.date,
    this.due,
    this.note = '',
    this.payments = const [],
    this.transactionId,
  });

  double get paid => payments.fold(0, (sum, p) => sum + p.amount);

  /// Counted in tyiyn: thirds of a bill leave tails.
  double get left => ((amount - paid) * 100).round() / 100;
  bool get isOpen => left > 0;

  bool isOverdue(DateTime now) =>
      isOpen && due != null && due!.isBefore(DateTime(now.year, now.month, now.day));

  Debt copyWith({
    String? person,
    double? amount,
    DateTime? Function()? due,
    String? note,
    List<DebtPayment>? payments,
  }) => Debt(
    id: id,
    person: person ?? this.person,
    amount: amount ?? this.amount,
    isMine: isMine,
    date: date,
    due: due == null ? this.due : due(),
    note: note ?? this.note,
    payments: payments ?? this.payments,
    transactionId: transactionId,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'person': person,
    'amount': amount,
    'isMine': isMine,
    'date': date.toIso8601String(),
    if (due != null) 'due': due!.toIso8601String(),
    'note': note,
    'payments': [for (final p in payments) p.toMap()],
    if (transactionId != null) 'transactionId': transactionId,
  };

  factory Debt.fromMap(Map<String, dynamic> map) => Debt(
    id: map['id'] as int,
    person: map['person'] as String,
    amount: (map['amount'] as num).toDouble(),
    isMine: map['isMine'] as bool,
    date: DateTime.parse(map['date'] as String),
    due: map['due'] == null ? null : DateTime.parse(map['due'] as String),
    note: map['note'] as String? ?? '',
    payments: [
      for (final p in map['payments'] as List? ?? const [])
        DebtPayment.fromMap(Map<String, dynamic>.from(p as Map)),
    ],
    transactionId: map['transactionId'] as String?,
  );
}
