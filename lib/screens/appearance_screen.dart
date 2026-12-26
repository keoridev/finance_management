import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_icon_picker.dart';
import '../widgets/balance_card.dart';
import '../widgets/dress_sheet.dart';
import '../widgets/surface_list.dart';
import '../l10n/tr.dart';

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppearanceSettings.instance;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(tr('Оформление'))),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // An example, not the money of the person.
            BalanceCard(
              title: tr('Так будет выглядеть баланс'),
              totalBalance: 12345.67,
              periodIncome: 5000,
              periodExpense: 820.5,
              periodLabel: tr('Пример'),
            ),
            const SizedBox(height: 24),
            _header(tr('Фон')),
            const SizedBox(height: 10),
            SegmentedButton<AppGround>(
              showSelectedIcon: false,
              segments: [
                for (final ground in AppGround.values)
                  ButtonSegment(
                    value: ground,
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(ground.title)),
                  ),
              ],
              selected: {settings.ground},
              onSelectionChanged: (value) => settings.setGround(value.single),
              style: SegmentedButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                selectedForegroundColor: AppColors.onHoney,
                selectedBackgroundColor: AppColors.primary,
                side: BorderSide(color: AppColors.surfaceElevated),
              ),
            ),
            const SizedBox(height: 24),
            _header(tr('Цвет')),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 12,
              children: [
                for (final accent in AppAccent.values)
                  _Swatch(
                    accent: accent,
                    isSelected: accent == settings.accent,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      settings.setAccent(accent);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 20),
            _header(tr('Второй цвет')),
            const SizedBox(height: 4),
            Text(
              tr('Для ссылок и подсказок рядом с основным.'),
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 12,
              children: [
                for (final accent in AppAccent.values)
                  _Swatch(
                    accent: accent,
                    isSelected: accent == settings.second,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      settings.setSecond(accent);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SurfaceList(
              children: [
                SurfaceRow(
                  icon: Icons.checkroom_rounded,
                  title: tr('Капибара и вид в профиле'),
                  subtitle: tr('Горы, озеро, жайлоо или ночь, наряд и ваше имя'),
                  onTap: () => DressSheet.show(context),
                ),
                SurfaceRow.toggle(
                  icon: Icons.celebration_outlined,
                  title: tr('Праздничные темы'),
                  subtitle: tr('Новый год с 20 декабря по 8 января, Нооруз с 14 по 24 марта'),
                  value: settings.hasHolidays,
                  onChanged: settings.setHolidays,
                ),
              ],
            ),
            const AppIconPicker(),
            const SizedBox(height: 24),
            _header(tr('Суммы')),
            const SizedBox(height: 8),
            SurfaceList(
              children: [
                SurfaceRow.toggle(
                  icon: Icons.toll_rounded,
                  title: tr('Показывать тыйыны'),
                  subtitle: settings.showTyiyn
                      ? tr('Суммы видны точно: {0}', [CurrencyFormatter.format(820.5)])
                      : tr('Тыйыны скрыты, но считаются: {0}', [CurrencyFormatter.format(820.5)]),
                  value: settings.showTyiyn,
                  onChanged: settings.setShowTyiyn,
                ),
              ],
            ),
            const SizedBox(height: 24),
            _header(tr('Главный экран')),
            const SizedBox(height: 4),
            Text(
              tr('Включите нужное и перетащите за полоски справа.'),
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: settings.move,
              children: [
                for (final (i, block) in settings.order.indexed)
                  Padding(
                    key: ValueKey(block),
                    padding: EdgeInsets.zero,
                    child: Material(
                      color: AppColors.background,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Switch.adaptive(
                              value: settings.isVisible(block),
                              activeTrackColor: AppColors.primary,
                              activeThumbColor: AppColors.onHoney,
                              onChanged: (value) => settings.setVisible(block, value),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                block.title,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: settings.isVisible(block)
                                      ? AppColors.textPrimary
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                            ReorderableDragStartListener(
                              index: i,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  color: AppColors.textSecondary,
                                  semanticLabel: tr('Переместить: {0}', [block.title]),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(String text) => Text(
    text,
    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
  );
}

class _Swatch extends StatelessWidget {
  final AppAccent accent;
  final bool isSelected;
  final VoidCallback onTap;

  const _Swatch({required this.accent, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isSelected,
    label: accent.title,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 64,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accent.color,
                shape: BoxShape.circle,
              ),
              child: isSelected ? const Icon(Icons.check_rounded, color: AppColors.onHoney) : null,
            ),
            const SizedBox(height: 6),
            Text(
              accent.title,
              style: TextStyle(
                fontSize: 13,
                color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
