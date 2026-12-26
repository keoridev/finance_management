import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/debt.dart';
import '../state/debt_book.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/debt_sheets.dart';
import '../widgets/glass_container.dart';
import '../widgets/surface_list.dart';
import '../l10n/tr.dart';

/// Who owes whom. A debt that is closed here is struck through and folded away.
class DebtsScreen extends StatefulWidget {
  final FinanceController controller;

  const DebtsScreen({super.key, required this.controller});

  static Future<void> open(BuildContext context, FinanceController controller) =>
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => DebtsScreen(controller: controller)));

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  FinanceController get controller => widget.controller;

  /// How the debts looked before the last change.
  Map<int, Debt> _wereOpen = const {};

  /// Closed a moment ago, as they were while open. They are still being folded.
  final Map<int, Debt> _closing = {};

  Map<int, Debt> get _openNow => {
    for (final d in controller.debts.all)
      if (d.isOpen) d.id: d,
  };

  @override
  void initState() {
    super.initState();
    _wereOpen = _openNow;
    controller.debts.addListener(_onChanged);
  }

  @override
  void dispose() {
    controller.debts.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {
      if (!MediaQuery.disableAnimationsOf(context)) {
        for (final before in _wereOpen.values) {
          if (controller.debts.byId(before.id)?.isOpen == false) _closing[before.id] = before;
        }
      }
      // Deleted, or open again: nothing to fold.
      _closing.removeWhere((id, _) => controller.debts.byId(id)?.isOpen != false);
      _wereOpen = _openNow;
    });
  }

  Widget _row(Debt debt) => _closing.containsKey(debt.id)
      ? _ClosingRow(
          key: ValueKey(('closing', debt.id)),
          onDone: () => setState(() => _closing.remove(debt.id)),
          child: DebtRow(debt: debt, controller: controller),
        )
      : DebtRow(key: ValueKey(debt.id), debt: debt, controller: controller);

  @override
  Widget build(BuildContext context) {
    final book = controller.debts;
    List<Debt> shown({required bool isMine}) => DebtBook.sorted([
      ...book.open(isMine: isMine),
      ..._closing.values.where((d) => d.isMine == isMine),
    ]);
    final theirs = shown(isMine: false);
    final mine = shown(isMine: true);
    final closed = book.closed.where((d) => !_closing.containsKey(d.id)).toList();
    return GlassBackgroundScaffold(
      appBar: AppBar(title: Text(tr('Долги'))),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    if (theirs.isEmpty && mine.isEmpty)
                      Text(
                        tr('Запишите, кто вам должен и кому должны вы. Когда от этого человека '
                        'придёт перевод, долг закроется сам. В день возврата придёт напоминание.'),
                        style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
                      ),
                    if (theirs.isNotEmpty)
                      _Group(
                        title: tr('Вам должны'),
                        total: book.total(isMine: false),
                        color: AppColors.income,
                        rows: [for (final debt in theirs) _row(debt)],
                      ),
                    if (theirs.isNotEmpty && mine.isNotEmpty) const SizedBox(height: 26),
                    if (mine.isNotEmpty)
                      _Group(
                        title: tr('Вы должны'),
                        total: book.total(isMine: true),
                        color: AppColors.expense,
                        rows: [for (final debt in mine) _row(debt)],
                      ),
                    if (closed.isNotEmpty) ...[
                      SectionTitle(tr('Закрытые')),
                      for (final debt in closed) DebtRow(debt: debt, controller: controller),
                    ],
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => AddDebtSheet.show(context, controller),
                      child: Text(tr('Записать долг')),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String title;
  final double total;
  final Color color;
  final List<Widget> rows;

  const _Group({required this.title, required this.total, required this.color, required this.rows});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
      Text(
        CurrencyFormatter.shown(total),
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: color),
      ),
      const SizedBox(height: 6),
      ...rows,
    ],
  );
}

/// The last look at a closed debt: a line goes through it, then the row folds in
/// two like a sheet of paper.
class _ClosingRow extends StatefulWidget {
  final Widget child;
  final VoidCallback onDone;

  const _ClosingRow({super.key, required this.child, required this.onDone});

  @override
  State<_ClosingRow> createState() => _ClosingRowState();
}

class _ClosingRowState extends State<_ClosingRow> with SingleTickerProviderStateMixin {
  // The first quarter is for the sheet that goes down.
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final _line = CurvedAnimation(parent: _time, curve: const Interval(0.24, 0.52, curve: Curves.easeInOut));
  late final _fold = CurvedAnimation(parent: _time, curve: const Interval(0.62, 1, curve: Curves.easeInOutCubic));

  @override
  void initState() {
    super.initState();
    _time.forward().then((_) {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _line.dispose();
    _fold.dispose();
    _time.dispose();
    super.dispose();
  }

  Widget _half(Widget child, {required bool isTop}) {
    final edge = isTop ? Alignment.topCenter : Alignment.bottomCenter;
    final angle = _fold.value * math.pi / 2;
    return ClipRect(
      child: Align(
        alignment: edge,
        heightFactor: math.cos(angle),
        child: Transform(
          alignment: edge,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateX(isTop ? angle : -angle),
          child: ClipRect(child: Align(alignment: edge, heightFactor: 0.5, child: child)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _time,
      builder: (context, _) {
        final row = CustomPaint(foregroundPainter: _StrikePainter(_line.value, AppColors.textPrimary), child: widget.child);
        if (_fold.value == 0) return row;
        return Column(
          children: [
            _half(row, isTop: true),
            ExcludeSemantics(child: _half(row, isTop: false)),
          ],
        );
      },
    ),
  );
}

class _StrikePainter extends CustomPainter {
  final double progress;
  final Color color;

  const _StrikePainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    // Through the name on the left and the sum on the right.
    final from = Offset(0, size.height * 0.35), to = Offset(size.width, size.height * 0.51);
    canvas.drawLine(
      from,
      Offset.lerp(from, to, progress)!,
      Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter old) => old.progress != progress || old.color != color;
}

/// One debt: the person, when to give back, what is left.
class DebtRow extends StatelessWidget {
  final Debt debt;
  final FinanceController controller;

  const DebtRow({super.key, required this.debt, required this.controller});

  String _state(DateTime now) {
    if (!debt.isOpen) return tr('Закрыт {0}', [AppDateFormatter.formatDay(debt.payments.last.date)]);
    final due = debt.due;
    final parts = [
      if (due != null)
        debt.isOverdue(now)
            ? tr('Надо было вернуть {0}', [AppDateFormatter.formatDay(due)])
            : tr('Вернуть {0}', [AppDateFormatter.formatShortDate(due).toLowerCase()]),
      if (debt.note.isNotEmpty) debt.note,
    ];
    return parts.isEmpty ? tr('С {0}', [AppDateFormatter.formatDay(debt.date)]) : parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final isLate = debt.isOverdue(DateTime.now());
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          DebtSheet.show(context, controller, debt.id);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.person,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: debt.isOpen ? AppColors.textPrimary : AppColors.textSecondary,
                        decoration: debt.isOpen ? null : TextDecoration.lineThrough,
                        decorationColor: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _state(DateTime.now()),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: isLate ? AppColors.expense : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    CurrencyFormatter.shown(debt.isOpen ? debt.left : debt.amount),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: debt.isOpen ? AppColors.textPrimary : AppColors.textSecondary,
                    ),
                  ),
                  if (debt.isOpen && debt.paid > 0)
                    Text(
                      tr('из {0}', [CurrencyFormatter.shown(debt.amount)]),
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
