import ActivityKit
import AppIntents
import Foundation
import UserNotifications

@available(iOS 17.0, *)
enum BankChoice: String, AppEnum {
  case mbank = "MBank"
  case bakai = "Bakai"
  case simbank = "Simbank"
  case optima = "Optima"
  case demir = "Demir Bank"
  case eldik = "Eldik Bank"
  case aiyl = "Айыл Банк"
  case kicb = "KICB"
  case odengi = "О!Деньги"
  case megapay = "MegaPay"

  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Банк"
  static var caseDisplayRepresentations: [BankChoice: DisplayRepresentation] = [
    .mbank: "MBank", .bakai: "Bakai", .simbank: "Simbank", .optima: "Optima",
    .demir: "Demir Bank", .eldik: "Eldik Bank", .aiyl: "Айыл Банк", .kicb: "KICB",
    .odengi: "О!Деньги", .megapay: "MegaPay",
  ]
}

/// Two taps on the back: «Сделать снимок экрана», then this action.
@available(iOS 17.0, *)
struct ReadScreenIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Прочитать экран банка"
  static var description = IntentDescription(
    "Находит на снимке экрана или чеке сумму и записывает её. Снимок читается на телефоне.")

  @Parameter(
    title: "Снимок", supportedTypeIdentifiers: ["public.image"],
    inputConnectionBehavior: .connectToPreviousIntentResult)
  var image: IntentFile

  @Parameter(title: "Банк, если на экране нет его названия")
  var bank: BankChoice?

  static var parameterSummary: some ParameterSummary {
    Summary("Прочитать \(\.$image)") { \.$bank }
  }

  func perform() async throws -> some IntentResult {
    let lines = (try? ScreenReader.lines(in: image.data)) ?? []
    await Recorder.record(BankText.read(lines), fallbackBank: bank?.rawValue)
    return .result()
  }
}

/// The «Сообщение» automation: the text of an SMS from the bank.
@available(iOS 17.0, *)
struct ReadMessageIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Прочитать сообщение банка"
  static var description = IntentDescription("Записывает оплату или перевод из текста SMS.")

  @Parameter(title: "Текст", inputConnectionBehavior: .connectToPreviousIntentResult)
  var text: String

  @Parameter(title: "Банк, если в тексте нет его названия")
  var bank: BankChoice?

  static var parameterSummary: some ParameterSummary {
    Summary("Прочитать \(\.$text)") { \.$bank }
  }

  func perform() async throws -> some IntentResult {
    let reading = BankText.readMessage(text)
    // Codes and advertising come from the same sender: they are left alone.
    if reading.kind == .payment { await Recorder.record(reading, fallbackBank: bank?.rawValue) }
    return .result()
  }
}

/// The «Транзакция» automation: every payment with Apple Pay.
@available(iOS 17.0, *)
struct RecordApplePayIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Записать оплату Apple Pay"
  static var description = IntentDescription("Записывает сумму и магазин из автоматизации Wallet.")

  @Parameter(title: "Сумма")
  var amount: String

  @Parameter(title: "Продавец")
  var merchant: String?

  @Parameter(title: "Карта")
  var card: String?

  static var parameterSummary: some ParameterSummary {
    Summary("Записать \(\.$amount) у \(\.$merchant) с карты \(\.$card)")
  }

  func perform() async throws -> some IntentResult {
    let sum = BankText.sums(in: amount).first ?? BankText.bareSum(amount)
    var reading = BankReading(kind: sum == nil ? .unclear : .payment, sum: sum, text: "")
    reading.merchant = merchant?.trimmingCharacters(in: .whitespacesAndNewlines)
    reading.bank = card.flatMap(BankText.bank)
    reading.text = ["Apple Pay", merchant, amount].compactMap { $0 }.joined(separator: "\n")
    await Recorder.record(reading, fallbackBank: nil)
    return .result()
  }
}

/// «Привет, Siri, запиши трату в ARC Finance», then «такси 200».
@available(iOS 17.0, *)
struct RecordPhraseIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Записать трату"
  static var description = IntentDescription(
    "Записывает трату или доход одной фразой, например «такси 200». Приложение не открывается.")

  @Parameter(title: "Что и сколько", requestValueDialog: "На что потратили и сколько?")
  var phrase: String

  static var parameterSummary: some ParameterSummary { Summary("Записать \(\.$phrase)") }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    guard let answer = await PhraseReader.read(phrase) else {
      return .result(dialog: "Не получилось записать. Откройте приложение")
    }
    if answer.events.isEmpty { throw $phrase.needsValueError("\(answer.told)") }
    answer.events.forEach(PendingRecords.addPayment)
    await Recorder.showPhrase(answer)
    return .result(dialog: "Записано: \(answer.told)")
  }
}

/// Siri knows these words without any setting up.
@available(iOS 17.0, *)
struct ArcShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: RecordPhraseIntent(),
      phrases: [
        "Запиши трату в \(.applicationName)", "Запиши расход в \(.applicationName)",
        "Запиши в \(.applicationName)", "Добавь трату в \(.applicationName)",
        "Записать трату в \(.applicationName)",
      ],
      shortTitle: "Записать трату", systemImageName: "mic")
  }
}

/// Keeps what was read for the app and shows it in the island.
@available(iOS 17.0, *)
enum Recorder {
  static func record(_ reading: BankReading, fallbackBank: String?) async {
    let bank = reading.bank ?? fallbackBank
    let sum = reading.sum

    if reading.kind == .payment, let sum {
      let id = UUID().uuidString
      var payment: [String: Any] = [
        // By it the app finds the payment when a category is chosen.
        "id": id, "eventId": id, "source": "iphone", "amount": sum.amount, "currency": sum.currency,
        "isIncome": reading.isIncome, "body": reading.text,
        "timestamp": Int(Date().timeIntervalSince1970 * 1000),
      ]
      payment["merchant"] = reading.merchant
      payment["bank"] = bank
      payment["cardDigits"] = reading.digits
      PendingRecords.addPayment(payment)
      await PaymentTalk.tell(
        PaymentTold(
          id: id, amount: (reading.isIncome ? "+" : "-") + format(sum),
          title: reading.merchant ?? WidgetStore.load().say(reading.isIncome ? "Поступление" : "Платёж"),
          bank: bank, isIncome: reading.isIncome),
        payment)
      return
    }

    if reading.kind == .balance, let sum, let bank {
      PendingRecords.addBalance(bank: bank, balance: sum.amount)
      await show(
        .init(mark: .done, amount: format(sum), title: "Баланс \(bank)", detail: "Обновлён"))
      return
    }

    var review: [String: Any] = [
      "text": reading.text, "isBalance": reading.kind == .balance,
      "isIncome": reading.isIncome, "candidates": reading.candidates,
    ]
    if reading.kind == .balance, let sum { review["balances"] = [["balance": sum.amount]] }
    PendingRecords.setReview(review)
    await show(
      .init(
        mark: .question, amount: sum.map(format) ?? "",
        title: reading.kind == .balance ? "Чей это баланс?" : "Не уверен в сумме",
        detail: "Нажмите, чтобы выбрать"))
  }

  static func showPhrase(_ answer: PhraseReader.Answer) async {
    let ids = answer.events.compactMap { $0["id"] as? String }.joined(separator: ",")
    // Siri is waiting for the answer, so the record goes to the lock screen.
    await show(
      .init(mark: .done, amount: "", title: answer.told, detail: "Записано", paymentId: ids), isBrief: true)
  }

  static func format(_ sum: FoundSum) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = "\u{00A0}"
    formatter.decimalSeparator = ","
    formatter.minimumFractionDigits = sum.amount == sum.amount.rounded() ? 0 : 2
    formatter.maximumFractionDigits = 2
    let number = formatter.string(from: NSNumber(value: sum.amount)) ?? "\(sum.amount)"
    return "\(number)\u{00A0}\(sum.currency == "KGS" ? "сом" : sum.currency)"
  }

  private static func show(_ state: PaymentAttributes.ContentState, isBrief: Bool = false) async {
    guard let activity = await start(state, isBrief: isBrief) else { return }
    let content = ActivityContent(state: state, staleDate: nil)
    if isBrief { return await activity.end(content, dismissalPolicy: .after(.now + 120)) }
    await open(activity, state)
    // An ended activity leaves the island at once, so it stays for a while.
    try? await Task.sleep(for: .seconds(8))
    await activity.end(activity.content, dismissalPolicy: .after(.now + 120))
  }

  /// Nil when activities are switched off: then there is a notification.
  static func start(
    _ state: PaymentAttributes.ContentState, isBrief: Bool = false
  ) async -> Activity<PaymentAttributes>? {
    if ActivityAuthorizationInfo().areActivitiesEnabled {
      for old in Activity<PaymentAttributes>.activities {
        await old.end(nil, dismissalPolicy: .immediate)
      }
      if let activity = try? Activity.request(
        attributes: PaymentAttributes(), content: ActivityContent(state: state, staleDate: nil))
      {
        return activity
      }
    } else if isBrief {
      // Siri says it herself.
      return nil
    }
    await notify(headline(state), state.detail)
    return nil
  }

  /// Opens the island for a moment; phones without it show a banner.
  static func open(_ activity: Activity<PaymentAttributes>, _ state: PaymentAttributes.ContentState) async {
    await activity.update(
      ActivityContent(state: state, staleDate: nil),
      alertConfiguration: AlertConfiguration(
        title: "\(headline(state))", body: "\(state.detail)", sound: .default))
  }

  private static func headline(_ state: PaymentAttributes.ContentState) -> String {
    [state.amount, state.title].filter { !$0.isEmpty }.joined(separator: ", ")
  }

  private static func notify(_ title: String, _ body: String) async {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    try? await UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
  }
}
