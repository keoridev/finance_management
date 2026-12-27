import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/app_look.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import 'felt_ornament.dart';
import 'surface_list.dart';
import 'profile_scene.dart';

/// Ready themes: the land, the colours and the pattern in one tap.
class LookPicker extends StatelessWidget {
  const LookPicker({super.key});

  void _choose(BuildContext context, AppLook look) {
    final settings = AppearanceSettings.instance;
    if (look == settings.look) return;
    HapticFeedback.selectionClick();
    final isOwn = settings.look == null;
    final undo = settings.undoLook;
    settings.setLook(look);
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    // A mix of one's own is hard to put together again.
    if (isOwn) {
      messenger.showSnackBar(
        SnackBar(
          persist: false,
          content: Text(tr('Тема «{0}» включена', [look.title])),
          action: SnackBarAction(label: tr('Вернуть мои цвета'), onPressed: undo),
        ),
      );
    }
  }

  void _shuffle(BuildContext context) {
    HapticFeedback.mediumImpact();
    final settings = AppearanceSettings.instance;
    final undo = settings.undoLook;
    settings.shuffle(math.Random());
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(tr('Новое сочетание')),
          action: SnackBarAction(label: tr('Вернуть как было'), onPressed: undo),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final current = AppearanceSettings.instance.look;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Готовые темы'),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              ),
            ),
            TextButton.icon(
              onPressed: () => _shuffle(context),
              icon: const Icon(Icons.shuffle_rounded, size: 20),
              label: Text(tr('Перемешать')),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          tr('Цвета, узор и вид в профиле меняются вместе.'),
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        for (final row in rowsOf(AppLook.values, 2))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              spacing: 12,
              children: [
                for (final look in row)
                  Expanded(
                    child: _Tile(look: look, isSelected: look == current, onTap: () => _choose(context, look)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  final AppLook look;
  final bool isSelected;
  final VoidCallback onTap;

  const _Tile({required this.look, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isSelected,
    label: look.title,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected ? AppColors.textPrimary : AppColors.surfaceElevated,
                width: isSelected ? 2.5 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Column(
                children: [
                  SizedBox(height: 84, child: SceneryView(scene: look.scene, horizon: 0.86)),
                  ColoredBox(
                    color: look.accent.color,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: FeltOrnament(color: AppColors.onHoney, height: 17, pattern: look.pattern),
                    ),
                  ),
                  ColoredBox(color: look.second.color, child: const SizedBox(height: 7, width: double.infinity)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            look.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}
