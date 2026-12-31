import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/bank.dart';
import '../models/transaction_type.dart';
import '../services/mbank_parser_service.dart';
import '../services/widget_launch_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/add_bank_account_modal.dart';
import '../widgets/bank_reading_check.dart';
import '../widgets/missed_notes_card.dart';
import '../widgets/iphone_reading_guide.dart';
import '../widgets/edit_account_modal.dart';
import '../widgets/glass_container.dart';
import '../widgets/surface_list.dart';
import '../l10n/tr.dart';
import '../models/help_topic.dart';
import '../widgets/help.dart';

class MBankSyncScreen extends StatefulWidget {
  final FinanceController controller;

  const MBankSyncScreen({super.key, required this.controller});

  @override
  State<MBankSyncScreen> createState() => _MBankSyncScreenState();
}

class _MBankSyncScreenState extends State<MBankSyncScreen> with WidgetsBindingObserver {
  String _accessibilityState = 'off';
  List<Map<String, dynamic>> _screenLog = const [];
  Set<String> _taughtBanks = const {};
  List<Map<String, dynamic>> _missed = const [];
  bool _isListenerEnabled = false;
  bool _canDrawOverlays = false;
  List<Map<String, dynamic>> _pendingNotifications = [];

  final TextEditingController _testTextController = TextEditingController();
  ParsedMBankNotification? _parsedTestResult;

  final List<String> _sampleNotifications = [
    'Чек с экрана: Оплата Globus 1 250 сом успешно проведена. Доступно: 51 050 сом',
    'Квитанция: Оплата Фаиза 650 сом. Чек №4819. Баланс: 42 100 сом',
    'Оплата Фрунзе 1 420 сом проведена успешно. Остаток: 40 680 сом',
    'Списание 230 сом. Яндекс Такси. Баланс: 40 450 сом',
    'Чек: Оплата Wildberries 3 500 сом выполнено. Доступно: 36 950 сом',
    'Квитанция: Аптека Неман 850 сом. Оплата прошла. Баланс: 36 100 сом',
    'MBank: Зачисление зарплаты 45 000 сом. Баланс: 81 100 сом',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissionAndPending();

    // Default test text
    _testTextController.text = _sampleNotifications[0];
    _updateParsedResult(_testTextController.text);

    _testTextController.addListener(() {
      _updateParsedResult(_testTextController.text);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _testTextController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissionAndPending();
    }
  }

  Future<void> _checkPermissionAndPending() async {
    final accessibilityState = await WidgetLaunchService.getAccessibilityState();
    final screenLog = await WidgetLaunchService.getBankScreenLog();
    final taughtBanks = await WidgetLaunchService.getTaughtBanks();
    final missed = await WidgetLaunchService.getMissedNotes();
    final listenerEnabled = await WidgetLaunchService.isNotificationListenerEnabled();
    final canDrawOverlays = await WidgetLaunchService.canDrawOverlays();
    final rawPending = await WidgetLaunchService.getPendingBankNotifications();

    List<Map<String, dynamic>> pendingList = [];
    try {
      final decoded = jsonDecode(rawPending);
      if (decoded is List) {
        pendingList = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _accessibilityState = accessibilityState;
        _screenLog = screenLog;
        _taughtBanks = taughtBanks;
        _missed = missed;
        _isListenerEnabled = listenerEnabled;
        _canDrawOverlays = canDrawOverlays;
        _pendingNotifications = pendingList;
      });
    }
  }

  void _updateParsedResult(String text) {
    final parsed = MBankParserService.parse(text);
    if (mounted) {
      setState(() {
        _parsedTestResult = parsed;
      });
    }
  }

  Future<void> _answerMissed(Map<String, dynamic> note, bool? isIncome) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = isIncome == null ? null : widget.controller.importBankEvent({...note, 'isIncome': isIncome});
    // Without the rate of its currency it waits further.
    final isWaiting = result?.outcome == BankEventOutcome.unknownRate;
    if (!isWaiting) await WidgetLaunchService.forgetMissedNote('${note['eventId']}');
    if (result != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isWaiting ? tr('Нет курса этой валюты. Обновите курсы в настройках') : tr('Операция записана'),
          ),
        ),
      );
    }
    await _checkPermissionAndPending();
  }

  Future<void> _importPendingNotifications() async {
    if (_pendingNotifications.isEmpty) return;
    HapticFeedback.heavyImpact();

    int count = 0;
    for (final event in _pendingNotifications) {
      final result = widget.controller.importBankEvent(event);
      if (result.outcome == BankEventOutcome.added) count++;
    }

    await WidgetLaunchService.clearPendingBankNotifications();
    await _checkPermissionAndPending();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppColors.income, width: 1),
          ),
          content: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppColors.income, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('Записано операций: {0}', [count]),
                  style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
    }
  }

  void _applyParsedToBalance() {
    if (_parsedTestResult == null) return;
    HapticFeedback.mediumImpact();

    if (_parsedTestResult!.isBalanceOnly) {
      if (_parsedTestResult!.balanceAfter != null && _parsedTestResult!.balanceAfter! > 0) {
        widget.controller.updateScrapedBankBalance(
          _parsedTestResult!.bank?.name ?? 'MBank',
          _parsedTestResult!.balanceAfter!,
          digits: _parsedTestResult!.cardLastDigits,
          isTrusted: true,
        );
      }
    } else {
      widget.controller.addMBankAutoTransaction(
        title: _parsedTestResult!.title,
        amount: _parsedTestResult!.amount,
        type: _parsedTestResult!.type,
        categoryId: _parsedTestResult!.categoryId,
        note: tr('Введено вручную: {0}', [_parsedTestResult!.rawText]),
        balanceAfter: _parsedTestResult!.balanceAfter,
        isBalanceOnly: _parsedTestResult!.isBalanceOnly,
        bankName: _parsedTestResult!.bank?.name,
        cardDigits: _parsedTestResult!.cardLastDigits,
      );
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: _parsedTestResult!.type == TransactionType.income
                ? AppColors.income
                : AppColors.expense,
            width: 1,
          ),
        ),
        content: Row(
          children: [
            Icon(
              _parsedTestResult!.type == TransactionType.income
                  ? Icons.arrow_downward_rounded
                  : Icons.arrow_upward_rounded,
              color: _parsedTestResult!.type == TransactionType.income
                  ? AppColors.income
                  : AppColors.expense,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                tr('Записано: {0} ({1})', [_parsedTestResult!.title, CurrencyFormatter.format(_parsedTestResult!.amount)]),
                style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool get _isIphone => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        title: Text(
          tr('Запись платежей из банка'),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          const HelpButton(HelpTopic.banks),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: AppColors.textSecondary),
            tooltip: tr('Проверить статус'),
            onPressed: _checkPermissionAndPending,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              if (_isIphone) const IphoneReadingGuide() else _buildPermissions(),
              const SizedBox(height: 16),
              if (_missed.isNotEmpty) ...[
                MissedNotesCard(notes: _missed, onAnswer: _answerMissed),
                const SizedBox(height: 16),
              ],
              if (!_isIphone) BankReadingCheck(
                state: _accessibilityState,
                missed: _missed,
                log: _screenLog,
                taughtBanks: _taughtBanks,
                ownBanks: {
                  for (final account in widget.controller.accounts)
                    ?Bank.of(account.bankName)?.name,
                },
                onChanged: _checkPermissionAndPending,
                onEnterBalance: (bank) {
                  final account = widget.controller.accounts
                      .where((a) => Bank.of(a.bankName)?.name == bank)
                      .firstOrNull;
                  if (account != null) {
                    EditAccountForm.show(context, widget.controller, account);
                  } else {
                    AddBankAccountModal.show(context, widget.controller);
                  }
                },
              ),
              const SizedBox(height: 16),

              // 3. Pending Queue Card
              if (_pendingNotifications.isNotEmpty) ...[
                _buildPendingQueueCard(),
                const SizedBox(height: 16),
              ],

              // 4. Test Sandbox / Simulator
              _buildSandboxSection(),
              const SizedBox(height: 20),

              // 5. Instructions and Privacy Notice
              _buildPrivacyNotice(),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  /// What the app needs from Android to record payments on its own.
  Widget _buildPermissions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text(
            tr('Чем больше разрешено, тем меньше придётся вводить руками. '
            'Достаточно первого пункта.'),
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        SurfaceList(
          children: [
            _buildPermission(
              icon: Icons.document_scanner_outlined,
              title: tr('Чтение чека с экрана'),
              subtitle:
                  tr('Когда MBank, Simbank, Bakai, Optima или другой банк '
                  'показывает чек или остаток, операция и баланс записываются '
                  'на счёт этого банка'),
              isGranted: _accessibilityState == 'on',
              onTap: WidgetLaunchService.openAccessibilitySettings,
            ),
            _buildPermission(
              icon: Icons.notifications_none_rounded,
              title: tr('Уведомления банка'),
              subtitle:
                  tr('Для поступлений и списаний, когда банк закрыт или экран '
                  'заблокирован'),
              isGranted: _isListenerEnabled,
              onTap: WidgetLaunchService.openNotificationListenerSettings,
            ),
            _buildPermission(
              icon: Icons.pause_circle_outline_rounded,
              title: tr('Пауза перед переводом'),
              subtitle:
                  tr('Окно поверх банка спросит, нужна ли эта трата, пока деньги '
                  'ещё на счёте'),
              isGranted: _canDrawOverlays,
              onTap: WidgetLaunchService.requestOverlayPermission,
            ),
            SurfaceRow(
              icon: Icons.battery_saver_rounded,
              title: tr('Работа в фоне'),
              subtitle:
                  tr('Xiaomi, Vivo и Samsung останавливают фоновые приложения. '
                  'Включите автозапуск и снимите ограничение батареи'),
              onTap: WidgetLaunchService.openBatterySettings,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPermission({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isGranted,
    required VoidCallback onTap,
  }) {
    return SurfaceRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: onTap,
      trailing: isGranted
          ? Icon(
              Icons.check_circle_rounded,
              color: AppColors.income,
              semanticLabel: tr('Разрешено'),
            )
          : Text(
              tr('Включить'),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.accentText,
              ),
            ),
    );
  }

  Widget _buildPendingQueueCard() {
    return GlassContainer(
      borderRadius: BorderRadius.circular(22),
      surfaceColor: AppColors.surface.withValues(alpha: 0.75),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.mark_email_unread_rounded, color: AppColors.iosBlue, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('Ждут записи: {0}', [_pendingNotifications.length]),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tr('Пришли, пока приложение было закрыто.'),
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),

          // Items preview list
          ..._pendingNotifications.take(4).map((item) {
            final title = item['title'] as String? ?? '';
            final body = item['body'] as String? ?? '';
            final source = item['source'] as String? ?? 'notification';
            final isScreen = source == 'accessibility_screen';

            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.textPrimary.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    isScreen ? Icons.document_scanner_rounded : Icons.notifications_rounded,
                    size: 15,
                    color: isScreen ? AppColors.iosBlue : AppColors.iosBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$title: $body',
                      style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: (isScreen ? AppColors.iosBlue : AppColors.iosBlue)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      isScreen ? tr('С экрана') : tr('Уведомление'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isScreen ? AppColors.iosBlue : AppColors.iosBlue,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _importPendingNotifications,
                  icon: const Icon(Icons.done_all_rounded, size: 16, color: AppColors.onHoney),
                  label: Text(
                    tr('Записать все'),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.onHoney),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () async {
                  HapticFeedback.selectionClick();
                  await WidgetLaunchService.clearPendingBankNotifications();
                  await _checkPermissionAndPending();
                },
                child: Text(
                  tr('Очистить'),
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSandboxSection() {
    final parsed = _parsedTestResult;

    return GlassContainer(
      borderRadius: BorderRadius.circular(22),
      surfaceColor: AppColors.surface.withValues(alpha: 0.7),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.science_rounded, color: AppColors.accentText, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('Проверить на примере'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            tr('Выберите пример или вставьте текст из банка. Так видно, что приложение запишет.'),
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),

          // Sample chips row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _sampleNotifications.map((sample) {
                final isSelected = _testTextController.text == sample;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _testTextController.text = sample;
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary.withValues(alpha: 0.2)
                            : AppColors.textPrimary.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        sample.length > 28 ? '${sample.substring(0, 28)}...' : sample,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected ? AppColors.accentText : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          // Input field
          TextField(
            controller: _testTextController,
            maxLines: 3,
            style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: tr('Вставьте текст квитанции или уведомления...'),
              hintStyle: TextStyle(color: AppColors.textMuted),
              filled: true,
              fillColor: AppColors.textPrimary.withValues(alpha: 0.05),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.textPrimary.withValues(alpha: 0.1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: AppColors.primary),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Parsed output card
          if (parsed != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (parsed.type == TransactionType.income ? AppColors.income : AppColors.expense)
                    .withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            parsed.type == TransactionType.income
                                ? Icons.arrow_downward_rounded
                                : Icons.arrow_upward_rounded,
                            size: 16,
                            color: parsed.type == TransactionType.income
                                ? AppColors.income
                                : AppColors.expense,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            parsed.type == TransactionType.income ? tr('Доход') : tr('Расход'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: parsed.type == TransactionType.income
                                  ? AppColors.income
                                  : AppColors.expense,
                            ),
                          ),
                          if (parsed.isSalary) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                tr('Зарплата'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accentText,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        '${parsed.type == TransactionType.income ? '+' : '−'}${CurrencyFormatter.format(parsed.amount)}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: parsed.type == TransactionType.income
                              ? AppColors.income
                              : AppColors.expense,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('Название: {0}', [parsed.title]),
                    style: TextStyle(fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                  ),
                  if (parsed.balanceAfter != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      tr('Баланс после операции: {0}', [CurrencyFormatter.format(parsed.balanceAfter!)]),
                      style: TextStyle(fontSize: 13, color: AppColors.textPrimary.withValues(alpha: 0.7)),
                    ),
                  ],
                  if (parsed.cardLastDigits != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      tr('Карта: *{0}', [parsed.cardLastDigits]),
                      style: TextStyle(fontSize: 13, color: AppColors.textPrimary.withValues(alpha: 0.7)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _applyParsedToBalance,
                      icon: const Icon(Icons.add_task_rounded, size: 16, color: Colors.black),
                      label: Text(
                        tr('Записать операцию'),
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.black),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.textPrimary.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: AppColors.textMuted, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('Суммы в тексте нет. Попробуйте: «MBank: Оплата 1250 сом, Globus».'),
                      style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPrivacyNotice() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        tr('Приложение не знает паролей и не входит в банк. Чеки и уведомления '
        'разбираются на телефоне и никуда не отправляются.'),
        style: TextStyle(
          fontSize: 13,
          height: 1.45,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
