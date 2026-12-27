import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/help_topic.dart';
import '../theme/app_colors.dart';
import 'surface_list.dart';

/// The answer to one question.
class HelpText extends StatelessWidget {
  final HelpTopic topic;

  const HelpText(this.topic, {super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, part) in topic.text.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
          child: Text(part, style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textLight)),
        ),
    ],
  );
}

/// The question mark next to a word that may not be clear.
class HelpButton extends StatelessWidget {
  final HelpTopic topic;

  const HelpButton(this.topic, {super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: topic.title,
    visualDensity: VisualDensity.compact,
    icon: Icon(Icons.help_outline_rounded, size: 20, color: AppColors.textMuted),
    onPressed: () {
      HapticFeedback.lightImpact();
      SheetFrame.show<void>(
        context,
        title: topic.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HelpText(topic),
            const SizedBox(height: 20),
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('Понятно')),
              ),
            ),
          ],
        ),
      );
    },
  );
}
