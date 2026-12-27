import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/help_topic.dart';
import '../widgets/help.dart';
import '../models/shyrdak.dart';
import '../models/transaction_category.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/clock.dart';
import '../utils/formatters.dart';
import '../widgets/shyrdak_poster.dart';
import '../widgets/shyrdak_view.dart';
import '../widgets/spending_calendar.dart';

/// The rug of a month, how to read it, and all the rugs of the year.
class ShyrdakScreen extends StatefulWidget {
  final FinanceController controller;
  final DateTime month;

  const ShyrdakScreen({super.key, required this.controller, required this.month});

  static Future<void> open(BuildContext context, FinanceController controller, DateTime month) =>
      Navigator.of(context).push(
        CupertinoPageRoute<void>(builder: (_) => ShyrdakScreen(controller: controller, month: month)),
      );

  @override
  State<ShyrdakScreen> createState() => _ShyrdakScreenState();
}

class _ShyrdakScreenState extends State<ShyrdakScreen> {
  late DateTime _month = DateTime(widget.month.year, widget.month.month);
  int? _day;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(DateTime month) {
    HapticFeedback.selectionClick();
    setState(() {
      _month = month;
      _day = null;
    });
  }

  TransactionCategory? _category(String id) => widget.controller.getCategoryById(id);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final now = Clock.now();
      final all = widget.controller.transactions;
      final rug = Shyrdak.of(all, _month, now);
      final isNow = _month.year == now.year && _month.month == now.month;
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(tr('Шырдак месяца')),
          actions: [
            const HelpButton(HelpTopic.rug),
            IconButton(
              tooltip: tr('Поделиться'),
              onPressed: rug.isEmpty ? null : () => ShyrdakPosterSheet.show(context, widget.controller, rug),
              icon: const Icon(Icons.ios_share_rounded, size: 22),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _capital(AppDateFormatter.formatMonthYear(_month)),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                  ),
                ),
                IconButton(
                  tooltip: tr('Предыдущий месяц'),
                  onPressed: () => _show(DateTime(_month.year, _month.month - 1)),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  tooltip: tr('Следующий месяц'),
                  onPressed: isNow ? null : () => _show(DateTime(_month.year, _month.month + 1)),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ShyrdakView(
              key: ValueKey(_month),
              rug: rug,
              categoryOf: _category,
              isSewing: isNow,
              selected: _day,
              onSelected: (day) {
                HapticFeedback.selectionClick();
                setState(() => _day = _day == day ? null : day);
              },
            ),
            const SizedBox(height: 14),
            _buildUnder(rug),
            const SizedBox(height: 28),
            _header(tr('Как его читать')),
            const SizedBox(height: 10),
            _buildLegend(rug),
            const SizedBox(height: 28),
            _header(tr('Ковры за {0} год', [_month.year])),
            const SizedBox(height: 12),
            _buildYear(now),
          ],
        ),
      );
    },
  );

  static String _capital(String text) => text[0].toUpperCase() + text.substring(1);

  Widget _header(String text) => Text(
    text,
    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
  );

  /// How much is sewn, or the picked day.
  Widget _buildUnder(Shyrdak rug) {
    final quiet = TextStyle(fontSize: 15, height: 1.4, color: AppColors.textSecondary);
    if (_day case final day? when day < rug.pieces.length && rug.pieces[day] != null) {
      final piece = rug.pieces[day]!;
      final date = DateTime(_month.year, _month.month, day + 1);
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  piece.categories.isEmpty
                      ? tr('{0}, без трат', [AppDateFormatter.formatDayMonth(date)])
                      : tr('{0}, потрачено {1}', [
                          AppDateFormatter.formatDayMonth(date),
                          CurrencyFormatter.shown(piece.spent),
                        ]),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                if (piece.categories.isNotEmpty)
                  Text(piece.categories.take(2).map((id) => _category(id)?.name ?? '').join(', '), style: quiet),
              ],
            ),
          ),
          if (piece.categories.isNotEmpty)
            TextButton(
              onPressed: () => SpendingCalendar.openDay(context, widget.controller, date),
              child: Text(tr('Операции')),
            ),
        ],
      );
    }
    final left = rug.pieces.length - rug.last - 1;
    return Text(
      rug.sewn == 0
          ? tr('В этом месяце ещё ничего не записано.')
          : rug.isDone
          ? tr('Ковёр готов. Коснитесь кусочка, чтобы увидеть день.')
          : left == 0
          ? tr('Пришит последний кусочек, ковёр готов.')
          : tr('Пришито {0} из {1}. Каждый день добавляет кусочек.', [rug.sewn, rug.pieces.length]),
      style: quiet,
    );
  }

  Widget _buildLegend(Shyrdak rug) {
    final color = _category(rug.categories.firstOrNull ?? 'cat_groceries')?.color ?? AppColors.catGroceries;
    final text = TextStyle(fontSize: 14, height: 1.35, color: AppColors.textPrimary);
    Widget line(List<Widget> samples, String label) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 118, child: Row(spacing: 5, children: samples)),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: text)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line([for (final size in const [1, 2, 3]) _Sample(color: color, size: size)], tr('Чем больше потрачено за день, тем крупнее узор')),
        line([const _Sample(color: ShyrdakPainter.undyed, size: 0)], tr('День без трат из некрашеного войлока')),
        const SizedBox(height: 8),
        Text(
          tr('Цвет кусочка показывает, на что в этот день ушло больше всего, цвет узора показывает вторую категорию.'),
          style: text.copyWith(color: AppColors.textSecondary),
        ),
        if (rug.categories.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              for (final id in rug.categories.take(8))
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: _category(id)?.color ?? AppColors.catOther,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(_category(id)?.name ?? tr('Без категории'), style: text),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildYear(DateTime now) => LayoutBuilder(
    builder: (context, box) {
      const gap = 12.0;
      final width = (box.maxWidth - gap * 2) / 3;
      return Wrap(
        spacing: gap,
        runSpacing: 14,
        children: [
          for (var m = 1; m <= 12; m++)
            if (DateTime(_month.year, m) case final month)
              SizedBox(
                width: width,
                child: _YearRug(
                  rug: Shyrdak.of(widget.controller.transactions, month, now),
                  categoryOf: _category,
                  isSelected: month == _month,
                  onTap: month.isAfter(now)
                      ? null
                      : () {
                          _show(month);
                          _scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
                        },
                ),
              ),
        ],
      );
    },
  );
}

class _Sample extends StatelessWidget {
  final Color color;
  final int size;

  const _Sample({required this.color, required this.size});

  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size.square(36), painter: _SamplePainter(color, size));
}

class _SamplePainter extends CustomPainter {
  final Color color;
  final int motif;

  const _SamplePainter(this.color, this.motif);

  @override
  void paint(Canvas canvas, Size size) => ShyrdakPainter.paintCell(
    canvas,
    Offset.zero & size,
    size: motif,
    ground: color,
    thread: ShyrdakPainter.deep(color),
  );

  @override
  bool shouldRepaint(_SamplePainter old) => old.color != color || old.motif != motif;
}

class _YearRug extends StatelessWidget {
  final Shyrdak rug;
  final TransactionCategory? Function(String id) categoryOf;
  final bool isSelected;
  final VoidCallback? onTap;

  const _YearRug({required this.rug, required this.categoryOf, required this.isSelected, required this.onTap});

  static const _names = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', //
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
  ];

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    selected: isSelected,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rug.sewn == 0)
            AspectRatio(
              aspectRatio: ShyrdakPainter.aspectRatio,
              child: DecoratedBox(
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(4)),
              ),
            )
          else
            ShyrdakView(rug: rug, categoryOf: categoryOf),
          const SizedBox(height: 5),
          Text(
            tr(_names[rug.month.month - 1]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}
