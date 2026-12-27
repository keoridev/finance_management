import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_icon_picker.dart';
import '../widgets/balance_card.dart';
import '../widgets/dress_sheet.dart';
import '../widgets/felt_ornament.dart';
import '../widgets/home_header.dart';
import '../widgets/look_picker.dart';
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
        builder: (context, _) => Column(
          children: [
            // An example, not the money of the person. It stays in sight while
            // the colours are being chosen.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(settings.header == HomeHeader.plain ? 0 : 20),
                child: HomeHeaderView(
                  style: settings.header,
                  balance: BalanceCard(
                    title: tr('Так будет выглядеть баланс'),
                    totalBalance: 12345.67,
                    periodIncome: 5000,
                    periodExpense: 820.5,
                    periodLabel: tr('Пример'),
                    hasFlows: false,
                  ),
                ),
              ),
            ),
            Expanded(child: _buildChoices(context, settings)),
          ],
        ),
      ),
    );
  }

  Widget _buildChoices(BuildContext context, AppearanceSettings settings) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const LookPicker(),
            const SizedBox(height: 12),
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
            const SizedBox(height: 8),
            SurfaceList(
              children: [
                SurfaceRow.toggle(
                  icon: Icons.format_color_fill_rounded,
                  title: tr('Фон под цвет темы'),
                  subtitle: tr('Чуть подкрашивает все экраны основным цветом'),
                  value: settings.isTinted,
                  onChanged: settings.setTinted,
                ),
                SurfaceRow.toggle(
                  icon: Icons.brightness_2_outlined,
                  title: tr('Совсем чёрный'),
                  subtitle: tr('Для тёмного фона, вместо тёмно-серого'),
                  value: settings.isBlack,
                  onChanged: settings.setBlack,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _header(tr('Шапка главного экрана')),
            const SizedBox(height: 12),
            for (final row in rowsOf(HomeHeader.values, 2))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  spacing: 12,
                  children: [
                    for (final header in row)
                      Expanded(
                        child: _HeaderChoice(
                          header: header,
                          isSelected: header == settings.header,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            settings.setHeader(header);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            _header(tr('Цвет')),
            const SizedBox(height: 4),
            SurfaceRow.toggle(
              icon: Icons.palette_outlined,
              title: tr('Сочные цвета'),
              subtitle: tr('Выключите, если больше нравятся пастельные'),
              value: settings.isVivid,
              onChanged: settings.setVivid,
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 20),
            _header(tr('Узор')),
            const SizedBox(height: 4),
            Text(
              tr('В шапке, в заставке и на картах, где не выбран свой фон.'),
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            for (final row in rowsOf(FeltPattern.values, 3))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  spacing: 8,
                  children: [
                    for (final pattern in row)
                      Expanded(
                        child: _PatternChoice(
                          pattern: pattern,
                          isSelected: pattern == settings.pattern,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            settings.setPattern(pattern);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            SurfaceList(
              children: [
                SurfaceRow(
                  icon: Icons.checkroom_rounded,
                  title: tr('Капибара и вид в профиле'),
                  subtitle: tr('Где живёт, что носит и как вас называть'),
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
        );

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

class _PatternChoice extends StatelessWidget {
  final FeltPattern pattern;
  final bool isSelected;
  final VoidCallback onTap;

  const _PatternChoice({required this.pattern, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isSelected,
    label: pattern.title,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Column(
        children: [
          Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: isSelected ? Border.all(color: AppColors.textPrimary, width: 2) : null,
            ),
            child: FeltOrnament(color: AppColors.primaryShade, height: 22, pattern: pattern),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              pattern.title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The header with a line in place of the sum.
class _HeaderChoice extends StatelessWidget {
  final HomeHeader header;
  final bool isSelected;
  final VoidCallback onTap;

  const _HeaderChoice({required this.header, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isSelected,
    label: header.title,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 92,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected ? AppColors.textPrimary : AppColors.surfaceElevated,
                width: isSelected ? 2.5 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              // Drawn as on a phone and made smaller.
              child: FittedBox(
                fit: BoxFit.cover,
                alignment: Alignment.bottomLeft,
                child: SizedBox(
                  width: 285,
                  child: Padding(
                    padding: EdgeInsets.all(header == HomeHeader.plain ? 18 : 0),
                    child: HomeHeaderView(
                      style: header,
                      balance: BalanceCard(
                        title: tr('Пример'),
                        totalBalance: 12345.67,
                        periodIncome: 0,
                        periodExpense: 0,
                        periodLabel: '',
                        hasFlows: false,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            header.title,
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
