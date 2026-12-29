import Foundation
import WidgetKit

/// What the shortcuts have found while the app was closed. The app takes it
/// when it opens, the same way as on Android.
enum PendingRecords {
  private static let paymentsKey = "arc_pending_payments"
  private static let balancesKey = "arc_pending_balances"
  private static let reviewKey = "arc_pending_review"
  private static let lock = NSLock()
  private static var store: UserDefaults { .standard }

  static func addPayment(_ payment: [String: Any]) {
    locked { store.set(list() + [payment], forKey: paymentsKey) }
    count(payment, times: 1)
  }

  /// False when the app has already taken it.
  static func removePayment(id: String) -> Bool {
    let removed: [[String: Any]] = locked {
      let all = list()
      store.set(all.filter { $0["id"] as? String != id }, forKey: paymentsKey)
      return all.filter { $0["id"] as? String == id }
    }
    removed.forEach { count($0, times: -1) }
    return !removed.isEmpty
  }

  /// The widgets show the new balance before the app has been opened.
  private static func count(_ payment: [String: Any], times: Double) {
    guard let amount = payment["amount"] as? Double, payment["currency"] as? String ?? "KGS" == "KGS"
    else { return }
    let type = payment["type"] as? String ?? (payment["isIncome"] as? Bool == true ? "income" : "expense")
    guard type != "transfer" else { return }
    let isIncome = type == "income"
    WidgetStore.change {
      $0.add((isIncome ? amount : -amount) * times, spent: isIncome ? 0 : amount * times, on: Date())
    }
    if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
    WatchLink.shared.push()
  }

  /// Takes records back, one or several with a comma between. What the app has
  /// already got it takes back itself when it reads the queue.
  static func undo(_ ids: String) -> Bool {
    ids.split(separator: ",").map(String.init).allSatisfy { id in
      if removePayment(id: id) { return true }
      guard id.hasPrefix("phrase_") else { return false }
      addPayment(["eventId": "undo_\(id)", "id": "undo_\(id)", "source": "undo", "target": id])
      return true
    }
  }

  /// A purchase whose name, sum and category are known, as a phrase.
  static func addQuick(_ title: String, _ amount: Double, _ categoryId: String) -> String {
    let id = "phrase_\(UUID().uuidString)"
    addPayment([
      "eventId": id, "id": id, "source": "phrase", "title": title, "amount": amount,
      "type": "expense", "categoryId": categoryId, "isChosen": false, "from": "widget", "body": title,
      "timestamp": Int(Date().timeIntervalSince1970 * 1000),
    ])
    return id
  }

  static func addBalance(bank: String, balance: Double) {
    locked {
      var all = store.dictionary(forKey: balancesKey) ?? [:]
      all[bank] = ["bank": bank, "balance": balance]
      store.set(all, forKey: balancesKey)
    }
  }

  /// Something the person has to look at: an unclear sum or bank.
  static func setReview(_ reading: [String: Any]) {
    locked { store.set(reading, forKey: reviewKey) }
  }

  static var hasReview: Bool { locked { store.dictionary(forKey: reviewKey) != nil } }

  static func takeReview() -> [String: Any]? {
    locked {
      defer { store.removeObject(forKey: reviewKey) }
      return store.dictionary(forKey: reviewKey)
    }
  }

  static var payments: [[String: Any]] { locked { list() } }

  static func paymentsJson() -> String { json(locked { list() }) ?? "[]" }
  static func balancesJson() -> String {
    json(locked { store.dictionary(forKey: balancesKey) ?? [:] }) ?? "{}"
  }
  static func clearPayments() { locked { store.removeObject(forKey: paymentsKey) } }
  static func clearBalances() { locked { store.removeObject(forKey: balancesKey) } }

  private static func list() -> [[String: Any]] {
    store.array(forKey: paymentsKey) as? [[String: Any]] ?? []
  }

  private static func json(_ value: Any) -> String? {
    (try? JSONSerialization.data(withJSONObject: value)).flatMap { String(data: $0, encoding: .utf8) }
  }

  private static func locked<T>(_ body: () -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body()
  }
}
