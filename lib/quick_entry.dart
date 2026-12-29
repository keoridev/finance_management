import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/tr.dart';
import 'services/phrase_parser.dart';
import 'services/quick_book.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'utils/formatters.dart';
import 'widgets/capybara.dart';
import 'widgets/felt_ornament.dart';
import 'widgets/phrase_sheet.dart';
import 'widgets/surface_list.dart';

/// Writing down without opening the app. Both functions are started by the
/// native side in an engine of their own; main() is not called.
const _channel = MethodChannel('com.example.finance_management/phrase');

/// Without a window: reads the answers to notifications, the words told to
/// Siri and those from the watch, and tells the category of a payment.
@pragma('vm:entry-point')
Future<void> phraseReader() async {
  WidgetsFlutterBinding.ensureInitialized();
  _channel.setMethodCallHandler(
    (call) async {
      final asked = call.arguments;
      if (call.method == 'category') {
        final event = jsonDecode(asked as String) as Map<String, dynamic>;
        final answer = await QuickBook.categoryOf(event);
        return answer == null ? null : jsonEncode(answer);
      }
      if (call.method == 'learn') {
        await QuickBook.learn(asked['shop'] as String, asked['category'] as String);
        return null;
      }
      if (call.method != 'read') return null;
      // A phrase from the watch may arrive hours after it was said.
      final at = asked is Map ? asked['at'] as int? : null;
      return QuickBook.answer(
        asked is Map ? asked['text'] as String : asked as String,
        now: at == null || at <= 0 ? null : DateTime.fromMillisecondsSinceEpoch(at),
      );
    },
  );
  await _channel.invokeMethod<void>('ready');
}

/// The window over other apps, opened by the button in the shade.
@pragma('vm:entry-point')
Future<void> quickMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final book = await QuickBook.open();
  runApp(QuickEntryApp(book: book));
}

class QuickEntryApp extends StatelessWidget {
  final QuickBook book;

  const QuickEntryApp({super.key, required this.book});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ARC Finance',
    debugShowCheckedModeBanner: false,
    color: Colors.transparent,
    theme: AppTheme.current,
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: const [Locale('ru', 'RU'), Locale('ky', 'KG')],
    locale: AppLanguage.current == AppLanguage.ky ? const Locale('ky', 'KG') : const Locale('ru', 'RU'),
    home: QuickEntryPage(book: book),
  );
}

/// The phone listens first. What was understood is recorded at once and shown
/// for a moment, with a way back.
class QuickEntryPage extends StatefulWidget {
  final QuickBook book;

  const QuickEntryPage({super.key, required this.book});

  @override
  State<QuickEntryPage> createState() => _QuickEntryPageState();
}

class _QuickEntryPageState extends State<QuickEntryPage> {
  static const _shownFor = Duration(seconds: 5);

  List<PhraseEntry> _saved = [];
  List<String> _ids = [];
  Map<String, String> _chosen = {};
  String _said = '';
  bool _isWriting = false;
  Timer? _closing;

  @override
  void initState() {
    super.initState();
    _hear();
  }

  @override
  void dispose() {
    _closing?.cancel();
    super.dispose();
  }

  /// The window of the phone was opened before Flutter has started.
  Future<void> _hear() async {
    String? heard;
    try {
      heard = await _channel.invokeMethod<String>('heard');
    } catch (_) {
      // No speech recognition on this phone: there is the keyboard.
    }
    if (!mounted) return;
    _said = heard ?? '';
    final entries = widget.book.read(_said);
    if (entries.isEmpty) return setState(() => _isWriting = true);
    await _save(entries, const {});
  }

  Future<void> _save(List<PhraseEntry> entries, Map<String, String> chosen) async {
    final events = QuickBook.events(entries, chosen: chosen, said: _said);
    await _channel.invokeMethod<void>('save', jsonEncode(events));
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _saved = entries;
      _chosen = chosen;
      _ids = [for (final e in events) e['eventId'] as String];
      _isWriting = false;
    });
    // Those who listen to the screen need their own time.
    if (!MediaQuery.accessibleNavigationOf(context)) _closing = Timer(_shownFor, _close);
  }

  Future<void> _undo() async {
    _closing?.cancel();
    await _channel.invokeMethod<void>('undo', _ids);
  }

  Future<void> _correct() async {
    await _undo();
    if (mounted) setState(() => _isWriting = true);
  }

  void _close() => _channel.invokeMethod<void>('close');

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (_, _) => _close(),
    child: Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              label: tr('Закрыть'),
              button: true,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close),
            ),
          ),
          if (_isWriting || _saved.isNotEmpty)
            Align(
              alignment: Alignment.bottomCenter,
              child: _Rising(
                key: ValueKey(_isWriting),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Listener(
                    // A finger on the window: the person is still reading.
                    onPointerDown: (_) => _closing?.cancel(),
                    child: _isWriting
                        ? SheetFrame(
                            title: tr('Записать фразой'),
                            child: PhraseForm(
                              accounts: widget.book.accounts,
                              categories: widget.book.categories,
                              initialText: _said,
                              onListen: () => _channel.invokeMethod<String>('listen'),
                              onSave: _save,
                            ),
                          )
                        : SheetFrame(title: tr('Записано'), child: _done()),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _done() {
    final isOne = _saved.length == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
          builder: (context, part, _) => FeltOrnament(color: AppColors.primary, height: 24, progress: part),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Capybara(size: 84, face: CapybaraFace.happy),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final e in _saved.take(4)) isOne ? _large(e) : _small(e),
                  if (_saved.length > 4)
                    Text(
                      tr('и ещё {0}', [_saved.length - 4]),
                      style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: () => _undo().then((_) => _close()),
                child: Text(tr('Отменить')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton(onPressed: _correct, child: Text(tr('Исправить'))),
            ),
          ],
        ),
      ],
    );
  }

  String _sum(PhraseEntry e) =>
      '${e.isWithdrawal ? '' : e.isIncome ? '+ ' : '- '}${CurrencyFormatter.shown(e.amount)}';

  Widget _large(PhraseEntry e) {
    final account = widget.book.accounts.where((a) => a.id == e.accountId).followedBy(widget.book.accounts).firstOrNull;
    final category = widget.book.categories.where((c) => c.id == (_chosen[e.title] ?? e.categoryId)).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr(e.title),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            _sum(e),
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: e.isIncome ? AppColors.income : AppColors.textPrimary,
            ),
          ),
        ),
        Text(
          [?category?.name, ?account?.name].join(', '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _small(PhraseEntry e) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            tr(e.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 16, color: AppColors.textPrimary),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          _sum(e),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: e.isIncome ? AppColors.income : AppColors.textPrimary,
          ),
        ),
      ],
    ),
  );
}

/// Comes up from the edge of the screen once.
class _Rising extends StatelessWidget {
  final Widget child;

  const _Rising({super.key, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 0 : 1, end: 0),
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOutCubic,
    builder: (context, part, child) => FractionalTranslation(translation: Offset(0, part), child: child),
    child: child,
  );
}
