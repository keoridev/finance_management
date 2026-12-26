import Foundation

/// A line of a screenshot. The height tells the main sum from the small ones;
/// plain texts have no heights.
struct TextLine {
  let text: String
  var height: Double = 0
}

struct FoundSum: Equatable {
  let amount: Double
  let currency: String
  /// 1 for «+500», -1 for «-500», 0 without a sign.
  let sign: Int
}

struct BankReading {
  enum Kind { case payment, balance, unclear }

  var kind: Kind
  var sum: FoundSum?
  var isIncome = false
  var merchant: String?
  var digits: String?
  var bank: String?
  var text: String
  var candidates: [Double] = []
}

/// Understands receipts, main screens and messages of banks. The rules follow
/// BankScreenParser.kt; here the size of the letters helps too.
enum BankText {

  // MARK: - Sums

  private static let currency =
    "сом(?:ов|а)?|com|som|kgs|⃀|usd|\\$|eur|€|rub|руб(?:лей|ля)?|₽|kzt|тенге|₸|[сc]"
  private static let number =
    "\\d{1,3}(?:,\\d{3})+(?:\\.\\d{1,2})?|\\d{1,3}(?: \\d{3})+(?:[.,]\\d{1,2})?|\\d+(?:[.,]\\d{1,2})?"
  private static let sumPattern = regex(
    "(?<![\\d*•.,:])([+\\-−–]?) ?(?:(\(number))(?![\\d.,]\\d|\\d) ?(\(currency))(?!\\p{L})"
      + "|(?<!\\p{L})(kgs|usd|eur|rub|kzt|\\$|€|₽|₸) ?(\(number))(?!\\d))")
  private static let barePattern = regex("^([+\\-−–]?) ?(\(number))$")
  private static let phone = regex("\\+? ?996[ \\-()]*\\d{3}[ \\-()]*\\d{2,3}[ \\-]*\\d{2,3}")

  static func sums(in line: String) -> [FoundSum] {
    let text = withoutPhones(line)
    return matches(sumPattern, text).compactMap { groups in
      let isPrefixed = groups[2] == nil
      guard let raw = isPrefixed ? groups[5] : groups[2], let amount = value(raw), amount > 0 else {
        return nil
      }
      let code = currencyCode((isPrefixed ? groups[4] : groups[3]) ?? "")
      return FoundSum(amount: amount, currency: code, sign: sign(groups[1]))
    }
  }

  /// Wallet and the biggest line of a screen may give a number alone.
  static func bareSum(_ line: String) -> FoundSum? {
    guard let groups = matches(barePattern, withoutPhones(line)).first,
      let raw = groups[2], let amount = value(raw), amount > 0
    else { return nil }
    return FoundSum(amount: amount, currency: "KGS", sign: sign(groups[1]))
  }

  private static func value(_ raw: String) -> Double? {
    let isEnglish = has("^\\d{1,3}(?:,\\d{3})+(?:\\.\\d+)?$", raw)
    let plain =
      isEnglish
      ? raw.replacingOccurrences(of: ",", with: "")
      : raw.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: ".")
    return Double(plain).flatMap { $0 < 100_000_000 ? $0 : nil }
  }

  private static func sign(_ raw: String?) -> Int {
    guard let raw, !raw.isEmpty else { return 0 }
    return raw == "+" ? 1 : -1
  }

  private static func currencyCode(_ raw: String) -> String {
    let lower = raw.lowercased()
    if lower == "usd" || lower == "$" { return "USD" }
    if lower == "eur" || lower == "€" { return "EUR" }
    if lower.hasPrefix("ru") || lower.hasPrefix("ру") || lower == "₽" { return "RUB" }
    if lower == "kzt" || lower == "тенге" || lower == "₸" { return "KZT" }
    return "KGS"
  }

  private static func withoutPhones(_ line: String) -> String {
    let clean = line.replacingOccurrences(
      of: "[\\u00A0\\u202F\\u2007\\u2009\\u200A\\t ]+", with: " ", options: .regularExpression
    ).trimmingCharacters(in: .whitespaces)
    return phone.stringByReplacingMatches(
      in: clean, range: NSRange(clean.startIndex..., in: clean), withTemplate: "#")
  }

  // MARK: - Words

  private static let success =
    "успешно|выполнен|оплачено|оплата прошла|отправлен|получен|проведен|зачислен|списан|квитанц|чек операции|төлөндү|аткарылды"
  private static let failure =
    "ошибка|не удалось|отклон|недостаточно|не выполнен|не прош|в обработке|отменен|повторите"
  private static let form = "введите сумму|подтвердить|продолжить|сумма перевода|к оплате"
  private static let tabs: Set<String> = [
    "главная", "платежи", "переводы", "история", "сервисы", "ещё", "еще", "профиль", "меню",
    "карты", "счета", "продукты", "чат", "чаты", "витрина", "маркет", "башкы", "төлөмдөр", "qr",
  ]
  /// A sum next to these words is not what was paid.
  private static let notPaid = "комисси|кэшбэк|кешбэк|cashback|бонус|баланс|остаток|доступно|лимит|курс|калдык"
  /// A sum next to these words is not the person's own money.
  private static let notOwn =
    "кредит|рассрочк|лимит|кэшбэк|кешбэк|бонус|депозит|вклад|долг|плат[её]ж|акци|скидк|предложен|получите|возьмите|курс|потрачен|расход|доход|(?:^| )(?:до|от) "
  private static let income =
    "вам перев|перевод от |входящ|перевод получен|пополнени[ея] (?:карт|сч)|зачислен|возврат|зарплат|заработн|поступ"

  private static let banks: [(String, String)] = [
    ("MBank", "[mм][bв][aа][nнм][kк]|мбанк"), ("Bakai", "bakai|бакай"),
    ("Simbank", "simbank|симбанк|doscredo|дос-?кредо"), ("Optima", "optima|оптима"),
    ("Demir Bank", "demir|демир"), ("Eldik Bank", "eldik|элдик"), ("Айыл Банк", "айыл|ayil|aiyl"),
    ("KICB", "kicb"), ("Компаньон", "компаньон|kompanion"), ("FINCA", "finca|финка"),
    ("Керемет Банк", "керемет|keremet"), ("Halyk", "halyk|халык"),
    ("О!Деньги", "[оo0]! ?(?:деньги|dengi)"), ("MegaPay", "megapay|мегапей"),
  ]

  static func bank(in text: String) -> String? {
    banks.first { has("(?<![\\p{L}\\d])(?:\($0.1))", text) }?.0
  }

  // MARK: - Reading

  static func read(_ lines: [TextLine]) -> BankReading {
    let lines = lines.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    let text = lines.map(\.text).joined(separator: "\n")
    var reading = BankReading(kind: .unclear, bank: bank(in: text), text: text)
    var seen = Set<Double>()
    reading.candidates = Array(
      lines.flatMap { sums(in: $0.text) + [bareSum($0.text)].compactMap { $0 } }
        .map(\.amount).filter { seen.insert($0).inserted }.prefix(8))

    let tabCount = Set(lines.map { $0.text.trimmingCharacters(in: .whitespaces).lowercased() })
      .intersection(tabs).count
    let isDone = has(success, text) && !has(failure, text)

    // Some banks keep the tab bar under a receipt. The main screen has no such fields.
    let fields = ["получатель|кому|отправитель", "комисси", "номер (?:операции|квитанции|чека)|квитанция", "списано с|откуда|со сч[её]та"]
      .filter { field in lines.contains { has("^(?:\(field))", $0.text) } }.count

    if isDone && (tabCount < 2 || fields >= 2) {
      guard let sum = mainSum(lines, except: notPaid) else { return reading }
      reading.kind = .payment
      reading.sum = sum
      reading.isIncome = sum.sign != 0 ? sum.sign > 0 : has(income, text)
      reading.merchant = merchant(lines, isIncome: reading.isIncome)
      reading.digits = ownCard(lines, isIncome: reading.isIncome)
      return reading
    }
    if has(failure, text) || (has(form, text) && tabCount < 2) { return reading }

    let isMainScreen = tabCount >= 2 || has("баланс|мои карты|мои счета|все деньги|калдык", text)
    if isMainScreen, let sum = mainSum(lines, except: notOwn), sum.currency == "KGS" {
      reading.kind = .balance
      reading.sum = sum
    }
    return reading
  }

  /// The text of a push or an SMS: one message, no letter sizes.
  static func readMessage(_ message: String) -> BankReading {
    let parts = message.components(separatedBy: CharacterSet(charactersIn: "\n;"))
      .flatMap { $0.replacingOccurrences(of: ". ", with: "\n").components(separatedBy: "\n") }
    var reading = read(parts.map { TextLine(text: $0) })
    let isPayment = has("оплат|покупк|списан|перев[ео]|снят|наличн|банкомат|withdrawal|пополн|зачисл|oplata|pokupka|төлөм", message)
    if reading.kind != .payment, isPayment, !has(failure, message),
      let sum = mainSum(parts.map { TextLine(text: $0) }, except: notPaid)
    {
      reading.kind = .payment
      reading.sum = sum
      reading.isIncome = sum.sign != 0 ? sum.sign > 0 : has(income, message)
    }
    return reading
  }

  /// The sum in the largest letters; of equal ones, the first.
  private static func mainSum(_ lines: [TextLine], except words: String) -> FoundSum? {
    var best: (sum: FoundSum, height: Double)?
    let tallest = lines.map(\.height).max() ?? 0
    for (i, line) in lines.enumerated() {
      let label = i > 0 && !isSum(lines[i - 1].text) ? lines[i - 1].text : ""
      let isLabelled = has(words, line.text) || (isSumAlone(line.text) && has(words, label))
      // A large «Баланс» above the main sum is a title, not a warning.
      if isLabelled { continue }
      var found = sums(in: line.text).first
      if found == nil, tallest > 0, line.height >= tallest * 0.9 { found = bareSum(line.text) }
      guard let sum = found else { continue }
      if best == nil || line.height > best!.height * 1.1 { best = (sum, line.height) }
    }
    return best?.sum
  }

  private static func isSum(_ text: String) -> Bool { !sums(in: text).isEmpty }

  private static func isSumAlone(_ text: String) -> Bool {
    text.filter(\.isLetter).count <= 4
  }

  private static func merchant(_ lines: [TextLine], isIncome: Bool) -> String? {
    let labels =
      isIncome
      ? "отправитель|от кого|от"
      : "получатель(?: платежа)?|кому|торговая точка|магазин|продавец|поставщик|услуга|наименование|алуучу"
    let labelled = regex("^(?:\(labels)) ?:? ?(.*)$")
    for (i, line) in lines.enumerated() {
      guard let groups = matches(labelled, line.text.trimmingCharacters(in: .whitespaces)).first
      else { continue }
      let same = groups[1] ?? ""
      if isName(same) { return same }
      if same.isEmpty, i + 1 < lines.count, isName(lines[i + 1].text) { return lines[i + 1].text }
    }
    return nil
  }

  private static func isName(_ text: String) -> Bool {
    text.count <= 40 && text.filter(\.isLetter).count >= 2 && !isSum(text)
      && !has("^(?:успешно|статус|дата|время|сумма|комисси|номер|сч[её]т|карта)", text)
  }

  private static func ownCard(_ lines: [TextLine], isIncome: Bool) -> String? {
    let label = isIncome ? "^(?:куда|на карту|на сч)" : "^(?:списано с|откуда|со сч|с карты)"
    let mask = regex("(?:[•*·●∙] ?|\\.{2,} ?|[xх]{2,})(\\d{4})(?!\\d)")
    for (i, line) in lines.enumerated() where has(label, line.text) {
      for near in lines[i..<min(i + 2, lines.count)] {
        if let digits = matches(mask, near.text).first?[1] { return digits }
      }
    }
    return nil
  }

  // MARK: - Regular expressions

  private static func regex(_ pattern: String) -> NSRegularExpression {
    // The patterns are constants and covered by tests.
    try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
  }

  private static func has(_ pattern: String, _ text: String) -> Bool {
    text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
  }

  private static func matches(_ regex: NSRegularExpression, _ text: String) -> [[String?]] {
    regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
      (0..<match.numberOfRanges).map { i in
        Range(match.range(at: i), in: text).map { String(text[$0]) }
      }
    }
  }
}
