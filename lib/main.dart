import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/tr.dart';
// Started by the native side, so it has to be compiled into the app.
export 'quick_entry.dart' show phraseReader, quickMain;
import 'screens/splash_screen.dart';
import 'services/backup_service.dart';
import 'services/merchant_memory_service.dart';
import 'services/widget_launch_service.dart';
import 'state/app_lock.dart';
import 'state/appearance_settings.dart';
import 'state/finance_controller.dart';
import 'utils/formatters.dart';
import 'theme/app_theme.dart';
import 'widgets/lock_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await MerchantMemoryService.init();
  await AppearanceSettings.instance.load();
  await BackupService.instance.load();
  // Before the app: the lock is the first to hear about the button «back».
  WidgetsBinding.instance.addObserver(AppLock.instance);
  await AppLock.instance.load();
  final controller = FinanceController();
  await controller.loadFromStorage();

  try {
    await WidgetLaunchService.syncBalanceToWidget(
      controller.totalBalance,
      streak: controller.noSpendStreak,
      isWinterChecked: controller.isWinterCheckedToday,
      lastWinterCheckIn: controller.lastWinterCheckInDate,
      accountName: controller.activeAccountLabel,
      todaySpent: controller.todaySpentLabel,
      quickButtons: controller.quickButtonsForWidget,
      allowance: controller.widgetAllowance,
    );
  } catch (_) {}

  runApp(FinanceApp(controller: controller));
}

class FinanceApp extends StatefulWidget {
  final FinanceController? controller;
  const FinanceApp({super.key, this.controller});

  @override
  State<FinanceApp> createState() => _FinanceAppState();
}

class _FinanceAppState extends State<FinanceApp> with WidgetsBindingObserver {
  late final FinanceController _controller;
  AppLanguage _language = AppLanguage.current;
  bool _areSumsHidden = CurrencyFormatter.isHidden;

  @override
  void initState() {
    super.initState();
    AppearanceSettings.instance.addListener(_repaint);
    WidgetsBinding.instance.addObserver(this);
    _controller = widget.controller ?? FinanceController();
    if (widget.controller == null) {
      _controller.loadFromStorage();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) AppearanceSettings.instance.dayChanged();
  }

  @override
  void didChangePlatformBrightness() => AppearanceSettings.instance.phoneBrightnessChanged();

  /// Colours and sums are read directly by the widgets, so all of them are
  /// built again. The open screens stay open.
  void _repaint() {
    if (_areSumsHidden != CurrencyFormatter.isHidden) {
      _areSumsHidden = CurrencyFormatter.isHidden;
      _controller.syncWidgets();
      _controller.renewReminders();
    }
    if (_language != AppLanguage.current) {
      _language = AppLanguage.current;
      _controller.languageChanged();
    }
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
    setState(() {});
  }

  @override
  void dispose() {
    AppearanceSettings.instance.removeListener(_repaint);
    WidgetsBinding.instance.removeObserver(this);
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ARC Finance',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.current,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemBars,
        child: LockGate(child: child!),
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ru', 'RU'),
        Locale('ky', 'KG'),
        Locale('en', 'US'),
      ],
      locale: AppLanguage.current == AppLanguage.ky ? const Locale('ky', 'KG') : const Locale('ru', 'RU'),
      home: SplashScreen(controller: _controller),
    );
  }
}
