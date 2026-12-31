import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';

/// Notifications of banks with a sum but without a word on what happened to it.
/// The person says whether the money came or went.
class MissedNotesCard extends StatelessWidget {
  final List<Map<String, dynamic>> notes;

  /// Null when it was not about money.
  final void Function(Map<String, dynamic> note, bool? isIncome) onAnswer;

  const MissedNotesCard({super.key, required this.notes, required this.onAnswer});

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      borderRadius: BorderRadius.circular(20),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Не записано'),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            tr('Банк назвал сумму, но не написал, пришла она или ушла. Подскажите, и операция запишется.'),
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
          ),
          for (final note in notes) _buildNote(note),
        ],
      ),
    );
  }

  Widget _buildNote(Map<String, dynamic> note) {
    final at = DateTime.fromMillisecondsSinceEpoch((note['timestamp'] as num?)?.toInt() ?? 0);
    void answer(bool? isIncome) {
      HapticFeedback.selectionClick();
      onAnswer(note, isIncome);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${note['bank'] ?? ''}',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
              ),
              Text(
                '${AppDateFormatter.formatShortDate(at)}, ${AppDateFormatter.formatTime(at)}',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            CurrencyFormatter.masked('${note['body'] ?? ''}'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textPrimary),
          ),
          Wrap(
            spacing: 18,
            children: [
              for (final (label, isIncome) in [(tr('Пришли'), true), (tr('Ушли'), false), (tr('Не записывать'), null)])
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: isIncome == null ? AppColors.textSecondary : AppColors.accentText,
                  ),
                  onPressed: () => answer(isIncome),
                  child: Text(label),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
