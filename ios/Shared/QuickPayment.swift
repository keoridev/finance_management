import AppIntents
import Foundation

/// A button of the widget. The system runs it in the process of the app,
/// without opening the app.
@available(iOS 17.0, *)
struct QuickPaymentIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Записать частую трату"
  static var isDiscoverable = false

  @Parameter(title: "Название") var name: String
  @Parameter(title: "Сумма") var amount: Double
  @Parameter(title: "Категория") var categoryId: String

  init() {}
  init(_ button: WidgetData.QuickButton) {
    name = button.title
    amount = button.amount
    categoryId = button.categoryId
  }

  func perform() async throws -> some IntentResult {
    let id = QuickPayment.record(name, amount, categoryId)
    WidgetStore.change { $0.recorded = .init(id: id, title: name, amount: amount, at: Date()) }
    return .result()
  }
}

/// «Отменить» on the widget, for a minute after the tap.
@available(iOS 17.0, *)
struct UndoQuickPaymentIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Отменить частую трату"
  static var isDiscoverable = false

  @Parameter(title: "Запись") var paymentId: String

  init() {}
  init(paymentId: String) { self.paymentId = paymentId }

  func perform() async throws -> some IntentResult {
    _ = PaymentUndo.remove(paymentId)
    WidgetStore.change { $0.recorded = nil }
    return .result()
  }
}

/// The app fills this in; the widget only draws the buttons.
enum QuickPayment {
  static var record: (_ title: String, _ amount: Double, _ categoryId: String) -> String = { _, _, _ in "" }
}
