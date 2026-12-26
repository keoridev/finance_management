import '../l10n/tr.dart';

enum TransactionType {
  expense,
  income,
  transfer;

  String get label {
    switch (this) {
      case TransactionType.expense:
        return tr('Расход');
      case TransactionType.income:
        return tr('Доход');
      case TransactionType.transfer:
        return tr('Перевод');
    }
  }
}
