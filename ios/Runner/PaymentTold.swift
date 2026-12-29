import ActivityKit
import Foundation

/// A payment as it is told in the island, with what can be answered. The words
/// and the choices come from lib/services/quick_book.dart, as on Android.
@available(iOS 17.0, *)
struct PaymentTold: Codable, Equatable {
  struct Choice: Codable, Equatable {
    var id: String
    var name: String
    var color: Int?
    /// Bills of this kind friends pay together.
    var isShared: Bool?
    var limit: String?
  }

  /// «Это долг», «На троих».
  struct Offer: Codable, Equatable {
    var id: String
    var people: Int
    var name: String
    var part: String
    var told: String
    var detail: String
  }

  private struct Answer: Decodable {
    var title: String
    var shop: String
    var category: Choice?
    var choices: [Choice]
    var hint: String?
    var debt: Offer?
    var splits: [Offer]?
  }

  static let more = "more", change = "change", split = "split", takeBack = "back"

  let id: String
  let amount: String
  var title: String
  var bank: String?
  var isIncome: Bool

  private(set) var hint: String?
  private(set) var shop = ""
  private(set) var category: Choice?
  private(set) var choices: [Choice] = []
  private(set) var debt: Offer?
  private(set) var splits: [Offer] = []
  private(set) var isAsked = false
  private(set) var isChosen = false
  private(set) var isSplitting = false
  private(set) var settled: Offer?
  private(set) var page = 0

  init(id: String, amount: String, title: String, bank: String?, isIncome: Bool) {
    self.id = id
    self.amount = amount
    self.title = title
    self.bank = bank
    self.isIncome = isIncome
  }

  var isAnswered: Bool { isChosen || settled != nil }

  /// With what the app has understood.
  mutating func understand(_ json: String, mayAsk: Bool) {
    guard let answer = try? JSONDecoder().decode(Answer.self, from: Data(json.utf8)) else { return }
    if !answer.title.isEmpty { title = answer.title }
    hint = answer.hint
    if answer.category == nil && !mayAsk { return }
    shop = answer.shop
    category = answer.category
    choices = answer.choices
    debt = answer.debt
    splits = answer.splits ?? []
    isAsked = answer.category == nil
  }

  /// Answers with the record for the queue, or nil when only the card changes.
  mutating func press(_ button: String, at: Date = Date()) -> [String: Any]? {
    func event(_ source: String, _ more: [String: Any]) -> [String: Any] {
      let id = "\(source)_\(self.id)_\(Int(at.timeIntervalSince1970 * 1000))"
      return ["eventId": id, "id": id, "source": source, "target": self.id].merging(more) { $1 }
    }
    switch button {
    case Self.more:
      page = (page + 1) % max(pages.count, 1)
    case Self.change:
      isAsked = true
      page = 0
    case Self.split:
      isSplitting = true
    case Self.takeBack:
      settled = nil
      return event("debt", ["isUndone": true])
    default:
      if let offer = debt?.id == button ? debt : splits.first(where: { $0.id == button }) {
        settled = offer
        isSplitting = false
        return event("debt", ["people": offer.people])
      }
      if let choice = choices.first(where: { $0.id == button }) {
        category = choice
        isAsked = false
        isChosen = true
        return event("category", ["categoryId": choice.id])
      }
    }
    return nil
  }

  // What is seen.

  func state(_ words: WidgetData = WidgetStore.load()) -> PaymentAttributes.ContentState {
    .init(
      mark: isAsked && settled == nil ? .question : .done, amount: amount, title: settled?.told ?? title,
      detail: settled?.detail ?? detail(words), paymentId: id, buttons: buttons(words))
  }

  private func detail(_ words: WidgetData) -> String {
    if isAsked { return words.say("На что ушли деньги?") }
    if isSplitting { return words.say("Разделить счёт") }
    // The limit of the category is more important than the day.
    let left = category?.limit ?? hint
    if let category {
      let done = words.say(shop.isEmpty ? "Категория записана" : "Записано и запомнено")
      return ([category.name, left ?? (isChosen ? done : nil)].compactMap { $0 }).joined(separator: ". ")
    }
    return left
      ?? [words.say(isIncome ? "Доход записан" : "Расход записан"), bank].compactMap { $0 }.joined(separator: ", ")
  }

  /// There is room for four buttons.
  private var pages: [[PaymentButton]] {
    let lent: [PaymentButton] = debt.map { [Self.button($0)] } ?? []
    let all: [PaymentButton] = lent + choices.map { Self.button($0) }
    if all.count <= 4 { return [all] }
    return stride(from: 0, to: all.count, by: 3).map { Array(all[$0..<min($0 + 3, all.count)]) }
  }

  private func buttons(_ words: WidgetData) -> [PaymentButton] {
    if settled != nil { return [.init(id: Self.takeBack, name: words.say("Убрать из долгов"), symbol: "xmark")] }
    if isAsked {
      let all = pages
      let shown = all[min(page, all.count - 1)]
      return all.count == 1 ? shown : shown + [.init(id: Self.more, name: words.say("Ещё"), symbol: "ellipsis")]
    }
    if isSplitting { return splits.prefix(4).map { Self.button($0) } }
    guard let category else { return [] }
    var all = [PaymentButton(id: Self.change, name: words.say("Другая категория"), symbol: "square.grid.2x2")]
    if let debt {
      all.append(Self.button(debt))
    } else if category.isShared == true && !splits.isEmpty {
      all.append(.init(id: Self.split, name: words.say("Разделить счёт"), symbol: "person.2"))
    }
    return all
  }

  private static func button(_ offer: Offer) -> PaymentButton {
    .init(
      id: offer.id, name: offer.name, detail: offer.part,
      symbol: offer.people == 0 ? "person.badge.clock" : "person.2")
  }

  private static func button(_ choice: Choice) -> PaymentButton {
    .init(id: choice.id, name: choice.name, symbol: symbols[choice.id] ?? "tag", tint: choice.color)
  }

  /// The font with the icons of the app is not there for the island.
  private static let symbols = [
    "cat_groceries": "basket", "cat_restaurants": "fork.knife", "cat_transport": "bus", "cat_housing": "house",
    "cat_entertainment": "gamecontroller", "cat_health": "cross.case", "cat_shopping": "bag",
    "cat_savings": "banknote", "cat_transfer": "arrow.left.arrow.right", "cat_other_expense": "ellipsis.circle",
  ]
}

/// The payment that is in the island now.
@available(iOS 17.0, *)
@MainActor
enum PaymentTalk {
  private static let key = "arc_told_payment"
  /// The last one to touch the island takes it away.
  private static var turn = 0

  /// Kept: the system may close the app between the payment and the answer.
  private(set) static var told: PaymentTold? {
    get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(PaymentTold.self, from: $0) } }
    set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
  }

  private static var mayAsk: Bool {
    UserDefaults.standard.object(forKey: "flutter.arc_ask_category") as? Bool ?? true
  }

  /// Shows a payment and, when the app has read it, what can be answered.
  static func tell(_ told: PaymentTold, _ event: [String: Any]) async {
    self.told = told
    guard let activity = await Recorder.start(told.state()) else { return }
    turn += 1
    let mine = turn
    let reading = Reading()
    if !told.isIncome {
      Task {
        reading.answer = await PhraseReader.category(event)
        reading.isOver = true
      }
      // The island opens by itself only once: better with the question in it.
      for _ in 0..<20 where !reading.isOver { try? await Task.sleep(for: .milliseconds(100)) }
    }
    var known = told
    let isInTime = reading.isOver
    func hear() -> Bool {
      guard let answer = reading.answer, mine == turn, activity.content.state.mark != .undone else { return false }
      known.understand(answer, mayAsk: mayAsk)
      self.told = known
      return true
    }
    if isInTime { _ = hear() }
    guard mine == turn, activity.content.state.mark != .undone else { return }
    await Recorder.open(activity, known.state())
    if !told.isIncome && !isInTime {
      for _ in 0..<80 where !reading.isOver { try? await Task.sleep(for: .milliseconds(100)) }
      if hear() { await activity.update(ActivityContent(state: known.state(), staleDate: nil)) }
    }
    await leave(activity, after: known.isAsked ? 15 : 8, turn: mine)
  }

  /// A button of the island or of the lock screen.
  static func press(_ paymentId: String, _ button: String) async {
    guard var told, told.id == paymentId else { return }
    turn += 1
    let mine = turn
    let event = told.press(button)
    self.told = told
    if let event { PendingRecords.addPayment(event) }
    let state = told.state()
    guard
      let activity = Activity<PaymentAttributes>.activities.first(where: { $0.content.state.paymentId == paymentId })
    else { return }
    await activity.update(ActivityContent(state: state, staleDate: nil))
    if event?["source"] as? String == "category", !told.shop.isEmpty, let category = told.category {
      // The next payment there may come before the app is opened.
      await PhraseReader.learn(told.shop, category.id)
    }
    await leave(activity, after: event == nil ? 15 : 5, turn: mine)
  }

  /// An ended activity leaves the island at once, so it stays for a while.
  private static func leave(_ activity: Activity<PaymentAttributes>, after seconds: Int, turn mine: Int) async {
    try? await Task.sleep(for: .seconds(seconds))
    guard mine == turn else { return }
    await activity.end(activity.content, dismissalPolicy: .after(.now + 120))
  }

  private final class Reading {
    var answer: String?
    var isOver = false
  }
}
