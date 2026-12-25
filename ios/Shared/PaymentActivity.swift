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
  }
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
      state.detail = wasRemoved ? "Не записано" : "Уже в операциях, удалите в приложении"
      await activity.update(ActivityContent(state: state, staleDate: nil))
    }
    return .result()
  }
}

/// The app fills this in; the extension only draws the button.
enum PaymentUndo {
  static var remove: (String) -> Bool = { _ in false }
}
