import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/shyrdak.dart';
import '../services/picture_sharing.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'capybara.dart';
import 'shyrdak_view.dart';
import 'surface_list.dart';

/// The rug as a picture for a story or a chat. There are no sums on it.
class ShyrdakPosterSheet extends StatefulWidget {
  final FinanceController controller;
  final Shyrdak rug;

  const ShyrdakPosterSheet({super.key, required this.controller, required this.rug});

  static Future<void> show(BuildContext context, FinanceController controller, Shyrdak rug) =>
      SheetFrame.show<void>(
        context,
        title: tr('Шырдак картинкой'),
        child: ShyrdakPosterSheet(controller: controller, rug: rug),
      );

  @override
  State<ShyrdakPosterSheet> createState() => _ShyrdakPosterSheetState();
}

class _ShyrdakPosterSheetState extends State<ShyrdakPosterSheet> {
  final _picture = GlobalKey();
  bool _isBusy = false;
  String? _message;

  Future<void> _run({required bool isSaved}) async {
    HapticFeedback.mediumImpact();
    setState(() {
      _isBusy = true;
      _message = null;
    });
    final month = widget.rug.month;
    final name = 'shyrdak-${month.year}-${'${month.month}'.padLeft(2, '0')}.png';
    final isDone = await sharePicture(_picture, name: name, isSaved: isSaved);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _message = switch (isDone) {
        true => isSaved ? tr('Сохранено: {0}', [name]) : null,
        false => tr('Не получилось. Попробуйте другой способ.'),
        null => null,
      };
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.52),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: FittedBox(
              child: RepaintBoundary(
                key: _picture,
                child: ShyrdakPoster(controller: widget.controller, rug: widget.rug),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        tr('На картинке нет сумм, только цвета и узоры.'),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 14),
      ElevatedButton(onPressed: _isBusy ? null : () => _run(isSaved: false), child: Text(tr('Поделиться'))),
      const SizedBox(height: 4),
      TextButton(onPressed: _isBusy ? null : () => _run(isSaved: true), child: Text(tr('Сохранить на телефон'))),
      if (_message case final message?)
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
    ],
  );
}

/// 360 by 480. Its colours do not depend on the ground of the app.
class ShyrdakPoster extends StatelessWidget {
  final FinanceController controller;
  final Shyrdak rug;

  const ShyrdakPoster({super.key, required this.controller, required this.rug});

  @override
  Widget build(BuildContext context) {
    const ink = AppColors.onHoney;
    final color = AppColors.accent.color;
    final title = AppDateFormatter.formatMonthYear(rug.month);
    final clothes = AppearanceSettings.instance.clothes;
    Color colorOf(String id) => controller.getCategoryById(id)?.color ?? AppColors.catOther;
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: 360,
        height: 480,
        child: ColoredBox(
          color: color,
          child: DefaultTextStyle(
            style: const TextStyle(fontFamily: 'GolosText', color: ink, fontSize: 14, height: 1.3),
            child: Stack(
              children: [
                Positioned(
                  left: 20,
                  right: 20,
                  top: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title[0].toUpperCase() + title.substring(1),
                        style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.9),
                      ),
                      Text(tr('Мой шырдак из трат'), style: const TextStyle(fontSize: 16)),
                    ],
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 20,
                  top: 102,
                  child: AspectRatio(
                    aspectRatio: ShyrdakPainter.aspectRatio,
                    child: CustomPaint(
                      painter: ShyrdakPainter(
                        rug: rug,
                        colorOf: colorOf,
                        bare: const Color(0xFFF2F4F3),
                        chalk: const Color(0x736C7672),
                        mark: ink,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 128,
                  top: 358,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final id in rug.categories.take(3))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: colorOf(id),
                                  borderRadius: BorderRadius.circular(3),
                                  border: Border.all(color: ink, width: 1.5),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  controller.getCategoryById(id)?.name ?? tr('Без категории'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 42,
                  child: ColoredBox(
                    color: ink,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 20),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'ARC Finance',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 27,
                  child: Capybara(
                    size: 104,
                    face: CapybaraFace.happy,
                    clothes: clothes,
                    mandarinHeight: clothes.contains(CapybaraItem.mandarin) ? 0 : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
