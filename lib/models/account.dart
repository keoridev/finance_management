import 'package:flutter/material.dart';
import 'card_background.dart';
import '../l10n/tr.dart';

enum AccountType {
  card,
  cash,
  savings,
  investment;

  String get label {
    switch (this) {
      case AccountType.card:
        return tr('Банковская карта');
      case AccountType.cash:
        return tr('Наличные');
      case AccountType.savings:
        return tr('Накопительный счет');
      case AccountType.investment:
        return tr('Инвестиции');
    }
  }

  IconData get icon {
    switch (this) {
      case AccountType.card:
        return Icons.credit_card_rounded;
      case AccountType.cash:
        return Icons.payments_rounded;
      case AccountType.savings:
        return Icons.savings_rounded;
      case AccountType.investment:
        return Icons.trending_up_rounded;
    }
  }
}

class Account {
  final String id;
  final String name;
  final String bankName;
  final String? lastDigits;
  double balance;
  final String currency;
  final AccountType type;
  final Color color;
  final CardBackground background;

  Account({
    required this.id,
    required this.name,
    this.bankName = 'Банк',
    this.lastDigits,
    required this.balance,
    this.currency = 'сом',
    required this.type,
    required this.color,
    this.background = CardBackground.theme,
  });

  /// The own photo of the card among the attachments.
  String get photoId => 'card_$id';

  Account copyWith({
    String? id,
    String? name,
    String? bankName,
    String? lastDigits,
    double? balance,
    String? currency,
    AccountType? type,
    Color? color,
    CardBackground? background,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      bankName: bankName ?? this.bankName,
      lastDigits: lastDigits ?? this.lastDigits,
      balance: balance ?? this.balance,
      currency: currency ?? this.currency,
      type: type ?? this.type,
      color: color ?? this.color,
      background: background ?? this.background,
    );
  }
}
