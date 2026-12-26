import 'package:flutter/material.dart';
import '../l10n/tr.dart';

enum RecurringFrequency {
  daily('Ежедневно'),
  weekly('Еженедельно'),
  monthly('Ежемесячно'),
  yearly('Ежегодно');

  final String _label;
  String get label => tr(_label);
  const RecurringFrequency(this._label);

  /// Next due date after [fromDate]. [anchorDay] is the day of month the payment
  /// was created for, so that a payment due on the 31st goes 31 Jan → 28 Feb →
  /// 31 Mar instead of sliding into the next month.
  DateTime computeNextDate(DateTime fromDate, {int? anchorDay}) {
    final day = anchorDay ?? fromDate.day;
    switch (this) {
      case RecurringFrequency.daily:
        return fromDate.add(const Duration(days: 1));
      case RecurringFrequency.weekly:
        return fromDate.add(const Duration(days: 7));
      case RecurringFrequency.monthly:
        return _clampedDate(fromDate.year, fromDate.month + 1, day);
      case RecurringFrequency.yearly:
        return _clampedDate(fromDate.year + 1, fromDate.month, day);
    }
  }

  static DateTime _clampedDate(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > lastDay ? lastDay : day);
  }
}

class RecurringPayment {
  final String id;
  final String title;
  final double amount;
  final RecurringFrequency frequency;
  final String categoryId;
  final String accountId;
  DateTime nextDueDate;
  bool isActive;
  final String? note;
  final IconData? customIcon;
  final int anchorDay;

  RecurringPayment({
    required this.id,
    required this.title,
    required this.amount,
    required this.frequency,
    required this.categoryId,
    required this.accountId,
    required this.nextDueDate,
    this.isActive = true,
    this.note,
    this.customIcon,
    int? anchorDay,
  }) : anchorDay = anchorDay ?? nextDueDate.day;

  int get daysUntilDue {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(nextDueDate.year, nextDueDate.month, nextDueDate.day);
    return target.difference(today).inDays;
  }

  bool get isDueSoon => daysUntilDue <= 3 && daysUntilDue >= 0;
  bool get isOverdue => daysUntilDue < 0;

  RecurringPayment copyWith({
    String? id,
    String? title,
    double? amount,
    RecurringFrequency? frequency,
    String? categoryId,
    String? accountId,
    DateTime? nextDueDate,
    bool? isActive,
    String? note,
    IconData? customIcon,
  }) {
    return RecurringPayment(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      frequency: frequency ?? this.frequency,
      categoryId: categoryId ?? this.categoryId,
      accountId: accountId ?? this.accountId,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      isActive: isActive ?? this.isActive,
      note: note ?? this.note,
      customIcon: customIcon ?? this.customIcon,
      anchorDay: nextDueDate != null ? nextDueDate.day : anchorDay,
    );
  }
}
