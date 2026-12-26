import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/period_report.dart';
import '../screens/analytics_screen.dart';
import '../services/file_sharing.dart';
import '../state/appearance_settings.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'capybara.dart';
import 'felt_ornament.dart';
import 'surface_list.dart';
import 'tunduk_chart.dart';

/// The month as a picture for a story or a chat.
class RecapSheet extends StatefulWidget {
  final FinanceController controller;
  final PeriodReport report;

  const RecapSheet({super.key, required this.controller, required this.report});

  static Future<void> show(BuildContext context, FinanceController controller, PeriodReport report) =>
      SheetFrame.show<void>(
        context,
        title: tr('Итоги картинкой'),
        child: RecapSheet(controller: controller, report: report),
      );

  @override
  State<RecapSheet> createState() => _RecapSheetState();
}

class _RecapSheetState extends State<RecapSheet> {
  final _picture = GlobalKey();
  AppAccent _color = AppColors.accent;

  /// Off at first: the picture goes to other people.
  bool _hasSums = false;
  bool _isBusy = false;
  String? _message;

  String get _name {
    final from = widget.report.from;
    return widget.report.isYear
        ? 'arc-finance-${from.year}.png'
        : 'arc-finance-${from.year}-${'${from.month}'.padLeft(2, '0')}.png';
  }

  Future<void> _run({required bool isSaved}) async {
    HapticFeedback.mediumImpact();
    setState(() {
      _isBusy = true;
      _message = null;
    });
    bool? isDone = false;
    try {
      final boundary = _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final bytes = data!.buffer.asUint8List();
      isDone = isSaved
          ? await FileSharing.save(bytes, name: _name, type: 'image/png')
          : await FileSharing.share(bytes, name: _name, type: 'image/png');
    } catch (e) {
      debugPrint('[RecapSheet] $e');
    }
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _message = switch (isDone) {
        true => isSaved ? tr('Сохранено: {0}', [_name]) : null,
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
                child: RecapPoster(
                  controller: widget.controller,
                  report: widget.report,
                  color: _color,
                  hasSums: _hasSums,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        children: [
          for (final accent in AppAccent.values)
            Semantics(
              button: true,
              selected: accent == _color,
              label: accent.title,
              child: InkResponse(
                radius: 22,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _color = accent);
                },
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: accent.color,
                      shape: BoxShape.circle,
                      border: accent == _color ? Border.all(color: AppColors.textPrimary, width: 2.5) : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      SurfaceRow.toggle(
        icon: Icons.payments_outlined,
        title: tr('Показать суммы'),
        subtitle: _hasSums ? tr('Их увидят все, кому вы отправите.') : tr('Сейчас на картинке только проценты и дни.'),
        value: _hasSums,
        onChanged: (value) => setState(() => _hasSums = value),
      ),
      const SizedBox(height: 6),
      ElevatedButton(
        onPressed: _isBusy ? null : () => _run(isSaved: false),
        child: Text(tr('Поделиться')),
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: _isBusy ? null : () => _run(isSaved: true),
        child: Text(tr('Сохранить на телефон')),
      ),
      if (_message case final message?)
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
    ],
  );
}

/// 360 by 640, the shape of a story. Its colours do not depend on the ground
/// of the app.
class RecapPoster extends StatelessWidget {
  final FinanceController controller;
  final PeriodReport report;
  final AppAccent color;
  final bool hasSums;

  const RecapPoster({
    super.key,
    required this.controller,
    required this.report,
    required this.color,
    required this.hasSums,
  });

  static const Color _ink = AppColors.onHoney;

  static String _capital(String text) => text[0].toUpperCase() + text.substring(1);

  /// The three or four things worth telling.
  List<String> _facts() {
    final facts = <String>[];
    if (report.byCategory.entries.firstOrNull case final top? when report.spent > 0) {
      facts.add(
        tr('Больше всего ушло на «{0}»: {1}%', [
          controller.getCategoryById(top.key)?.name ?? tr('Без категории'),
          (top.value / report.spent * 100).round(),
        ]),
      );
    }
    if (report.peak case final peak?) {
      final date = report.dateOf(peak);
      facts.add(
        report.isYear
            ? tr('Самый дорогой месяц: {0}', [AppDateFormatter.formatMonthYear(date)])
            : tr('Самый дорогой день: {0}', [AppDateFormatter.formatDayMonth(date)]),
      );
    }
    if (!report.isYear && report.free > 0) {
      facts.add(
        tr('Без трат: {0} {1}', [report.free, plural(report.free, tr('день'), tr('дня'), tr('дней'))]),
      );
    }
    if (report.income > 0 && report.net > 0) {
      facts.add(tr('Осталось {0}% дохода', [(report.net / report.income * 100).round()]));
    }
    return facts;
  }

  @override
  Widget build(BuildContext context) {
    final title = report.isYear ? '${report.from.year}' : AppDateFormatter.formatMonthYear(report.from);
    // The sums are hidden with the eye in the app, but here they are asked for.
    final middle = hasSums
        ? CurrencyFormatter.format(report.spent, withDecimals: false)
        : '${report.count}';
    final under = hasSums
        ? tr('потрачено')
        : plural(report.count, tr('операция'), tr('операции'), tr('операций'));
    final comparison = AnalyticsScreen.comparison(report);

    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: 360,
        height: 640,
        child: ColoredBox(
          color: color.color,
          child: DefaultTextStyle(
            style: const TextStyle(fontFamily: 'GolosText', color: _ink, fontSize: 17, height: 1.3),
            child: Stack(
              children: [
                Positioned(
                  left: 24,
                  right: 24,
                  top: 26,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _capital(title),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1),
                    ),
                  ),
                ),
                // The roof is wider than the picture, as when you look up.
                Positioned(
                  left: -34,
                  top: 52,
                  child: SizedBox.square(
                    dimension: 428,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: TundukPainter(
                              values: report.parts,
                              begun: report.begun,
                              felt: _ink,
                              ringColor: _ink,
                              pole: color.shade.withValues(alpha: 0.55),
                              picked: _ink,
                              reach: 0.8,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 168,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FittedBox(
                                child: Text(
                                  middle,
                                  style: const TextStyle(
                                    fontSize: 42,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1.4,
                                  ),
                                ),
                              ),
                              Text(under, style: const TextStyle(fontSize: 16)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 92,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final fact in [?comparison, ..._facts()].take(4))
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            fact,
                            style: const TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 46,
                  child: ColoredBox(
                    color: _ink,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 24, right: 150),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'ARC Finance',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color.color),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 46,
                  child: FeltOrnament(color: _ink, height: 20),
                ),
                Positioned(
                  right: 16,
                  bottom: 30,
                  child: Capybara(
                    size: 104,
                    face: CapybaraFace.happy,
                    clothes: AppearanceSettings.instance.clothes,
                    mandarinHeight: AppearanceSettings.instance.clothes.contains(CapybaraItem.mandarin) ? 0 : null,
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
