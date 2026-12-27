import Foundation
import WatchConnectivity

/// Tells the watch the sum for a day and writes down what was said to it. The
/// system starts the app in the background when a phrase comes.
final class WatchLink: NSObject, WCSessionDelegate {
  static let shared = WatchLink()

  func start() {
    guard WCSession.isSupported() else { return }
    WCSession.default.delegate = self
    WCSession.default.activate()
  }

  /// The watch always gets the last one, also when it was far away.
  func push() {
    guard WCSession.isSupported(), WCSession.default.activationState == .activated,
      WCSession.default.isWatchAppInstalled,
      let data = try? JSONEncoder().encode(WidgetStore.load())
    else { return }
    try? WCSession.default.updateApplicationContext(["budget": data])
  }

  /// «app», «watch» or «none», as on Android.
  var status: String {
    guard WCSession.isSupported(), WCSession.default.isPaired else { return "none" }
    return WCSession.default.isWatchAppInstalled ? "app" : "watch"
  }

  func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
    take(message, then: replyHandler)
  }

  /// Said while the iPhone was away.
  func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
    take(userInfo) { _ in }
  }

  private func take(_ message: [String: Any], then answer: @escaping ([String: Any]) -> Void) {
    if let ids = message["undo"] as? String {
      _ = PendingRecords.undo(ids)
      return answer([:])
    }
    guard let phrase = message["phrase"] as? String else { return answer([:]) }
    let at = message["at"] as? Date ?? Date()
    Task { @MainActor in
      guard let read = await PhraseReader.read(phrase, at: at) else {
        return answer(["told": "Не получилось записать. Откройте приложение", "ids": ""])
      }
      read.events.forEach(PendingRecords.addPayment)
      answer([
        "told": read.told,
        "ids": read.events.compactMap { $0["id"] as? String }.joined(separator: ","),
      ])
    }
  }

  func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
    push()
  }

  func sessionWatchStateDidChange(_ session: WCSession) { push() }
  func sessionDidBecomeInactive(_ session: WCSession) {}
  func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
