import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../theme/app_colors.dart';

/// The sum as it is typed: digits, one comma and up to two digits after it.
class TypedAmount extends ValueNotifier<String> {
  TypedAmount([double amount = 0]) : super(_write(amount));

  static const int _maxDigits = 9;

  static String _write(double amount) => amount <= 0
      ? ''
      : amount.toStringAsFixed(amount % 1 == 0 ? 0 : 2).replaceAll('.', ',');

  double get amount => double.tryParse(value.replaceAll(',', '.')) ?? 0;

  void set(double amount) => value = _write(amount);

  void add(String key) {
    final comma = value.indexOf(',');
    if (key == ',') {
      if (comma < 0) value = value.isEmpty ? '0,' : '$value,';
    } else if (comma >= 0) {
      if (value.length - comma <= 2) value += key;
    } else if (value == '0' || value.isEmpty) {
      value = key;
    } else if (value.length < _maxDigits) {
      value += key;
    }
  }

  void erase() {
    if (value.isNotEmpty) value = value.substring(0, value.length - 1);
  }

  /// 12500,5 is shown as 12 500,5.
  String get shown {
    if (value.isEmpty) return '0';
    final parts = value.split(',');
    final whole = parts.first.replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => '\u00A0');
    return [whole, ...parts.skip(1)].join(',');
  }
}

/// Digits of our own: the sheet does not wait for the keyboard of the phone.
class AmountPad extends StatelessWidget {
  final TypedAmount amount;

  const AmountPad({super.key, required this.amount});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final row in const ['123', '456', '789', ',0<'])
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final key in row.split('')) Expanded(child: _key(key))],
          ),
        ),
    ],
  );

  Widget _key(String key) {
    final isErase = key == '<';
    return Semantics(
      button: true,
      label: isErase ? tr('Стереть') : key,
      excludeSemantics: true,
      child: PressArea(
        onTap: () {
          HapticFeedback.selectionClick();
          isErase ? amount.erase() : amount.add(key);
        },
        onLongPress: isErase ? () => amount.value = '' : null,
        child: Center(
          child: isErase
              ? Icon(Icons.backspace_outlined, size: 24, color: AppColors.textSecondary)
              : Text(
                  key,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
        ),
      ),
    );
  }
}

/// Darkens while it is held. Much lighter than an ink ripple, and there are
/// two dozen of them in the sheet.
class PressArea extends StatefulWidget {
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final Widget child;

  const PressArea({super.key, required this.onTap, this.onLongPress, this.color, required this.child});

  @override
  State<PressArea> createState() => _PressAreaState();
}

class _PressAreaState extends State<PressArea> {
  bool _isHeld = false;

  void _hold(bool isHeld) => setState(() => _isHeld = isHeld);

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: widget.onTap,
    onLongPress: widget.onLongPress,
    onTapDown: (_) => _hold(true),
    onTapUp: (_) => _hold(false),
    onTapCancel: () => _hold(false),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: _isHeld ? AppColors.surfaceElevated : widget.color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: widget.child,
    ),
  );
}
