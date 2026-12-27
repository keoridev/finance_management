import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/capybara_tips.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'capybara.dart';
import 'felt_ornament.dart';
import 'widget_installation_guide_modal.dart';
import '../l10n/tr.dart';

enum _HomeWidget {
  finance('finance', 'Баланс', '4×2', true),
  mini('mini', 'Мини', '2×2', false),
  daily('daily', 'Можно в день', '2×2', false),
  winter('winter', 'Winter Arc', '2×2', false),
  quick('quick', 'Быстрые траты', '4×2', true),
  capy('capy', 'Капибара', '2×2', false);

  final String type;
  final String _title;
  String get title => tr(_title);
  final String size;
  final bool isWide;

  const _HomeWidget(this.type, this._title, this.size, this.isWide);
}

// The widgets on the home screen have their own colours: res/values/colors.xml.
const _surface = Color(0xFF17353C);
const _raised = Color(0xFF21454D);
const _muted = Color(0xFF9DB7BA);
const _honey = Color(0xFFF0B04A);
const _copper = Color(0xFFD98F2B);
const _onHoney = Color(0xFF0E2429);
const _green = Color(0xFF8BD3A0);

/// Shows the home screen widgets with the person's own numbers and
/// puts them on the home screen.
class IosHomeWidgetPreview extends StatefulWidget {
  final FinanceController controller;

  const IosHomeWidgetPreview({super.key, required this.controller});

  @override
  State<IosHomeWidgetPreview> createState() => _IosHomeWidgetPreviewState();
}

class _IosHomeWidgetPreviewState extends State<IosHomeWidgetPreview> {
  _HomeWidget _selected = _HomeWidget.finance;
  int _tipTaps = 0;

  /// An iPhone has fewer of them and lets only the person add them.
  static bool get _isIphone => defaultTargetPlatform == TargetPlatform.iOS;
  static const _onIphone = [_HomeWidget.finance, _HomeWidget.mini, _HomeWidget.daily, _HomeWidget.quick];

  Future<void> _pin() async {
    HapticFeedback.mediumImpact();
    final isAsked = await WidgetLaunchService.requestPinWidget(_selected.type);
    if (!mounted || isAsked) return;
    // The launcher cannot add widgets on request: show how to do it by hand
    WidgetInstallationGuideModal.show(context);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final kind in _isIphone ? _onIphone : _HomeWidget.values) _buildTab(kind)],
        ),
        const SizedBox(height: 18),
        ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) => Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: _selected.isWide ? 360 : 180,
              ),
              child: SizedBox(
                height: 190,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: switch (_selected) {
                    _HomeWidget.finance => _buildBalance(isWide: true),
                    _HomeWidget.mini => _buildBalance(isWide: false),
                    _HomeWidget.daily => _buildDaily(),
                    _HomeWidget.winter => _buildWinter(),
                    _HomeWidget.quick => _buildQuick(),
                    _HomeWidget.capy => _buildCapybara(),
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        ElevatedButton(
          onPressed: _isIphone ? () => WidgetInstallationGuideModal.show(context) : _pin,
          child: Text(tr(_isIphone ? 'Как поставить виджет' : 'Добавить на рабочий стол')),
        ),
        if (!_isIphone)
          TextButton(
            onPressed: () => WidgetInstallationGuideModal.show(context),
            child: Text(tr('Как добавить вручную')),
          ),
      ],
    );
  }

  Widget _buildTab(_HomeWidget kind) {
    final isSelected = kind == _selected;
    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: isSelected ? AppColors.primary : AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _selected = kind);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
            child: Text(
              '${kind.title} ${kind.size}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.onHoney : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBalance({required bool isWide}) {
    final controller = widget.controller;
    return ColoredBox(
      color: _honey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _text(controller.activeAccountLabel, 13, _onHoney),
                  _text(
                    CurrencyFormatter.shownBalance(controller.totalBalance),
                    isWide ? 28 : 22,
                    _onHoney,
                    isBold: true,
                  ),
                  _text(controller.todaySpentLabel, 12, _onHoney),
                ],
              ),
            ),
          ),
          FeltOrnament(color: _copper, height: 16, pattern: FeltPattern.horns),
          Container(
            color: _copper,
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: _button(
                    isWide ? tr('Расход') : tr('Добавить расход'),
                    _onHoney,
                    _honey,
                  ),
                ),
                if (isWide) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: _button(
                      tr('Доход'),
                      _honey,
                      _onHoney,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDaily() {
    final allowance = widget.controller.widgetAllowance;
    return ColoredBox(
      color: _green,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _text(tr('Можно в день'), 13, _onHoney),
                  _text(CurrencyFormatter.shown(allowance.perDay), 28, _onHoney, isBold: true),
                  Text(
                    allowance.perDay == 0
                        ? tr('Свободных денег {0} нет', [allowance.isToSalary ? tr('до зарплаты') : tr('до конца месяца')])
                        : allowance.daysLeft == 1
                        ? (allowance.isToSalary ? tr('Зарплата завтра') : tr('Последний день месяца'))
                        : '${allowance.isToSalary ? tr('До зарплаты') : tr('До конца месяца')} ${allowance.daysLeft}\u00A0${plural(allowance.daysLeft, tr('день'), tr('дня'), tr('дней'))}',
                    style: const TextStyle(fontSize: 13, color: _onHoney),
                  ),
                ],
              ),
            ),
          ),
          const FeltOrnament(color: Color(0xFF4F9A66), height: 16, pattern: FeltPattern.horns),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _buildWinter() {
    final controller = widget.controller;
    final isChecked = controller.isWinterCheckedToday;
    final streak = controller.noSpendStreak;
    final today = DateTime.now().weekday - 1;
    // Days since the last check-in; the streak runs back from it
    final last = controller.lastWinterCheckInDate;
    final now = DateTime.now();
    final sinceLast = last == null
        ? null
        : DateTime.utc(now.year, now.month, now.day)
              .difference(DateTime.utc(last.year, last.month, last.day))
              .inDays;

    Color cell(int index) {
      final daysAgo = 7 + today - index;
      if (daysAgo == 0) return isChecked ? _honey : Colors.black12;
      final isDone =
          sinceLast != null &&
          daysAgo >= sinceLast &&
          daysAgo < sinceLast + streak;
      return isDone ? _green : _raised;
    }

    return ColoredBox(
      color: _surface,
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _text(streakLabel(streak), 15, Colors.white, isBold: true),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final (i, day) in [
                  tr('Пн'), tr('Вт'), tr('Ср'), tr('Чт'), tr('Пт'), tr('Сб'), tr('Вс'), //
                ].indexed)
                  Expanded(
                    child: Text(
                      day,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: i == today
                            ? _honey
                            : _muted,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (var row = 0; row < 2; row++)
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var day = 0; day < 7; day++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: cell(row * 7 + day),
                            borderRadius: BorderRadius.circular(6),
                            border: row == 1 && day == today && !isChecked
                                ? Border.all(
                                    color: _honey,
                                    width: 1.5,
                                  )
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            isChecked
                ? _button(
                    tr('День отмечен'),
                    _raised,
                    _muted,
                  )
                : _button(
                    tr('Отметить день'),
                    _honey,
                    _onHoney,
                  ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuick() {
    final buttons = widget.controller.quickButtonsForWidget.take(4).toList();
    return ColoredBox(
      color: _surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _text(tr('Записать в один тап'), 13, _muted),
            _text(
              CurrencyFormatter.shownBalance(widget.controller.totalBalance),
              20,
              Colors.white,
              isBold: true,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, button) in buttons.indexed) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: _raised,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _text(button.title, 12, _muted),
                            const SizedBox(height: 2),
                            _text(
                              CurrencyFormatter.shown(button.amount),
                              14,
                              Colors.white,
                              isBold: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCapybara() {
    return ColoredBox(
      color: _surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Text(
                capybaraTip(taps: _tipTaps),
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  color: Colors.white,
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Capybara(size: 54),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _tipTaps++),
                    child: _button(
                      tr('Ещё'),
                      _raised,
                      _honey,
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

  Widget _text(String text, double size, Color color, {bool isBold = false}) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: size,
          fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
          color: color,
        ),
      ),
    );
  }

  Widget _button(String label, Color background, Color foreground) {
    return Container(
      height: 36,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: _text(label, 13, foreground, isBold: true),
    );
  }
}
