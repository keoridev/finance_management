import '../theme/app_colors.dart';
import 'package:flutter/material.dart';

enum NotificationType {
  hourlyExpense,
  winterArc,
  dreamSavings,
  capybaraZen,
  systemInfo,
  mbankAutoSync,
}

class AppNotification {
  final String id;
  final NotificationType type;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final DateTime timestamp;

  AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  IconData get icon {
    switch (type) {
      case NotificationType.hourlyExpense:
        return Icons.access_time_filled_rounded;
      case NotificationType.winterArc:
        return Icons.local_fire_department_rounded;
      case NotificationType.dreamSavings:
        return Icons.star_rounded;
      case NotificationType.capybaraZen:
        return Icons.spa_rounded;
      case NotificationType.systemInfo:
        return Icons.notifications_active_rounded;
      case NotificationType.mbankAutoSync:
        return Icons.account_balance_wallet_rounded;
    }
  }

  Color get color {
    switch (type) {
      case NotificationType.hourlyExpense:
        return AppColors.iosBlue; // iOS Blue
      case NotificationType.winterArc:
        return AppColors.iosOrange; // iOS Orange
      case NotificationType.dreamSavings:
        return AppColors.iosGreen; // iOS Green
      case NotificationType.capybaraZen:
        return const Color(0xFFE09F3E); // Capybara Warm Caramel Amber
      case NotificationType.systemInfo:
        return AppColors.iosPurple; // iOS Purple
      case NotificationType.mbankAutoSync:
        return AppColors.iosGreen; // Green
    }
  }
}
