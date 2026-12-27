import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../models/card_background.dart';
import '../state/app_lock.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import '../utils/clock.dart';
import 'capybara.dart';
import 'card_background_view.dart';
import 'felt_ornament.dart';

/// The capybara on the coloured felt, four lozenges and the digits.
class CodePad extends StatefulWidget {
  final String title;
  final String? hint;

  /// Why no code is taken now, instead of [hint].
  final String? blocked;

  /// Null: right. Otherwise the text under the title; the typed code is erased.
  final String? Function(String code) onCode;

  /// The key with the finger is shown when it is not null.
  final VoidCallback? onBiometrics;

  /// Below the digits.
  final Widget? footer;

  /// In the corner: closes the screen.
  final Widget? leading;

  const CodePad({
    super.key,
    required this.title,
    this.hint,
    this.blocked,
    required this.onCode,
    this.onBiometrics,
    this.footer,
    this.leading,
  });

  @override
  State<CodePad> createState() => _CodePadState();
}

class _CodePadState extends State<CodePad> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  String _typed = '';
  String? _error;
  bool _isRight = false;

  @override
  void didUpdateWidget(CodePad old) {
    super.didUpdateWidget(old);
    if (old.title == widget.title) return;
    // The next step of the same screen.
    _typed = '';
    _isRight = false;
    _error = null;
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _add(String digit) {
    if (widget.blocked != null || _typed.length >= AppLock.codeLength) return;
    HapticFeedback.selectionClick();
    setState(() {
      _typed += digit;
      _error = null;
    });
    if (_typed.length < AppLock.codeLength) return;
    final code = _typed;
    // The last lozenge is painted first.
    Timer(const Duration(milliseconds: 90), () {
      if (!mounted) return;
      final error = widget.onCode(code);
      if (!mounted) return;
      setState(() {
        _error = error;
        _isRight = error == null;
        if (error != null) _typed = '';
      });
      if (error == null) return;
      HapticFeedback.heavyImpact();
      if (!MediaQuery.disableAnimationsOf(context)) _shake.forward(from: 0);
    });
  }

  void _erase() {
    if (_typed.isEmpty || _typed.length == AppLock.codeLength) return;
    HapticFeedback.selectionClick();
    setState(() => _typed = _typed.substring(0, _typed.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.blocked ?? _error;
    return Material(
      color: AppColors.background,
      child: LayoutBuilder(
        builder: (context, box) {
          final padding = MediaQuery.paddingOf(context);
          final free = box.maxHeight - padding.vertical;
          final key = (free / 9).clamp(50.0, 76.0);
          final face = (free * 0.17).clamp(70.0, 132.0);
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildFelt(padding.top, face, free),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    child: Column(
                      children: [
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 6),
                        // Two lines are always kept, so the digits do not jump.
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(38)),
                          child: Text(
                            error ?? widget.hint ?? '',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.35,
                              color: error == null ? AppColors.textSecondary : AppColors.expense,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _buildLozenges(),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(bottom: padding.bottom + 10),
                    child: Column(
                      children: [
                        for (final row in const ['123', '456', '789'])
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [for (final digit in row.split('')) _buildDigit(digit, key)],
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            widget.onBiometrics == null
                                ? SizedBox(width: key + 28)
                                : _buildKey(
                                    key,
                                    label: tr('Войти по отпечатку или лицу'),
                                    onTap: widget.onBiometrics!,
                                    child: Icon(Icons.fingerprint_rounded, size: 32, color: AppColors.accentText),
                                  ),
                            _buildDigit('0', key),
                            _buildKey(
                              key,
                              label: tr('Стереть'),
                              onTap: _erase,
                              child: Icon(Icons.backspace_outlined, size: 24, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                        SizedBox(height: 44, child: Center(child: widget.footer)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFelt(double top, double face, double free) {
    final isTall = free > 620;
    return ColoredBox(
      color: AppColors.primary,
      child: Stack(
        children: [
          Positioned.fill(
            child: CardBackgroundView(background: CardBackground.theme, color: AppColors.primary, depth: 0.07),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: top + (isTall ? 36 : 12)),
              Center(
                child: Capybara(
                  size: face,
                  clothes: AppearanceSettings.instance.clothes,
                  face: _isRight
                      ? CapybaraFace.happy
                      : Clock.isBedtime && _typed.isEmpty
                      ? CapybaraFace.asleep
                      : CapybaraFace.calm,
                ),
              ),
              RotatedBox(
                quarterTurns: FeltPattern.current.isUpright ? 0 : 2,
                child: FeltOrnament(color: AppColors.background, height: 24),
              ),
            ],
          ),
          if (widget.leading != null) Positioned(top: top + 4, left: 4, child: widget.leading!),
        ],
      ),
    );
  }

  Widget _buildLozenges() => Semantics(
    label: tr('Введено цифр: {0} из {1}', [_typed.length, AppLock.codeLength]),
    child: AnimatedBuilder(
      animation: _shake,
      builder: (context, child) => Transform.translate(
        offset: Offset(math.sin(_shake.value * math.pi * 5) * 9 * (1 - _shake.value), 0),
        child: child,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < AppLock.codeLength; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              child: Transform.rotate(
                angle: math.pi / 4,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    color: i < _typed.length ? AppColors.primary : AppColors.surfaceElevated,
                    border: Border.all(
                      color: i < _typed.length ? AppColors.primaryShade : AppColors.textMuted,
                      width: 1.5,
                    ),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _buildDigit(String digit, double size) => _buildKey(
    size,
    label: digit,
    onTap: () => _add(digit),
    child: Text(
      digit,
      textScaler: TextScaler.noScaling,
      style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
    ),
  );

  Widget _buildKey(double size, {required String label, required VoidCallback onTap, required Widget child}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: size / 2,
        child: SizedBox.square(dimension: size, child: Center(child: child)),
      ),
    ),
  );
}
