/// One purchase of a receipt.
class ReceiptLine {
  final String name;
  final double sum;

  /// 1 when it is not said.
  final double quantity;

  const ReceiptLine(this.name, this.sum, {this.quantity = 1});
}

/// What was read from a receipt.
class Receipt {
  final String shop;
  final List<ReceiptLine> lines;

  /// 0 when it was not found.
  final double total;
  final DateTime? date;

  /// The page of this receipt at the tax service, from its QR code.
  final Uri? link;

  /// The sum comes from the QR code or from «Итого», not from adding things up.
  final bool isTotalSure;

  /// Paid with cash, as the receipt says.
  final bool isCash;

  const Receipt({
    this.shop = '',
    this.lines = const [],
    this.total = 0,
    this.date,
    this.link,
    this.isTotalSure = false,
    this.isCash = false,
  });

  bool get isEmpty => total <= 0 && lines.isEmpty && link == null;

  /// Fills the gaps of this one with [other]; what is known stays.
  Receipt withMore(Receipt other) => Receipt(
    shop: shop.isNotEmpty ? shop : other.shop,
    lines: lines.isNotEmpty ? lines : other.lines,
    total: total > 0 ? total : other.total,
    date: date ?? other.date,
    link: link ?? other.link,
    isTotalSure: total > 0 ? isTotalSure : other.isTotalSure,
    isCash: isCash || other.isCash,
  );

  /// What the person has put right.
  Receipt corrected({String? shop, double? total}) => Receipt(
    shop: shop ?? this.shop,
    lines: lines,
    total: total ?? this.total,
    date: date,
    link: link,
    isTotalSure: total != null || isTotalSure,
    isCash: isCash,
  );

  /// Whether the purchases add up to the total: then nothing was misread.
  bool get addsUp => (lines.fold(0.0, (s, l) => s + l.sum) - total).abs() < 0.02;
}
