import Flutter
import Foundation

/// Understands «такси 200» with the same Dart code as the app, in an engine
/// without a window: lib/quick_entry.dart.
@MainActor
enum PhraseReader {
  struct Answer {
    /// «Такси, 200 сом», or what is missing.
    let told: String
    let events: [[String: Any]]
  }

  private static var engine: FlutterEngine?
  private static var channel: FlutterMethodChannel?
  private static var isReady = false
  private static var waiting: [CheckedContinuation<Void, Never>] = []

  /// Nil when the engine did not start in time.
  /// The words were said [at] that moment: those from the watch may come later.
  static func read(_ text: String, at: Date = Date()) async -> Answer? {
    guard await start(), let channel else { return nil }
    return await withCheckedContinuation { done in
      channel.invokeMethod(
        "read", arguments: ["text": text, "at": Int(at.timeIntervalSince1970 * 1000)]
      ) { result in
        guard let map = result as? [String: String], let raw = map["events"],
          let events = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [[String: Any]]
        else { return done.resume(returning: nil) }
        done.resume(returning: Answer(told: map["told"] ?? "", events: events))
      }
    }
  }

  /// What to say and to offer about a payment, as JSON. Nil when there is
  /// nothing to say.
  static func category(_ event: [String: Any]) async -> String? {
    var asked = event
    // What the app has not taken yet: the day is counted with it.
    asked["queue"] = PendingRecords.payments
    guard let data = try? JSONSerialization.data(withJSONObject: asked),
      let raw = String(data: data, encoding: .utf8), await start(), let channel
    else { return nil }
    return await withCheckedContinuation { done in
      channel.invokeMethod("category", arguments: raw) { done.resume(returning: $0 as? String) }
    }
  }

  static func learn(_ shop: String, _ category: String) async {
    guard await start(), let channel else { return }
    await withCheckedContinuation { done in
      channel.invokeMethod("learn", arguments: ["shop": shop, "category": category]) { _ in done.resume() }
    }
  }

  private static func start() async -> Bool {
    if isReady { return true }
    if engine == nil {
      let created = FlutterEngine(name: "phrase", project: nil, allowHeadlessExecution: true)
      guard
        created.run(
          withEntrypoint: "phraseReader", libraryURI: "package:finance_management/quick_entry.dart")
      else { return false }
      GeneratedPluginRegistrant.register(with: created)
      let channel = FlutterMethodChannel(
        name: "com.example.finance_management/phrase", binaryMessenger: created.binaryMessenger)
      channel.setMethodCallHandler { call, result in
        result(call.method == "ready" ? nil : FlutterMethodNotImplemented)
        if call.method == "ready" { finish(true) }
      }
      engine = created
      self.channel = channel
      Task {
        try? await Task.sleep(nanoseconds: 10_000_000_000)
        if !isReady { finish(false) }
      }
    }
    await withCheckedContinuation { waiting.append($0) }
    return isReady
  }

  private static func finish(_ isStarted: Bool) {
    isReady = isStarted
    if !isStarted {
      engine?.destroyContext()
      engine = nil
      channel = nil
    }
    waiting.forEach { $0.resume() }
    waiting = []
  }
}
