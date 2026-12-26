import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    PaymentUndo.remove = PendingRecords.removePayment
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "com.example.finance_management/widget",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler(answer)
    SharedFile.onArrival = { channel.invokeMethod("onShared", arguments: nil) }
  }

  /// The part of the Android channel that makes sense on an iPhone. The app
  /// treats the rest as not available.
  private func answer(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "clientReady":
      result(true)
    case "getPendingBankNotifications":
      result(PendingRecords.paymentsJson())
    case "clearPendingBankNotifications":
      PendingRecords.clearPayments()
      result(true)
    case "getPendingScrapedBalances":
      result(PendingRecords.balancesJson())
    case "clearPendingScrapedBalances":
      PendingRecords.clearBalances()
      result(true)
    case "hasShared":
      result(PendingRecords.hasReview || SharedFile.data != nil)
    case "readShared":
      if let data = SharedFile.remove() {
        read(data, result)
      } else {
        result(PendingRecords.takeReview())
      }
    case "pickStatement":
      guard #available(iOS 14.0, *) else { return result(FlutterMethodNotImplemented) }
      FilePicker.open([.pdf]) { url in
        guard let url else { return result(nil) }
        guard let data = try? Data(contentsOf: url) else {
          return result(FlutterError(code: "read_failed", message: nil, details: nil))
        }
        self.read(data, result)
      }
    case "saveFile":
      guard #available(iOS 14.0, *) else { return result(FlutterMethodNotImplemented) }
      let arguments = call.arguments as? [String: Any] ?? [:]
      let file = FileManager.default.temporaryDirectory
        .appendingPathComponent(arguments["name"] as? String ?? "arc-finance.json")
      do {
        try Data((arguments["text"] as? String ?? "").utf8).write(to: file, options: .atomic)
      } catch {
        return result(false)
      }
      FilePicker.export(file) { url in
        try? FileManager.default.removeItem(at: file)
        result(url == nil ? nil : true)
      }
    case "pickTextFile":
      guard #available(iOS 14.0, *) else { return result(FlutterMethodNotImplemented) }
      FilePicker.open([.json, .plainText]) { url in
        guard let url else { return result(nil) }
        result((try? String(contentsOf: url, encoding: .utf8)) ?? "")
      }
    case "pickBackupFolder":
      guard #available(iOS 14.0, *) else { return result(FlutterMethodNotImplemented) }
      FilePicker.openFolder { url in
        guard let url else { return result(nil) }
        do {
          result(try BackupFolder.remember(url))
        } catch {
          result(FlutterError(code: "file_failed", message: error.localizedDescription, details: nil))
        }
      }
    case "writeBackup":
      let arguments = call.arguments as? [String: Any] ?? [:]
      let name = arguments["name"] as? String ?? ""
      let text = arguments["text"] as? String ?? ""
      let keep = arguments["keep"] as? Int ?? 5
      DispatchQueue.global(qos: .utility).async {
        let isDone = (try? BackupFolder.write(name, text, keep: keep)) ?? false
        DispatchQueue.main.async { result(isDone) }
      }
    case "requestNotificationPermission":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
        DispatchQueue.main.async { result(ok) }
      }
    case "scheduleAt":
      schedule(call.arguments as? [String: Any] ?? [:])
      result(true)
    case "cancelScheduledNotification":
      let id = (call.arguments as? [String: Any])?["id"] as? Int ?? 0
      UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["\(id)"])
      result(true)
    case "openShortcuts":
      UIApplication.shared.open(URL(string: "shortcuts://")!) { result($0) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// One reminder at the given moment.
  private func schedule(_ reminder: [String: Any]) {
    guard let id = reminder["id"] as? Int, let at = reminder["at"] as? Double else { return }
    let content = UNMutableNotificationContent()
    content.title = reminder["title"] as? String ?? ""
    content.body = reminder["body"] as? String ?? ""
    content.sound = .default
    let day = Calendar.current.dateComponents(
      [.year, .month, .day, .hour, .minute], from: Date(timeIntervalSince1970: at / 1000))
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(
        identifier: "\(id)", content: content,
        trigger: UNCalendarNotificationTrigger(dateMatching: day, repeats: false)))
  }

  /// A long statement takes a while, so it is read away from the screen.
  private func read(_ data: Data, _ result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let answer: Any
      do {
        answer = try PdfReader.describe(data)
      } catch {
        let isLocked = (error as? PdfReader.Failure) == .locked
        answer = FlutterError(
          code: "read_failed", message: isLocked ? "locked" : "unreadable", details: nil)
      }
      DispatchQueue.main.async { result(answer) }
    }
  }
}
