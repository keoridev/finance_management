import 'dart:async';
import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../state/app_lock.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import 'capybara.dart';
import 'code_pad.dart';

/// Lies over all the screens. They stay as they were and come back after the
/// code: a half-written expense is not lost.
class LockGate extends StatelessWidget {
  final Widget child;

  const LockGate({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppLock.instance,
    builder: (context, _) {
      final lock = AppLock.instance;
      return Stack(
        fit: StackFit.expand,
        children: [
          // Not painted, not read aloud, no keyboard and no motion.
          Offstage(
            offstage: lock.isLocked,
            child: TickerMode(
              enabled: !lock.isLocked,
              child: ExcludeFocus(excluding: lock.isLocked, child: child),
            ),
          ),
          if (lock.isLocked)
            const LockScreen()
          else if (lock.isCovered)
            ColoredBox(
              color: AppColors.background,
              child: Center(child: Capybara(size: 120, clothes: AppearanceSettings.instance.clothes)),
            ),
        ],
      );
    },
  );
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final AppLock _lock = AppLock.instance;
  Timer? _second;
  bool _isForgotten = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _lock.unlockWithBiometrics());
    _wait();
  }

  @override
  void dispose() {
    _second?.cancel();
    super.dispose();
  }

  /// Counts the pause down.
  void _wait() {
    _second?.cancel();
    if (_lock.pause == Duration.zero) return;
    _second = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_lock.pause == Duration.zero) timer.cancel();
      setState(() {});
    });
  }

  String? get _pauseText {
    final pause = _lock.pause;
    if (pause == Duration.zero) return null;
    final seconds = pause.inSeconds + 1;
    return tr('Слишком много неверных кодов. Подождите {0}', [
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
    ]);
  }

  String? _check(String code) {
    if (_lock.pause == Duration.zero && _lock.unlock(code)) return null;
    _wait();
    return tr('Код не подошёл. Попробуйте ещё раз');
  }

  @override
  Widget build(BuildContext context) {
    if (_isForgotten) return _buildForgotten();
    return CodePad(
      title: tr('Введите код'),
      blocked: _pauseText,
      onCode: _check,
      onBiometrics: _lock.usesBiometrics ? _lock.unlockWithBiometrics : null,
      footer: TextButton(
        onPressed: () => setState(() => _isForgotten = true),
        child: Text(tr('Не помню код')),
      ),
    );
  }

  Widget _buildForgotten() => Material(
    color: AppColors.background,
    child: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(child: Capybara(size: 110, clothes: AppearanceSettings.instance.clothes)),
                const SizedBox(height: 20),
                Text(
                  tr('Не помню код'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 10),
                Text(
                  _lock.canRecover
                      ? tr('Подтвердите, что телефон ваш: тем же кодом, узором или паролем, которым вы его '
                            'разблокируете. Код приложения выключится, записи останутся. Новый код можно '
                            'задать в настройках.')
                      : tr('На телефоне не было блокировки экрана, поэтому проверить, что он ваш, нельзя. '
                            'Остаётся удалить приложение и поставить его снова. Записи вернутся, только если '
                            'есть резервная копия.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 22),
                if (_lock.canRecover)
                  ElevatedButton(onPressed: _lock.recover, child: Text(tr('Подтвердить'))),
                TextButton(
                  onPressed: () => setState(() => _isForgotten = false),
                  child: Text(tr('Назад к вводу кода')),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
