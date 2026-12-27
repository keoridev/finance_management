import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import 'capybara.dart';
import 'profile_scene.dart';
import 'surface_list.dart';

/// The name in the profile, the land behind the capybara and what it wears.
class DressSheet extends StatefulWidget {
  const DressSheet({super.key});

  static Future<void> show(BuildContext context) =>
      SheetFrame.show<void>(context, title: tr('Нарядить капибару'), child: const DressSheet());

  @override
  State<DressSheet> createState() => _DressSheetState();
}

class _DressSheetState extends State<DressSheet> {
  final _settings = AppearanceSettings.instance;
  late final _name = TextEditingController(text: _settings.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _capybara(Set<CapybaraItem> clothes, double size, {CapybaraFur? fur}) => Capybara(
    size: size,
    fur: fur,
    face: CapybaraFace.happy,
    clothes: clothes,
    mandarinHeight: clothes.contains(CapybaraItem.mandarin) ? 0 : null,
  );

  /// The drawing has an empty strip of 16 units out of 120 under the feet.
  Widget _view(Scenery scene, double height, double size) => SizedBox(
    height: height,
    child: Stack(
      children: [
        Positioned.fill(child: SceneryView(
            scene: scene,
            horizon: 0.84,
            holiday: _settings.holiday,
            moment: _settings.sceneMoment,
            isMoving: _settings.isSceneLive,
          )),
        Positioned(
          left: 0,
          right: 0,
          bottom: height * 0.09 - size * 16 / 120,
          child: Center(child: _capybara(_settings.clothes, size)),
        ),
      ],
    ),
  );

  Widget _choice({
    required String title,
    required bool isSelected,
    required VoidCallback onTap,
    required Widget child,
    bool isOpen = true,
  }) => Expanded(
    child: Semantics(
      button: true,
      enabled: isOpen,
      selected: isSelected,
      label: title,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: isOpen
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        child: Column(
          children: [
            Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? AppColors.primary : AppColors.surfaceElevated,
                  width: isSelected ? 3 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: isOpen
                    ? child
                    : Stack(
                        alignment: Alignment.topRight,
                        children: [
                          Opacity(opacity: 0.45, child: child),
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(Icons.lock_outline_rounded, size: 18, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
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
    ),
  );

  @override
  Widget build(BuildContext context) {
    final header = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary);
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(20), child: _view(_settings.scene, 190, 138)),
          const SizedBox(height: 18),
          Text(tr('Где живёт'), style: header),
          const SizedBox(height: 10),
          for (final row in [Scenery.values.take(3), Scenery.values.skip(3)]) ...[
            Row(
              spacing: 8,
              children: [
                for (final scene in row)
                  _choice(
                    title: scene.title,
                    isSelected: scene == _settings.scene,
                    onTap: () => _settings.setScene(scene),
                    child: SizedBox(
                      height: 72,
                      width: double.infinity,
                      child: SceneryView(scene: scene, horizon: 0.84),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          SurfaceRow.toggle(
            icon: Icons.wb_twilight_rounded,
            title: tr('Живой вид'),
            subtitle: tr('Рассвет, день, закат и ночь по часам, плывут облака, зимой идёт снег'),
            value: _settings.isSceneLive,
            onChanged: _settings.setSceneLive,
          ),
          const SizedBox(height: 14),
          Text(tr('Окрас'), style: header),
          const SizedBox(height: 10),
          for (final row in [CapybaraFur.values.take(3), CapybaraFur.values.skip(3)]) ...[
            Row(
              spacing: 8,
              children: [
                for (final fur in row)
                  _choice(
                    title: fur.title,
                    isSelected: fur == _settings.fur,
                    onTap: () => _settings.setFur(fur),
                    child: ColoredBox(
                      color: AppColors.surface,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: _capybara(const {}, 72, fur: fur),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          Text(tr('Что надеть'), style: header),
          const SizedBox(height: 10),
          for (final row in [CapybaraItem.values.take(3), CapybaraItem.values.skip(3)]) ...[
            Row(
              spacing: 8,
              children: [
                for (final item in row)
                  _choice(
                    title: item.title,
                    isSelected: _settings.clothes.contains(item),
                    isOpen: _settings.isOpen(item),
                    onTap: () => _settings.toggleItem(item),
                    child: ColoredBox(
                      color: AppColors.surface,
                      child: Center(
                        child: Padding(padding: const EdgeInsets.only(top: 10), child: _capybara({item}, 76)),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          for (final item in CapybaraItem.values)
            if (!_settings.isOpen(item))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  item == CapybaraItem.tebetey
                      ? tr('Тебетей появится после 30 дней без лишних трат. Сейчас дней: {0}.', [_settings.calmDays])
                      : tr('Чапан появится, когда соберётся копилка.'),
                  style: TextStyle(fontSize: 14, height: 1.35, color: AppColors.textSecondary),
                ),
              ),
          const SizedBox(height: 18),
          Text(tr('Как вас называть'), style: header),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            maxLength: 24,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onChanged: _settings.setName,
            decoration: InputDecoration(
              counterText: '',
              hintText: tr('Имя, если хочется'),
              helperText: tr('Видно только вам, в профиле.'),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Готово'))),
        ],
      ),
    );
  }
}
