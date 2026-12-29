import ActivityKit
import AppIntents
import Foundation

/// What the Dynamic Island and the lock screen show after a payment is read.
@available(iOS 17.0, *)
struct PaymentAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    enum Mark: String, Codable { case done, question, undone }

    var mark: Mark
    /// «-1 250,50 сом». Empty when no sum was found.
    var amount: String
    var title: String
    var detail: String
    /// The payment that «Отменить» takes back, or nil when there is nothing to undo.
    var paymentId: String?
    /// The categories, «Это долг», «Разделить счёт».
    var buttons: [PaymentButton] = []
  }
}

struct PaymentButton: Codable, Hashable {
  var id: String
  var name: String
  var detail = ""
  /// Of SF Symbols.
  var symbol: String
  /// The colour of a category.
  var tint: Int?
}

/// «Отменить» in the island. The system runs it in the process of the app.
@available(iOS 17.0, *)
struct UndoPaymentIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Отменить запись"
  static var isDiscoverable = false

  @Parameter(title: "Запись")
  var paymentId: String

  init() {}
  init(paymentId: String) { self.paymentId = paymentId }

  func perform() async throws -> some IntentResult {
    let wasRemoved = PaymentUndo.remove(paymentId)
    for activity in Activity<PaymentAttributes>.activities
    where activity.content.state.paymentId == paymentId {
      var state = activity.content.state
      state.mark = .undone
      state.paymentId = nil
      state.buttons = []
      state.detail = wasRemoved ? "Не записано" : "Уже в операциях, удалите в приложении"
      await activity.update(ActivityContent(state: state, staleDate: nil))
    }
    return .result()
  }
}

/// A category, «Это долг», «На троих»: answered in the island.
@available(iOS 17.0, *)
struct PressPaymentIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Ответить о платеже"
  static var isDiscoverable = false

  @Parameter(title: "Запись")
  var paymentId: String

  @Parameter(title: "Ответ")
  var button: String

  init() {}
  init(paymentId: String, button: String) {
    self.paymentId = paymentId
    self.button = button
  }

  func perform() async throws -> some IntentResult {
    await PaymentAnswer.press(paymentId, button)
    return .result()
  }
}

/// The app fills this in, as [PaymentUndo].
enum PaymentAnswer {
  static var press: (String, String) async -> Void = { _, _ in }
}

/// The app fills this in; the extension only draws the button.
enum PaymentUndo {
  static var remove: (String) -> Bool = { _ in false }
}
