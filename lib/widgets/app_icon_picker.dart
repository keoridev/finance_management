import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/widget_launch_service.dart';
import '../theme/app_colors.dart';
import '../l10n/tr.dart';

/// The icons of the app. The pictures are drawn by tool/app_icons.dart, the
/// names are known to AppIcon.kt and AppDelegate.swift.
enum AppIcon {
  capybara('Капибара'),
  kalpak('Калпак'),
  tunduk('Тундук'),
  coin('Монета');

  final String _title;
  String get title => tr(_title);
  String get picture => 'assets/icons/$name.png';
  const AppIcon(this._title);
}

/// Chooses the icon on the home screen. Takes no place where the phone cannot
/// change it.
class AppIconPicker extends StatefulWidget {
  const AppIconPicker({super.key});

  @override
  State<AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<AppIconPicker> {
  AppIcon? _chosen;
  bool _isChanging = false;

  @override
  void initState() {
    super.initState();
    WidgetLaunchService.appIcon().then((name) {
      if (mounted) setState(() => _chosen = AppIcon.values.asNameMap()[name]);
    });
  }

  Future<void> _choose(AppIcon icon) async {
    if (_isChanging || icon == _chosen) return;
    HapticFeedback.selectionClick();
    final before = _chosen;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _isChanging = true;
      _chosen = icon;
    });
    final isDone = await WidgetLaunchService.setAppIcon(icon.name);
    if (!isDone) messenger?.showSnackBar(SnackBar(content: Text(tr('Телефон не дал сменить иконку'))));
    if (!mounted) return;
    setState(() {
      _isChanging = false;
      if (!isDone) _chosen = before;
    });
  }

  @override
  Widget build(BuildContext context) {
    final chosen = _chosen;
    if (chosen == null) return const SizedBox.shrink();
    final hint = kDebugMode && defaultTargetPlatform == TargetPlatform.android
        ? tr('В отладочной сборке новая иконка встаёт рядом с прежней, в обычной заменяет её.')
        : defaultTargetPlatform == TargetPlatform.android
        ? tr('Сменится через несколько секунд. Если пропала с рабочего стола, вынесите её из меню приложений.')
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(
          tr('Иконка приложения'),
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint, style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        ],
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final icon in AppIcon.values) Expanded(child: _buildIcon(icon, isChosen: icon == chosen)),
          ],
        ),
      ],
    );
  }

  Widget _buildIcon(AppIcon icon, {required bool isChosen}) => Semantics(
    button: true,
    selected: isChosen,
    label: icon.title,
    excludeSemantics: true,
    child: InkWell(
      onTap: () => _choose(icon),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        child: Column(
          children: [
            Container(
              width: 66,
              height: 66,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isChosen ? AppColors.textPrimary : Colors.transparent,
                  width: 2.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Image.asset(icon.picture, fit: BoxFit.cover, excludeFromSemantics: true),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              icon.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isChosen ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
