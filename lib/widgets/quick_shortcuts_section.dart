import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/quick_payment_shortcut.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'glass_container.dart';
import 'transaction_success_overlay.dart';
import '../l10n/tr.dart';

/// Senior-engineered 1-tap quick payment shortcut section.
/// Features:
/// - Native tactile spring feedback on press (Haptic + Scale micro-animations)
/// - Long-press quick management action sheet directly from dashboard
/// - Refined frosted glass pills with custom category accents
/// - Rich configuration modal with Kyrgyz everyday presets (Tulpar, Coffee, Bread, Taxi, Lunch)
/// - Live shortcut preview and real-time account balance indicators
class QuickShortcutsSection extends StatelessWidget {
  final FinanceController controller;

  const QuickShortcutsSection({super.key, required this.controller});

  void _showConfigureModal(BuildContext context) {
    HapticFeedback.selectionClick();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ConfigureShortcutsModal(controller: controller),
    );
  }

  void _onShortcutTap(BuildContext context, QuickPaymentShortcut shortcut) {
    final account = controller.getAccountById(shortcut.accountId);
    controller.executeQuickShortcut(shortcut);
    TransactionSuccessOverlay.show(
      context,
      title: shortcut.title,
      amount: shortcut.amount,
      bankName: account?.bankName ?? tr('Счет'),
      isIncome: false,
      category: controller.getCategoryById(shortcut.categoryId),
    );
  }

  void _showShortcutContextMenu(
    BuildContext context,
    QuickPaymentShortcut shortcut,
  ) {
    HapticFeedback.heavyImpact();
    final account = controller.getAccountById(shortcut.accountId);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textPrimary.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),

                // Shortcut preview header
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: shortcut.color.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        shortcut.icon,
                        color: AppColors.ink(shortcut.color),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(shortcut.title),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${CurrencyFormatter.shown(shortcut.amount)}, ${account?.name ?? tr('счёт удалён')}',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Action: Execute now
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.income.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.flash_on_rounded,
                      color: AppColors.income,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    tr('Записать расход'),
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    tr('Внести {0} в расходы', [CurrencyFormatter.shown(shortcut.amount)]),
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _onShortcutTap(context, shortcut);
                  },
                ),

                Divider(color: AppColors.surfaceElevated, height: 16),

                // Action: Delete shortcut
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.expense.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.expense,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    tr('Удалить эту кнопку'),
                    style: TextStyle(
                      color: AppColors.expense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    controller.deleteQuickShortcut(shortcut.id);
                    Navigator.of(ctx).pop();
                    HapticFeedback.mediumImpact();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(tr('Кнопка «{0}» удалена', [shortcut.title])),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = controller.quickShortcuts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('Записать в один тап'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 8)),
              onPressed: () => _showConfigureModal(context),
              child: Text(tr('Настроить')),
            ),
          ],
        ),
        const SizedBox(height: 4),

        if (list.isEmpty)
          _buildEmptyState(context)
        else
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: list.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                if (index == list.length) {
                  return _buildAddButton(context);
                }

                final item = list[index];
                return _ShortcutPillButton(
                  shortcut: item,
                  onTap: () => _onShortcutTap(context, item),
                  onLongPress: () => _showShortcutContextMenu(context, item),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return InkWell(
      onTap: () => _showConfigureModal(context),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.add_task_rounded,
                color: AppColors.accentText,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Добавьте кнопки частых трат'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tr('Тулпар (20 с), кофе (180 с) или такси'),
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.accentText,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddButton(BuildContext context) {
    return _InteractiveScaleButton(
      onTap: () => _showConfigureModal(context),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: AppColors.textPrimary.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.add_rounded,
                size: 14,
                color: AppColors.accentText,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              tr('Добавить'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Spring-animated interactive shortcut pill with native haptics.
class _ShortcutPillButton extends StatelessWidget {
  final QuickPaymentShortcut shortcut;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ShortcutPillButton({
    required this.shortcut,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: _InteractiveScaleButton(
        onTap: onTap,
        onLongPress: onLongPress,
        child: GlassContainer(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          borderRadius: BorderRadius.circular(24),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(shortcut.icon, color: AppColors.ink(shortcut.color), size: 18),
              const SizedBox(width: 8),
              Text(
                tr(shortcut.title),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                CurrencyFormatter.shown(shortcut.amount),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Micro-interactive spring scale container for native button feel
class _InteractiveScaleButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _InteractiveScaleButton({
    required this.child,
    required this.onTap,
    this.onLongPress,
  });

  @override
  State<_InteractiveScaleButton> createState() =>
      _InteractiveScaleButtonState();
}

class _InteractiveScaleButtonState extends State<_InteractiveScaleButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) {
        setState(() => _isPressed = true);
        HapticFeedback.lightImpact();
      },
      onTapUp: (_) async {
        setState(() => _isPressed = false);
        // Micro-delay so spring release begins cleanly before controller executes
        await Future.delayed(const Duration(milliseconds: 60));
        if (mounted) {
          widget.onTap();
        }
      },
      onTapCancel: () {
        if (mounted) setState(() => _isPressed = false);
      },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _isPressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Rich Configuration & Preset Modal Sheet
class _ConfigureShortcutsModal extends StatefulWidget {
  final FinanceController controller;

  const _ConfigureShortcutsModal({required this.controller});

  @override
  State<_ConfigureShortcutsModal> createState() =>
      _ConfigureShortcutsModalState();
}

class _ConfigureShortcutsModalState extends State<_ConfigureShortcutsModal> {
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  late String _selectedCategoryId;
  late String _selectedAccountId;
  IconData _selectedIcon = Icons.directions_bus_rounded;
  Color _selectedColor = AppColors.catTransport;

  // Everyday presets tailored to Kyrgyzstan & urban life
  static final List<_ShortcutPreset> _presets = [
    _ShortcutPreset(
      title: 'Тулпар',
      amount: 20,
      icon: Icons.directions_bus_rounded,
      color: AppColors.catTransport,
      categoryId: 'cat_transport',
    ),
    _ShortcutPreset(
      title: 'Маршрутка',
      amount: 20,
      icon: Icons.airport_shuttle_rounded,
      color: AppColors.catTransport,
      categoryId: 'cat_transport',
    ),
    _ShortcutPreset(
      title: 'Кофе',
      amount: 180,
      icon: Icons.coffee_rounded,
      color: AppColors.catRestaurants,
      categoryId: 'cat_restaurants',
    ),
    _ShortcutPreset(
      title: 'Лепешка',
      amount: 35,
      icon: Icons.bakery_dining_rounded,
      color: AppColors.catGroceries,
      categoryId: 'cat_groceries',
    ),
    _ShortcutPreset(
      title: 'Яндекс Go',
      amount: 160,
      icon: Icons.local_taxi_rounded,
      color: AppColors.catRestaurants,
      categoryId: 'cat_transport',
    ),
    _ShortcutPreset(
      title: 'Бизнес-ланч',
      amount: 320,
      icon: Icons.restaurant_rounded,
      color: AppColors.catRestaurants,
      categoryId: 'cat_restaurants',
    ),
    _ShortcutPreset(
      title: 'Супермаркет',
      amount: 500,
      icon: Icons.shopping_basket_rounded,
      color: AppColors.catGroceries,
      categoryId: 'cat_groceries',
    ),
    _ShortcutPreset(
      title: 'Аптека',
      amount: 250,
      icon: Icons.medication_rounded,
      color: AppColors.catEntertainment,
      categoryId: 'cat_health',
    ),
  ];

  static const List<IconData> _shortcutIcons = [
    Icons.directions_bus_rounded,
    Icons.airport_shuttle_rounded,
    Icons.local_taxi_rounded,
    Icons.local_gas_station_rounded,
    Icons.restaurant_rounded,
    Icons.coffee_rounded,
    Icons.bakery_dining_rounded,
    Icons.shopping_basket_rounded,
    Icons.shopping_bag_rounded,
    Icons.medication_rounded,
    Icons.fitness_center_rounded,
    Icons.local_car_wash_rounded,
    Icons.water_drop_rounded,
    Icons.phone_android_rounded,
  ];

  static final List<Color> _shortcutColors = [
    AppColors.catTransport,
    AppColors.catGroceries,
    AppColors.catRestaurants,
    AppColors.catShopping,
    AppColors.catEntertainment,
    AppColors.catTransport,
  ];

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.controller.categories.isNotEmpty
        ? widget.controller.categories.first.id
        : 'cat_transport';
    _selectedAccountId = widget.controller.accounts.isNotEmpty
        ? widget.controller.accounts.first.id
        : 'acc_main';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _applyPreset(_ShortcutPreset preset) {
    HapticFeedback.selectionClick();
    _titleController.text = tr(preset.title);
    _amountController.text = preset.amount.toStringAsFixed(0);
    _selectedIcon = preset.icon;
    _selectedColor = preset.color;

    if (widget.controller.getCategoryById(preset.categoryId) != null) _selectedCategoryId = preset.categoryId;
    setState(() {});
  }

  void _addShortcut() {
    final title = _titleController.text.trim();
    final amount =
        double.tryParse(_amountController.text.replaceAll(',', '.')) ?? 0.0;

    if (title.isEmpty) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Укажите название быстрой кнопки'))),
      );
      return;
    }

    if (amount <= 0) {
      HapticFeedback.vibrate();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Укажите корректную сумму платежа'))),
      );
      return;
    }

    widget.controller.addQuickShortcut(
      title: title,
      amount: amount,
      categoryId: _selectedCategoryId,
      accountId: _selectedAccountId,
      icon: _selectedIcon,
      color: _selectedColor,
    );

    HapticFeedback.mediumImpact();
    _titleController.clear();
    _amountController.clear();
    setState(() {});

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(tr('Кнопка «{0}» добавлена на главный экран', [title])),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shortcuts = widget.controller.quickShortcuts;
    final accounts = widget.controller.accounts;
    final categories = widget.controller.categories;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        top: 12,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.textPrimary.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr('Быстрые траты'),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Existing shortcuts list with quick deletion
            if (shortcuts.isNotEmpty) ...[
              Text(
                tr('Ваши кнопки'),
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: shortcuts.map((s) {
                  return Chip(
                    avatar: Icon(s.icon, size: 14, color: AppColors.ink(s.color)),
                    label: Text(
                      '${s.title} (${CurrencyFormatter.shown(s.amount)})',
                    ),
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    backgroundColor: AppColors.textPrimary.withValues(alpha: 0.08),
                    deleteIcon: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AppColors.textMuted,
                    ),
                    onDeleted: () {
                      HapticFeedback.lightImpact();
                      widget.controller.deleteQuickShortcut(s.id);
                      setState(() {});
                    },
                  );
                }).toList(),
              ),
              Divider(color: AppColors.surfaceElevated, height: 26),
            ],

            // Everyday Kyrgyz Presets Row
            Text(
              tr('Готовые варианты'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.accentText,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _presets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final p = _presets[idx];
                  return InkWell(
                    onTap: () => _applyPreset(p),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: p.color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(p.icon, size: 13, color: AppColors.ink(p.color)),
                          const SizedBox(width: 5),
                          Text(
                            tr('{0}, {1} сом', [tr(p.title), p.amount.toInt()]),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary.withValues(alpha: 0.95),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // Live Preview of Current Button
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Text(
                    tr('Вид кнопки: '),
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_selectedIcon, size: 14, color: AppColors.ink(_selectedColor)),
                        const SizedBox(width: 6),
                        Text(
                          _titleController.text.trim().isEmpty
                              ? tr('Название')
                              : _titleController.text.trim(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${_amountController.text.isEmpty ? '0' : _amountController.text} сом',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink(_selectedColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Title & Amount Input Fields
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _titleController,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      labelText: tr('Название (напр. Маршрутка)'),
                      labelStyle: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: AppColors.textPrimary.withValues(alpha: 0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _amountController,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d+[\.,]?\d{0,2}'),
                      ),
                    ],
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      labelText: tr('Сумма'),
                      suffixText: 'сом',
                      suffixStyle: TextStyle(
                        color: AppColors.accentText,
                        fontWeight: FontWeight.w700,
                      ),
                      labelStyle: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: AppColors.textPrimary.withValues(alpha: 0.06),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Select Bank Account (with live balance preview)
            Text(
              tr('Счет списания'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: accounts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final acc = accounts[index];
                  final isSelected = acc.id == _selectedAccountId;
                  return ChoiceChip(
                    selected: isSelected,
                    label: Text(
                      '${acc.name}, ${CurrencyFormatter.shownBalance(acc.balance)}',
                    ),
                    selectedColor: AppColors.iosBlue,
                    backgroundColor: AppColors.textPrimary.withValues(alpha: 0.06),
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected ? AppColors.textPrimary : AppColors.textLight,
                    ),
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedAccountId = acc.id);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // Select Category
            Text(
              tr('Категория расходов'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = categories[index];
                  final isSelected = cat.id == _selectedCategoryId;
                  return ChoiceChip(
                    selected: isSelected,
                    avatar: Icon(
                      cat.icon,
                      size: 13,
                      color: isSelected ? AppColors.textPrimary : cat.color,
                    ),
                    label: Text(cat.name),
                    selectedColor: cat.color,
                    backgroundColor: AppColors.textPrimary.withValues(alpha: 0.06),
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected ? AppColors.textPrimary : AppColors.textLight,
                    ),
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _selectedCategoryId = cat.id;
                        _selectedColor = cat.color;
                        _selectedIcon = cat.icon;
                      });
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            // Color Selector Row
            Text(
              tr('Цвет кнопки'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 34,
              child: Row(
                children: _shortcutColors.map((c) {
                  final isSelected = c == _selectedColor;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedColor = c);
                    },
                    child: Container(
                      width: 28,
                      height: 28,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: isSelected
                            ? Border.all(color: AppColors.textPrimary, width: 2.2)
                            : null,
                      ),
                      child: isSelected
                          ? Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: AppColors.textPrimary,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // Icon Selector Row
            Text(
              tr('Иконка кнопки'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: _shortcutIcons.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final icon = _shortcutIcons[index];
                  final isSelected = icon == _selectedIcon;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedIcon = icon);
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? _selectedColor.withValues(alpha: 0.3)
                            : AppColors.textPrimary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(10),
                        border: isSelected
                            ? Border.all(color: _selectedColor, width: 1.5)
                            : null,
                      ),
                      child: Icon(
                        icon,
                        size: 18,
                        color: isSelected ? AppColors.textPrimary : AppColors.textLight,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 22),

            // Submit Button
            _InteractiveScaleButton(
              onTap: _addShortcut,
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primary, AppColors.warning],
                  ),
                  borderRadius: BorderRadius.circular(16),

                ),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        color: AppColors.onHoney,
                        size: 20,
                      ),
                      SizedBox(width: 6),
                      Text(
                        tr('Создать быструю кнопку'),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.onHoney,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutPreset {
  final String title;
  final double amount;
  final IconData icon;
  final Color color;
  final String categoryId;

  const _ShortcutPreset({
    required this.title,
    required this.amount,
    required this.icon,
    required this.color,
    required this.categoryId,
  });
}
