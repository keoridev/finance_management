import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/tr.dart';
import '../services/phone_lock.dart';
import '../state/app_lock.dart';
import '../state/appearance_settings.dart';
import '../theme/app_colors.dart';
import '../widgets/code_pad.dart';
import '../widgets/glass_container.dart';
import '../widgets/surface_list.dart';

/// The code, the fingerprint and the hidden sums.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  static void open(BuildContext context) =>
      Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => const SecurityScreen()));

  /// For the row in the settings.
  static String get state => !AppLock.instance.isOn
      ? tr('Выключен. Приложение открывается сразу')
      : AppLock.instance.usesBiometrics
      ? tr('Код и отпечаток или лицо')
      : tr('Включён код');

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> with WidgetsBindingObserver {
  final AppLock _lock = AppLock.instance;
  Biometrics _biometrics = Biometrics.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A finger may have been added in the phone settings.
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final biometrics = await _lock.phone.biometrics();
    if (mounted) setState(() => _biometrics = biometrics);
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggleCode(bool isOn) async {
    if (!isOn) {
      if (await CodeScreen.confirm(context)) await _lock.turnOff();
      return;
    }
    if (!await CodeScreen.create(context) || !mounted) return;
    if (_biometrics != Biometrics.ready) return _say(tr('Код включён'));
    final wants = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Входить ещё и по отпечатку или лицу?')),
        content: Text(tr('Так быстрее. Код останется запасным способом.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Только код'))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Включить'))),
        ],
      ),
    );
    if (wants ?? false) await _toggleBiometrics(true);
  }

  Future<void> _toggleBiometrics(bool isOn) async {
    final isDone = await _lock.setBiometrics(isOn);
    if (mounted && !isDone) _say(tr('Телефон не узнал вас. Вход по коду работает'));
  }

  Future<void> _changeCode() async {
    if (!await CodeScreen.confirm(context) || !mounted) return;
    if (await CodeScreen.create(context) && mounted) _say(tr('Код изменён'));
  }

  void _chooseDelay() => SheetFrame.show<void>(
    context,
    title: tr('Когда снова спрашивать код'),
    child: Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Считается время, пока открыто другое приложение или погашен экран.'),
            style: TextStyle(fontSize: 14, height: 1.4, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          for (final delay in LockDelay.values)
            Material(
              type: MaterialType.transparency,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  delay.title,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                ),
                trailing: delay == _lock.delay ? Icon(Icons.check_rounded, color: AppColors.accentText) : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _lock.setDelay(delay);
                  Navigator.of(context).pop();
                },
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => GlassBackgroundScaffold(
    appBar: AppBar(title: Text(tr('Вход и защита'))),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: ListenableBuilder(
          listenable: Listenable.merge([_lock, AppearanceSettings.instance]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              Text(
                tr('Код нужен, если телефон берут дети, друзья или коллеги. Включать его не обязательно.'),
                style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 10),
              SurfaceList(
                children: [
                  SurfaceRow.toggle(
                    icon: Icons.lock_outline_rounded,
                    title: tr('Код для входа'),
                    subtitle: tr('Четыре цифры, которые знаете только вы'),
                    value: _lock.isOn,
                    onChanged: _toggleCode,
                  ),
                  if (_lock.isOn) ...[
                    if (_biometrics != Biometrics.none)
                      SurfaceRow.toggle(
                        icon: Icons.fingerprint_rounded,
                        title: tr('Отпечаток или лицо'),
                        subtitle: _biometrics == Biometrics.empty
                            ? tr('Сначала добавьте отпечаток или лицо в настройках телефона')
                            : tr('Вместо кода, как при разблокировке телефона'),
                        value: _lock.usesBiometrics,
                        onChanged: _biometrics == Biometrics.empty ? null : _toggleBiometrics,
                      ),
                    SurfaceRow(
                      icon: Icons.schedule_rounded,
                      title: tr('Когда снова спрашивать код'),
                      subtitle: switch (_lock.delay) {
                        LockDelay.none => tr('Сразу, как только вы вышли, даже чтобы выбрать фото'),
                        LockDelay.minute => tr('Если вас не было больше минуты'),
                        LockDelay.five => tr('Если вас не было больше 5 минут'),
                      },
                      onTap: _chooseDelay,
                    ),
                    SurfaceRow(
                      icon: Icons.password_rounded,
                      title: tr('Сменить код'),
                      subtitle: tr('Сначала понадобится нынешний'),
                      onTap: _changeCode,
                    ),
                  ],
                ],
              ),
              SectionTitle(tr('Суммы')),
              SurfaceList(
                children: [
                  SurfaceRow.toggle(
                    icon: Icons.visibility_off_outlined,
                    title: tr('Скрыть суммы'),
                    subtitle: tr('Вместо денег звёздочки: в приложении, на виджетах и в напоминаниях'),
                    value: AppearanceSettings.instance.areSumsHidden,
                    onChanged: (_) => AppearanceSettings.instance.toggleSums(),
                  ),
                ],
              ),
              if (_lock.isOn) ...[
                const SizedBox(height: 22),
                Text(
                  tr('Код закрывает само приложение. Виджеты на рабочем столе и уведомления видны и без него, '
                      'для них есть «Скрыть суммы». Файлы резервной копии и Excel кодом не защищены.'),
                  style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Sets a new code, or asks for the one there is.
class CodeScreen extends StatefulWidget {
  final bool isNew;

  const CodeScreen({super.key, required this.isNew});

  static Future<bool> create(BuildContext context) => _open(context, isNew: true);

  static Future<bool> confirm(BuildContext context) => _open(context, isNew: false);

  static Future<bool> _open(BuildContext context, {required bool isNew}) async =>
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => CodeScreen(isNew: isNew)),
      ) ??
      false;

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  String? _first;
  bool _isDifferent = false;

  void _close() => Navigator.of(context).pop(true);

  String? _onCode(String code) {
    if (!widget.isNew) {
      if (AppLock.instance.pause > Duration.zero) return tr('Слишком много неверных кодов. Попробуйте позже');
      if (!AppLock.instance.check(code)) return tr('Код не подошёл. Попробуйте ещё раз');
      _close();
      return null;
    }
    final first = _first;
    if (first == null) {
      setState(() {
        _first = code;
        _isDifferent = false;
      });
      return null;
    }
    if (first != code) {
      setState(() {
        _first = null;
        _isDifferent = true;
      });
      return null;
    }
    AppLock.instance.setCode(code).then((_) {
      if (mounted) _close();
    });
    return null;
  }

  @override
  Widget build(BuildContext context) => CodePad(
    title: !widget.isNew
        ? tr('Введите нынешний код')
        : _first == null
        ? tr('Придумайте код')
        : tr('Повторите код'),
    hint: !widget.isNew
        ? null
        : _first != null
        ? tr('Чтобы не ошибиться')
        : _isDifferent
        ? tr('Коды не совпали. Начните сначала')
        : tr('Четыре цифры. Не берите 1234 и год рождения'),
    onCode: _onCode,
    leading: IconButton(
      tooltip: tr('Закрыть'),
      icon: const Icon(Icons.close_rounded, color: AppColors.onHoney),
      onPressed: () => Navigator.of(context).pop(false),
    ),
  );
}
