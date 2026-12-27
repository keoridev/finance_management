import Foundation
import WatchConnectivity
import WatchKit
import WidgetKit

/// The iPhone keeps the money and understands the phrases, the watch sends
/// them and shows the answer.
@MainActor
final class PhoneLink: NSObject, ObservableObject {
  enum Stage: Equatable {
    case home
    case waiting(String)
    case done(told: String, ids: String)
    case notice(String)
  }

  @Published private(set) var data = WidgetStore.load()
  @Published private(set) var stage = Stage.home
  private var returning: Task<Void, Never>?

  func start() {
    WCSession.default.delegate = self
    WCSession.default.activate()
  }

  func send(_ phrase: String) {
    let text = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    let message: [String: Any] = ["phrase": text, "at": Date()]
    guard WCSession.default.isReachable else { return keep(message) }
    show(.waiting(text), for: nil)
    WCSession.default.sendMessage(message) { reply in
      let told = reply["told"] as? String ?? ""
      let ids = reply["ids"] as? String ?? ""
      Task { @MainActor in
        if ids.isEmpty { return self.show(.notice(told), for: 4) }
        WKInterfaceDevice.current().play(.success)
        self.show(.done(told: told, ids: ids), for: 7)
      }
    } errorHandler: { _ in
      // It may have got through and lost only the answer; then it is seen in
      // the operations. A phrase that is lost is worse than one to delete.
      Task { @MainActor in self.keep(message) }
    }
  }

  func undo(_ ids: String) {
    WCSession.default.transferUserInfo(["undo": ids])
    show(.notice(data.say("Отменено")), for: 2)
  }

  /// The system delivers it when the two meet again.
  private func keep(_ message: [String: Any]) {
    WCSession.default.transferUserInfo(message)
    show(.notice(data.say("Запишется, когда iPhone будет рядом")), for: 4)
  }

  private func show(_ stage: Stage, for seconds: Double?) {
    returning?.cancel()
    self.stage = stage
    guard let seconds else { return }
    returning = Task {
      try? await Task.sleep(for: .seconds(seconds))
      if !Task.isCancelled { self.stage = .home }
    }
  }

  fileprivate func take(_ context: [String: Any]) {
    guard let raw = context["budget"] as? Data, let new = try? JSONDecoder().decode(WidgetData.self, from: raw),
      new != data
    else { return }
    WidgetStore.save(new)
    data = new
    WidgetCenter.shared.reloadAllTimelines()
  }
}

extension PhoneLink: WCSessionDelegate {
  nonisolated func session(
    _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
  ) {
    let context = session.receivedApplicationContext
    Task { @MainActor in self.take(context) }
  }

  nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
    Task { @MainActor in self.take(context) }
  }
}
