import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/goal_pace.dart';
import '../models/goal_picture.dart';
import '../models/savings_goal.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/sound_player.dart';
import 'goal_mosaic.dart';
import 'surface_list.dart';
import '../l10n/tr.dart';

double? _sumIn(TextEditingController field) {
  final value = double.tryParse(field.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'));
  return value != null && value.isFinite && value > 0 ? value : null;
}

String _plain(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);

final _sumOnly = FilteringTextInputFormatter.allow(RegExp(r'^\d+[.,]?\d{0,2}'));

/// When the goal is reached, or what is needed to know it.
String goalPaceText(SavingsGoal goal, GoalPace? pace) {
  if (goal.isCompleted) return tr('Собрано');
  if (pace == null) return tr('Отложите ещё несколько раз, и станет видно, когда накопится');
  final now = DateTime.now();
  final isSoon = pace.date.difference(now).inDays < 300;
  return tr('Если откладывать так же, накопится к {0}', [
    isSoon ? AppDateFormatter.formatDayMonth(pace.date) : AppDateFormatter.formatFullDate(pace.date),
  ]);
}

/// The picture of one goal. Money is put in here, and the new pieces fall into
/// place at once.
class GoalSheet extends StatefulWidget {
  final FinanceController controller;
  final String goalId;

  /// How much to offer to put in.
  final double amount;

  const GoalSheet({super.key, required this.controller, required this.goalId, this.amount = 1000});

  static Future<void> show(BuildContext context, FinanceController controller, SavingsGoal goal, {double amount = 1000}) =>
      SheetFrame.show<void>(
        context,
        title: tr(goal.title),
        child: GoalSheet(controller: controller, goalId: goal.id, amount: amount),
      );

  @override
  State<GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends State<GoalSheet> {
  late final _amount = TextEditingController(text: _plain(widget.amount));
  late String _accountId = (widget.controller.accounts.where((a) => a.balance > 0).firstOrNull ??
          widget.controller.accounts.first)
      .id;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _put(SavingsGoal goal, double sum) {
    final isDone = widget.controller.depositToGoal(goalId: goal.id, amount: sum, fromAccountId: _accountId);
    if (!isDone) return;
    // The keyboard would cover the picture.
    FocusManager.instance.primaryFocus?.unfocus();
    SoundPlayer.playAtmSound();
  }

  Future<void> _delete(SavingsGoal goal) async {
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Удалить цель?')),
        content: Text(tr('Записи о том, что вы откладывали, останутся в операциях.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('Оставить'))),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.expense),
            child: Text(tr('Удалить')),
          ),
        ],
      ),
    );
    if (isSure != true || !mounted) return;
    Navigator.of(context).pop();
    widget.controller.deleteSavingsGoal(goal.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final goal = widget.controller.savingsGoals.where((g) => g.id == widget.goalId).firstOrNull;
      if (goal == null) return const SizedBox.shrink();
      final account = widget.controller.getAccountById(_accountId);
      final sum = _sumIn(_amount);
      final isShort = account != null && sum != null && sum > account.balance;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GoalMosaic(picture: goal.picture, progress: goal.progress, seed: goal.id.hashCode, radius: 18),
          const SizedBox(height: 14),
          _GoalMoney(goal: goal, size: 24),
          const SizedBox(height: 4),
          Text(
            goalPaceText(goal, widget.controller.paceOf(goal)),
            style: TextStyle(fontSize: 14, height: 1.35, color: AppColors.textSecondary),
          ),
          if (!goal.isCompleted) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_sumOnly],
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
              decoration: InputDecoration(
                labelText: tr('Сколько отложить'),
                suffixText: 'сом',
                errorText: isShort
                    ? tr('На счёте {0}', [CurrencyFormatter.shownBalance(account.balance)])
                    : null,
              ),
            ),
            if (widget.controller.accounts.length > 1) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final a in widget.controller.accounts)
                    ChoiceChip(
                      label: Text(tr(a.name)),
                      selected: a.id == _accountId,
                      onSelected: (_) => setState(() => _accountId = a.id),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: sum == null || isShort ? null : () => _put(goal, sum),
              child: Text(tr('Отложить')),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => EditGoalSheet.show(context, widget.controller, goal: goal),
                  child: Text(tr('Изменить')),
                ),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () => _delete(goal),
                  style: TextButton.styleFrom(foregroundColor: AppColors.expense),
                  child: Text(tr('Удалить')),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

/// «12 000 из 50 000 сом», the first number is the one to see.
class _GoalMoney extends StatelessWidget {
  final SavingsGoal goal;
  final double size;

  const _GoalMoney({required this.goal, required this.size});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text.rich(
      TextSpan(
        text: CurrencyFormatter.shown(goal.currentAmount),
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: AppColors.textPrimary,
        ),
        children: [
          TextSpan(
            text: ' ${tr('из {0}', [CurrencyFormatter.shown(goal.targetAmount)])}',
            style: TextStyle(
              fontSize: size * 0.62,
              fontWeight: FontWeight.w500,
              letterSpacing: 0,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

/// A new goal, or the correction of an old one. The picture follows the name
/// until the person picks one.
class EditGoalSheet extends StatefulWidget {
  final FinanceController controller;
  final SavingsGoal? goal;

  const EditGoalSheet({super.key, required this.controller, this.goal});

  static Future<void> show(BuildContext context, FinanceController controller, {SavingsGoal? goal}) =>
      SheetFrame.show<void>(
        context,
        title: goal == null ? tr('Новая цель накопления') : tr('Изменить цель'),
        child: EditGoalSheet(controller: controller, goal: goal),
      );

  @override
  State<EditGoalSheet> createState() => _EditGoalSheetState();
}

class _EditGoalSheetState extends State<EditGoalSheet> {
  late final _title = TextEditingController(text: tr(widget.goal?.title ?? ''));
  late final _target = TextEditingController(
    text: widget.goal == null ? '' : _plain(widget.goal!.targetAmount),
  );
  late GoalPicture? _picked = widget.goal?.picture;

  GoalPicture get _picture => _picked ?? GoalPicture.guess(_title.text);

  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
    super.dispose();
  }

  void _save(String title, double target) {
    final goal = widget.goal;
    HapticFeedback.mediumImpact();
    if (goal == null) {
      widget.controller.addSavingsGoal(
        title: title,
        targetAmount: target,
        icon: Icons.savings_rounded,
        color: AppColors.iosPurple,
        picture: _picture,
      );
    } else {
      widget.controller.editSavingsGoal(
        goal.id,
        // The name of the first goal is kept in Russian.
        title: title == tr(goal.title) ? goal.title : title,
        targetAmount: target,
        picture: _picture,
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final title = _title.text.trim();
    final target = _sumIn(_target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _title,
          autofocus: widget.goal == null,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: tr('Название цели'),
            hintText: tr('Например: Поездка на Иссык-Куль'),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _target,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_sumOnly],
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: tr('Сколько нужно'), suffixText: 'сом'),
        ),
        const SizedBox(height: 16),
        Text(tr('Картинка'), style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.35,
          children: [
            for (final picture in GoalPicture.values)
              Semantics(
                button: true,
                selected: picture == _picture,
                label: picture.title,
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _picked = picture);
                  },
                  child: Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: picture == _picture
                          ? Border.all(color: AppColors.textPrimary, width: 3)
                          : null,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: 160,
                          child: GoalMosaic(key: ValueKey(picture), picture: picture, progress: 1, radius: 0),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(_picture.title, style: TextStyle(fontSize: 14, color: AppColors.textPrimary)),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: title.isEmpty || target == null ? null : () => _save(title, target),
          child: Text(widget.goal == null ? tr('Создать цель') : tr('Сохранить')),
        ),
      ],
    );
  }
}

/// One goal on a screen: the only one is shown large, several as rows.
class GoalRow extends StatelessWidget {
  final FinanceController controller;
  final SavingsGoal goal;
  final bool isLarge;

  const GoalRow({super.key, required this.controller, required this.goal, this.isLarge = false});

  @override
  Widget build(BuildContext context) {
    final pace = controller.paceOf(goal);
    final mosaic = GoalMosaic(
      picture: goal.picture,
      progress: goal.progress,
      seed: goal.id.hashCode,
      radius: isLarge ? 18 : 12,
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr(goal.title),
          maxLines: isLarge ? 1 : 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 2),
        _GoalMoney(goal: goal, size: isLarge ? 20 : 17),
        // How to make the date known is said once, in the sheet of the goal.
        if (goal.isCompleted || pace != null) ...[
          const SizedBox(height: 2),
          Text(
            goalPaceText(goal, pace),
            style: TextStyle(fontSize: 13, height: 1.35, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          HapticFeedback.lightImpact();
          GoalSheet.show(context, controller, goal);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: isLarge
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [mosaic, const SizedBox(height: 12), text],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 128, child: mosaic),
                    const SizedBox(width: 14),
                    Expanded(child: text),
                  ],
                ),
        ),
      ),
    );
  }
}
