import 'dart:typed_data';
import '../l10n/tr.dart';
import '../models/transaction_type.dart';
import '../state/finance_controller.dart';
import 'xlsx_writer.dart';

/// The records as a workbook: the operations, the months, the categories and
/// the accounts.
abstract final class ExcelExport {
  static const String type = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static String nameFor(DateTime? from, DateTime? end) {
    String month(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}';
    if (from == null || end == null) return 'arc-finance.xlsx';
    final last = DateTime(end.year, end.month, end.day - 1);
    return month(from) == month(last)
        ? 'arc-finance-${month(from)}.xlsx'
        : 'arc-finance-${month(from)}_${month(last)}.xlsx';
  }

  /// Operations from [from] up to [end], or all of them.
  static Uint8List build(FinanceController controller, {DateTime? from, DateTime? end}) {
    final list = [
      for (final t in controller.transactions)
        if ((from == null || !t.date.isBefore(from)) && (end == null || t.date.isBefore(end))) t,
    ];
    XlsxCell head(String text) => XlsxCell(text, XlsxStyle.bold);
    XlsxCell money(double v, {bool isBold = false}) =>
        XlsxCell((v * 100).round() / 100, isBold ? XlsxStyle.boldMoney : XlsxStyle.money);
    String account(String? id) => id == null ? '' : tr(controller.getAccountById(id)?.name ?? '');
    String category(String id) => controller.getCategoryById(id)?.name ?? '';

    final months = <DateTime, (double, double)>{};
    final categories = <(TransactionType, String), (double, int)>{};
    for (final t in list) {
      if (t.type == TransactionType.transfer) continue;
      final month = DateTime(t.date.year, t.date.month);
      final (income, spent) = months[month] ?? (0.0, 0.0);
      months[month] = t.type == TransactionType.income
          ? (income + t.amount, spent)
          : (income, spent + t.amount);
      final (sum, count) = categories[(t.type, t.categoryId)] ?? (0.0, 0);
      categories[(t.type, t.categoryId)] = (sum + t.amount, count + 1);
    }
    final monthKeys = months.keys.toList()..sort();
    final categoryKeys = categories.keys.toList()
      ..sort((a, b) {
        final byType = b.$1.index.compareTo(a.$1.index);
        return byType != 0 ? byType : categories[b]!.$1.compareTo(categories[a]!.$1);
      });
    String kind(TransactionType type) => switch (type) {
      TransactionType.income => tr('Доход'),
      TransactionType.expense => tr('Расход'),
      TransactionType.transfer => tr('Перевод'),
    };

    return XlsxWriter.write([
      XlsxSheet(
        name: tr('Операции'),
        widths: const [17, 11, 34, 22, 14, 20, 20, 34],
        rows: [
          [
            for (final h in [
              tr('Дата'),
              tr('Вид'),
              tr('Название'),
              tr('Категория'),
              tr('Сумма, сом'),
              tr('Счёт'),
              tr('На счёт'),
              tr('Комментарий'),
            ])
              head(h),
          ],
          for (final t in list)
            [
              XlsxCell(t.date, XlsxStyle.date),
              XlsxCell(kind(t.type)),
              XlsxCell(tr(t.title)),
              XlsxCell(category(t.categoryId)),
              // An expense is below zero, so that the column can be summed up.
              money(t.type == TransactionType.expense ? -t.amount : t.amount),
              XlsxCell(account(t.accountId)),
              XlsxCell(account(t.toAccountId)),
              XlsxCell(t.comment ?? ''),
            ],
        ],
      ),
      XlsxSheet(
        name: tr('По месяцам'),
        widths: const [14, 16, 16, 16],
        rows: [
          [head(tr('Месяц')), head(tr('Доходы')), head(tr('Расходы')), head(tr('Осталось'))],
          for (final month in monthKeys)
            [
              XlsxCell('${'${month.month}'.padLeft(2, '0')}.${month.year}'),
              money(months[month]!.$1),
              money(months[month]!.$2),
              money(months[month]!.$1 - months[month]!.$2, isBold: true),
            ],
        ],
      ),
      XlsxSheet(
        name: tr('По категориям'),
        widths: const [28, 12, 16, 12],
        rows: [
          [head(tr('Категория')), head(tr('Вид')), head(tr('Сумма, сом')), head(tr('Операций'))],
          for (final key in categoryKeys)
            [
              XlsxCell(category(key.$2)),
              XlsxCell(kind(key.$1)),
              money(categories[key]!.$1),
              XlsxCell(categories[key]!.$2),
            ],
        ],
      ),
      XlsxSheet(
        name: tr('Счета'),
        widths: const [26, 24, 16],
        rows: [
          [head(tr('Счёт')), head(tr('Вид')), head(tr('Баланс сейчас, сом'))],
          for (final a in controller.accounts)
            [XlsxCell(tr(a.name)), XlsxCell(a.type.label), money(a.balance)],
        ],
      ),
    ]);
  }
}
