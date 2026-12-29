import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/account.dart';
import '../models/receipt.dart';
import '../models/transaction.dart';
import '../models/transaction_type.dart';
import '../services/receipt_reader.dart';
import '../services/receipt_vision_service.dart';
import '../state/finance_controller.dart';
import '../theme/app_colors.dart';
import '../utils/clock.dart';
import '../utils/formatters.dart';
import '../widgets/capybara.dart';
import '../widgets/receipt_paper.dart';
import '../widgets/surface_list.dart';
import '../l10n/tr.dart';

/// A photo of a paper receipt becomes a record. Everything is read on the
/// phone: the sum from the QR code, the purchases from the letters.
class ReceiptScannerScreen extends StatefulWidget {
  final FinanceController controller;

  const ReceiptScannerScreen({super.key, required this.controller});

  @override
  State<ReceiptScannerScreen> createState() => _ReceiptScannerScreenState();
}

class _ReceiptScannerScreenState extends State<ReceiptScannerScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _line;

  File? _photo;
  Receipt? _receipt;
  bool _isReading = false;
  bool _isAsking = false;
  String? _problem;
  bool _hasKey = false;

  /// What the person has chosen instead of the guess.
  String? _categoryId;
  String? _accountId;
  bool _isChoosingCategory = false;
  bool _isChoosingAccount = false;

  /// An answer that comes after a new photo was taken is not needed.
  int _turn = 0;

  FinanceController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _line = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
    ReceiptVisionService.isAvailable.then((has) {
      if (mounted) setState(() => _hasKey = has);
    });
  }

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  Future<void> _take(ImageSource source) async {
    HapticFeedback.lightImpact();
    final XFile? picked;
    try {
      // Long receipts have small letters, so the photo stays large.
      picked = await ImagePicker().pickImage(source: source, maxWidth: 3000, maxHeight: 3000, imageQuality: 88);
    } catch (e) {
      debugPrint('[ReceiptScanner] $e');
      if (mounted) setState(() => _problem = tr('Телефон не дал открыть камеру. Проверьте разрешение в настройках.'));
      return;
    }
    if (picked == null || !mounted) return;
    await _read(File(picked.path));
  }

  Future<void> _read(File photo) async {
    final turn = ++_turn;
    bool isOld() => !mounted || turn != _turn;
    setState(() {
      _photo = photo;
      _receipt = null;
      _problem = null;
      _isReading = true;
      _categoryId = _accountId = null;
      _isChoosingCategory = _isChoosingAccount = false;
    });
    if (!MediaQuery.disableAnimationsOf(context)) _line.repeat(reverse: true);

    final qr = await ReceiptReader.readQr(photo.path);
    if (isOld()) return;
    if (qr != null && qr.total > 0) {
      HapticFeedback.mediumImpact();
      setState(() => _receipt = qr);
    }
    final letters = await ReceiptReader.readText(photo.path);
    if (isOld()) return;
    _line.stop();
    final read = (_receipt ?? qr ?? const Receipt()).withMore(letters);
    setState(() {
      _isReading = false;
      if (read.isEmpty) {
        _problem = tr('Не вижу на снимке чек. Расправьте его, снимите сверху и при хорошем свете.');
      } else {
        if (_receipt == null) HapticFeedback.mediumImpact();
        _receipt = read;
      }
    });
  }

  Future<void> _ask(Future<Receipt?> Function() from, String failure) async {
    final turn = _turn;
    setState(() {
      _isAsking = true;
      _problem = null;
    });
    final found = await from();
    if (!mounted || turn != _turn) return;
    setState(() {
      _isAsking = false;
      if (found == null) {
        _problem = failure;
      } else {
        _receipt = found.withMore(_receipt ?? const Receipt());
      }
    });
  }

  Account get _account {
    final accounts = _controller.accounts;
    final chosen = accounts.where((a) => a.id == _accountId).firstOrNull;
    if (chosen != null) return chosen;
    if (_receipt?.isCash ?? false) {
      final cash = accounts.where((a) => a.type == AccountType.cash).firstOrNull;
      if (cash != null) return cash;
    }
    return accounts.first;
  }

  String get _category {
    final id = _categoryId ?? ReceiptReader.categoryOf(_receipt!);
    return _controller.getCategoryById(id) == null ? 'cat_other_expense' : id;
  }

  /// A misread date must not hide the record in another year.
  DateTime get _date {
    final now = Clock.now();
    final date = _receipt?.date;
    if (date == null || date.isAfter(now) || now.difference(date).inDays > 180) return now;
    return date;
  }

  String get _title => _receipt!.shop.isEmpty ? tr('Покупка') : _receipt!.shop;

  String? get _note {
    final lines = _receipt!.lines;
    if (lines.isEmpty) return null;
    return tr('По чеку: {0}', [
      [for (final l in lines) '${l.name} ${CurrencyFormatter.format(l.sum)}'].join(', '),
    ]);
  }

  void _save() {
    HapticFeedback.heavyImpact();
    final id = FinanceController.newTransactionId();
    final receipt = _receipt!;
    _controller.addTransaction(
      id: id,
      title: _title,
      amount: receipt.total,
      date: _date,
      type: TransactionType.expense,
      categoryId: _category,
      accountId: _account.id,
      note: _note,
    );
    if (_photo case final photo?) _controller.setTransactionPhoto(id, photo.path);
    _close(tr('Записано: {0}, {1}', [_title, CurrencyFormatter.format(receipt.total)]));
  }

  void _attach(Transaction to) {
    HapticFeedback.mediumImpact();
    if (_photo case final photo?) _controller.setTransactionPhoto(to.id, photo.path);
    final note = _note;
    if (note != null && (to.comment ?? '').isEmpty) _controller.updateTransactionComment(to.id, note);
    _close(tr('Чек приложен: {0}', [tr(to.title)]));
  }

  void _close(String told) {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(persist: false, content: Text(told)));
  }

  Future<void> _edit({required String title, required String value, required bool isSum}) async {
    final text = TextEditingController(text: value)
      ..selection = TextSelection(baseOffset: 0, extentOffset: value.length);
    final written = await SheetFrame.show<String>(
      context,
      title: title,
      child: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: text,
              autofocus: true,
              keyboardType: isSum ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(fontSize: 18, color: AppColors.textPrimary),
              onSubmitted: (v) => Navigator.of(context).pop(v),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(text.text),
              child: Text(tr('Готово')),
            ),
          ],
        ),
      ),
    );
    if (written == null || !mounted) return;
    final receipt = _receipt ?? const Receipt();
    setState(() {
      if (!isSum) {
        _receipt = receipt.corrected(shop: written.trim());
        return;
      }
      final sum = double.tryParse(written.replaceAll(RegExp(r'[\s\u00A0]'), '').replaceAll(',', '.'));
      if (sum == null || sum <= 0) return;
      _problem = null;
      _receipt = receipt.corrected(total: (sum * 100).round() / 100);
    });
  }

  void _editTotal() => _edit(
    title: tr('Сумма чека'),
    value: (_receipt?.total ?? 0) == 0 ? '' : ReceiptView.quantity(_receipt!.total),
    isSum: true,
  );

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(tr('Чек'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: receipt == null && !_isReading
                  ? _empty()
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      children: [
                        if (receipt == null) _reading() else ..._result(receipt),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: receipt != null
                  ? Row(
                      children: [
                        IconButton(
                          tooltip: tr('Снять ещё раз'),
                          onPressed: () => _take(ImageSource.camera),
                          icon: Icon(Icons.photo_camera_outlined, color: AppColors.accentText),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: receipt.total > 0 ? _save : null,
                            child: Text(tr('Записать расход')),
                          ),
                        ),
                      ],
                    )
                  : _isReading
                  ? const SizedBox(height: 48)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _take(ImageSource.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: Text(tr('Снять чек')),
                        ),
                        const SizedBox(height: 4),
                        TextButton.icon(
                          onPressed: () => _take(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined, size: 20),
                          label: Text(tr('Выбрать снимок')),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          Capybara(size: 150, face: _problem == null ? CapybaraFace.happy : CapybaraFace.surprised),
          const SizedBox(height: 20),
          Text(
            _problem == null ? tr('Снимите чек целиком, вместе с QR-кодом') : tr('Не получилось'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, height: 1.25, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 10),
          Text(
            _problem ??
                tr('По QR-коду узнаем точную сумму, по буквам покупки. Снимок читается на телефоне, интернет не нужен.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.45, color: AppColors.textSecondary),
          ),
          if (_problem != null && _photo != null) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: _editTotal, child: Text(tr('Ввести сумму самому'))),
            if (_hasKey)
              TextButton(
                onPressed: _isAsking ? null : _askGemini,
                child: Text(_isAsking ? tr('Читаю…') : tr('Прочитать через Gemini')),
              ),
          ],
        ],
      ),
    ),
  );

  void _askGemini() => _ask(
    () => ReceiptVisionService.read(_photo!),
    tr('Gemini не ответил. Проверьте интернет и ключ.'),
  );

  Widget _reading() => ReceiptPaper(
    padding: EdgeInsets.zero,
    child: SizedBox(
      height: 420,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            _photo!,
            fit: BoxFit.cover,
            cacheWidth: 900,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
          AnimatedBuilder(
            animation: _line,
            builder: (context, _) => Align(
              alignment: Alignment(0, Curves.easeInOut.transform(_line.value) * 1.9 - 0.95),
              child: Container(height: 3, color: AppColors.primary),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: AppColors.surface.withValues(alpha: 0.94),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Text(
                tr('Читаю чек…'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _result(Receipt receipt) {
    final known = _isReading ? null : _controller.paymentOfReceipt(receipt.total, _date);
    final category = _controller.getCategoryById(_category);
    final canAsk = receipt.link != null && !_isReading && (receipt.lines.isEmpty || !receipt.addsUp);
    return [
      TweenAnimationBuilder<double>(
        // The paper comes out of the printer once.
        tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0.25, end: 1),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, part, child) => ClipRect(
          child: Align(alignment: Alignment.bottomCenter, heightFactor: part, child: child),
        ),
        child: ReceiptView(
          receipt: receipt,
          isReading: _isReading,
          onShop: () => _edit(title: tr('Где куплено'), value: receipt.shop, isSum: false),
          onTotal: _editTotal,
        ),
      ),
      const SizedBox(height: 14),
      if (_problem != null)
        _hint(_problem!, AppColors.expense)
      else if (!_isReading && !receipt.isTotalSure)
        _hint(tr('Итога на снимке не видно, это сумма покупок. Сверьте её с чеком, нажмите на сумму, чтобы исправить.'), AppColors.warning)
      else if (!_isReading && receipt.lines.isNotEmpty && !receipt.addsUp)
        _hint(tr('Итог верный, а часть покупок не прочиталась.'), AppColors.textSecondary),
      SurfaceList(
        children: [
          if (known != null)
            SurfaceRow(
              icon: Icons.link_rounded,
              title: tr('Эта оплата уже записана: {0}', [tr(known.title)]),
              subtitle: tr('Приложите чек к ней, чтобы не записать дважды'),
              action: RowAction(label: tr('Приложить чек'), onPressed: () => _attach(known)),
            ),
          if (canAsk)
            SurfaceRow(
              icon: Icons.format_list_bulleted_rounded,
              title: tr('Взять точный список покупок'),
              subtitle: _isAsking
                  ? tr('Спрашиваю…')
                  : tr('С сайта налоговой, нужен интернет. Туда уйдёт только номер этого чека'),
              onTap: _isAsking
                  ? null
                  : () => _ask(
                      () => ReceiptReader.fetch(receipt.link!),
                      tr('Сайт налоговой не ответил. Сумма всё равно верная, можно записать без списка.'),
                    ),
            ),
          SurfaceRow(
            icon: category?.icon ?? Icons.category_outlined,
            iconColor: category == null ? null : AppColors.ink(category.color),
            title: category?.name ?? tr('Без категории'),
            subtitle: tr('Категория'),
            trailing: _arrow(_isChoosingCategory),
            onTap: () => setState(() => _isChoosingCategory = !_isChoosingCategory),
          ),
          if (_isChoosingCategory)
            _chips([
              for (final c in _controller.categories)
                if (c.type == TransactionType.expense) (c.id, c.name),
            ], _category, (id) {
              _categoryId = id;
              _isChoosingCategory = false;
            }),
          SurfaceRow(
            icon: Icons.account_balance_wallet_outlined,
            title: _account.name,
            subtitle: tr('Чем оплачено'),
            trailing: _arrow(_isChoosingAccount),
            onTap: () => setState(() => _isChoosingAccount = !_isChoosingAccount),
          ),
          if (_isChoosingAccount)
            _chips([for (final a in _controller.accounts) (a.id, a.name)], _account.id, (id) {
              _accountId = id;
              _isChoosingAccount = false;
            }),
        ],
      ),
    ];
  }

  Widget _arrow(bool isOpen) =>
      Icon(isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 22, color: AppColors.textMuted);

  Widget _hint(String text, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: TextStyle(fontSize: 14, height: 1.4, color: color)),
  );

  Widget _chips(List<(String, String)> all, String chosen, void Function(String) onChosen) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final (id, name) in all)
        ChoiceChip(
          label: Text(name),
          selected: id == chosen,
          onSelected: (_) {
            HapticFeedback.selectionClick();
            setState(() => onChosen(id));
          },
        ),
    ],
    ),
  );
}
