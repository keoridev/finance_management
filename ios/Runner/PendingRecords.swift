import Foundation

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
  }

  /// False when the app has already taken it.
  static func removePayment(id: String) -> Bool {
    locked {
      let all = list()
      let left = all.filter { $0["id"] as? String != id }
      store.set(left, forKey: paymentsKey)
      return left.count < all.count
    }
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
