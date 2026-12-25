import 'package:flutter/material.dart';
import '../utils/formatters.dart';

class AnimatedCurrencyText extends StatefulWidget {
  final double amount;
  final TextStyle? style;
  final String currency;
  final bool showSign;
  final Duration duration;
  final bool animateOnMount;

  /// Makes the tyiyn and the word «сом» smaller than the som.
  final bool isDisplay;

  /// Stands in place of the word «сом».
  final Widget? sign;

  const AnimatedCurrencyText({
    super.key,
    required this.amount,
    this.style,
    this.currency = 'сом',
    this.showSign = false,
    this.duration = const Duration(milliseconds: 550),
    this.animateOnMount = true,
    this.isDisplay = false,
    this.sign,
  });

  @override
  State<AnimatedCurrencyText> createState() => _AnimatedCurrencyTextState();
}

class _AnimatedCurrencyTextState extends State<AnimatedCurrencyText>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _animation;
  double _currentValue = 0.0;

  @override
  void initState() {
    super.initState();
    final beginVal = widget.animateOnMount ? 0.0 : widget.amount;
    _currentValue = beginVal;

    _animController = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _animation = Tween<double>(begin: beginVal, end: widget.amount).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    _animController.addListener(() {
      _currentValue = _animation.value;
    });

    _animController.forward();
  }

  @override
  void didUpdateWidget(covariant AnimatedCurrencyText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.amount != widget.amount) {
      final fromVal = _currentValue;
      _animation = Tween<double>(begin: fromVal, end: widget.amount).animate(
        CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
      );
      _animController.reset();
      _animController.forward();
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, _) {
        final text = CurrencyFormatter.shown(
          _animation.value,
          currency: widget.currency,
          // A debt must not look like money.
          showSign: widget.showSign || CurrencyFormatter.isBelowZero(_animation.value),
          // The width must not jump while the digits run.
          withDecimals: CurrencyFormatter.showTyiyn && CurrencyFormatter.hasTyiyn(widget.amount),
        );
        return widget.isDisplay ? _buildDisplay(text) : Text(text, style: widget.style);
      },
    );
  }

  Widget _buildDisplay(String text) {
    final unitAt = text.lastIndexOf(widget.currency);
    final number = unitAt == -1 ? text : text.substring(0, unitAt).trimRight();
    final comma = number.indexOf(',');
    final style = widget.style ?? DefaultTextStyle.of(context).style;
    final small = TextStyle(fontSize: (style.fontSize ?? 14) * 0.6, letterSpacing: 0);

    final digits = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: comma == -1 ? number : number.substring(0, comma)),
          if (comma != -1) TextSpan(text: number.substring(comma), style: small),
          if (widget.sign == null && unitAt != -1)
            TextSpan(text: text.substring(number.length), style: small),
        ],
      ),
      style: style,
      semanticsLabel: text,
    );
    final sign = widget.sign;
    if (sign == null) return digits;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [digits, SizedBox(width: (style.fontSize ?? 14) * 0.24), sign],
    );
  }
}
