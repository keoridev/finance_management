import 'bank.dart';
import 'transaction_type.dart';

/// A word of a PDF and its place on the page. The phone gives only these; the
/// table is put together by StatementParser.
class StatementWord {
  final int page;
  final double x, y, width, height;
  final String text;

  const StatementWord(this.page, this.x, this.y, this.width, this.height, this.text);

  double get right => x + width;
  double get middle => y + height / 2;

  /// What the native side sends: the texts, and five numbers for each of them.
  static List<StatementWord> fromNative(Map<Object?, Object?>? data) {
    final texts = data?['texts'] as List? ?? const [];
    final boxes = data?['boxes'] as List? ?? const [];
    if (boxes.length != texts.length * 5) return const [];
    double at(int i) => (boxes[i] as num).toDouble();
    return [
      for (var i = 0; i < texts.length; i++)
        StatementWord(at(i * 5).toInt(), at(i * 5 + 1), at(i * 5 + 2), at(i * 5 + 3), at(i * 5 + 4), texts[i] as String),
    ];
  }
}

class StatementRow {
  final DateTime date;

  /// In the currency of the statement.
  final double amount;
  final bool isIncome;

  /// False when the statement does not say whether money came or went.
  final bool isSignKnown;

  /// The account balance after the operation, if the statement has it.
  final double? balance;
  final String title;
  final String categoryId;

  /// Everything the bank wrote about the operation.
  final String text;

  const StatementRow({
    required this.date,
    required this.amount,
    required this.isIncome,
    required this.isSignKnown,
    required this.title,
    required this.categoryId,
    required this.text,
    this.balance,
  });

  TransactionType get type => isIncome ? TransactionType.income : TransactionType.expense;
}

class BankStatement {
  final Bank? bank;
  final String? cardDigits;

  /// «KGS», or the currency of the account.
  final String currency;
  final double? opening;
  final double? closing;

  /// The last day of the period.
  final DateTime? until;

  /// Newest first.
  final List<StatementRow> rows;

  const BankStatement({
    this.bank,
    this.cardDigits,
    this.currency = 'KGS',
    this.opening,
    this.closing,
    this.until,
    required this.rows,
  });

  double get income => rows.where((r) => r.isIncome).fold(0, (sum, r) => sum + r.amount);
  double get expense => rows.where((r) => !r.isIncome).fold(0, (sum, r) => sum + r.amount);

  /// Whether the operations lead from the opening balance to the closing one.
  /// Null when the statement does not give both.
  bool? get addsUp => opening == null || closing == null
      ? null
      : (opening! + income - expense - closing!).abs() < 0.01;
}
