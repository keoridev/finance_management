import Flutter
import LocalAuthentication
import UIKit
import UserNotifications
import WidgetKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    PaymentUndo.remove = PendingRecords.undo
    if #available(iOS 17.0, *) { PaymentAnswer.press = { await PaymentTalk.press($0, $1) } }
    QuickPayment.record = PendingRecords.addQuick
    WatchLink.shared.start()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "com.example.finance_management/widget",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler(answer)
    SharedFile.onArrival = { channel.invokeMethod("onShared", arguments: nil) }
    WidgetAction.onArrival = { channel.invokeMethod("onQuickAction", arguments: $0) }
  }

  /// The part of the Android channel that makes sense on an iPhone. The app
  /// treats the rest as not available.
  private func answer(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "biometrics":
      var error: NSError?
      if LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
        result("ready")
      } else {
        result(error?.code == LAError.biometryNotEnrolled.rawValue ? "empty" : "none")
      }
    case "askBiometrics":
      let arguments = call.arguments as? [String: Any] ?? [:]
      let context = LAContext()
      context.localizedCancelTitle = arguments["cancel"] as? String
      // Without it a wrong face offers the password of the phone.
      context.localizedFallbackTitle = ""
      ask(.deviceOwnerAuthenticationWithBiometrics, context, arguments["title"], result)
    case "hasScreenLock":
      result(LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil))
    case "askScreenLock":
      let arguments = call.arguments as? [String: Any] ?? [:]
      ask(.deviceOwnerAuthentication, LAContext(), arguments["title"], result)
    case "clientReady":
      WidgetAction.isAppReady = true
      result(true)
    case "getInitialQuickAction":
      result(WidgetAction.take())
    case "watchStatus":
      result(WatchLink.shared.status)
    case "syncWidgetData":
      let language = UserDefaults.standard.string(forKey: "flutter.arc_language")
      WidgetStore.save(
        WidgetStore.read(call.arguments as? [String: Any] ?? [:], isKyrgyz: language == "ky"))
      if #available(iOS 14.0, *) { WidgetCenter.shared.reloadAllTimelines() }
      WatchLink.shared.push()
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
    case "readReceiptQr", "readReceiptText":
      guard #available(iOS 15.0, *) else { return result(FlutterMethodNotImplemented) }
      let path = (call.arguments as? [String: Any])?["path"] as? String ?? ""
      let isQr = call.method == "readReceiptQr"
      DispatchQueue.global(qos: .userInitiated).async {
        let data = FileManager.default.contents(atPath: path) ?? Data()
        let answer = isQr ? ScreenReader.qr(in: data) : try? ScreenReader.receipt(data)
        DispatchQueue.main.async { result(answer) }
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
        let bytes = (arguments["bytes"] as? FlutterStandardTypedData)?.data
        try (bytes ?? Data((arguments["text"] as? String ?? "").utf8)).write(to: file, options: .atomic)
      } catch {
        return result(false)
      }
      FilePicker.export(file) { url in
        try? FileManager.default.removeItem(at: file)
        result(url == nil ? nil : true)
      }
    case "shareFile":
      let arguments = call.arguments as? [String: Any] ?? [:]
      guard let bytes = (arguments["bytes"] as? FlutterStandardTypedData)?.data else { return result(false) }
      let file = FileManager.default.temporaryDirectory
        .appendingPathComponent(arguments["name"] as? String ?? "arc-finance")
      do { try bytes.write(to: file, options: .atomic) } catch { return result(false) }
      result(share(file))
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
    case "getAppIcon":
      guard UIApplication.shared.supportsAlternateIcons else { return result(nil) }
      result(UIApplication.shared.alternateIconName?.replacingOccurrences(of: "AppIcon", with: "").lowercased() ?? "capybara")
    case "setAppIcon":
      let name = (call.arguments as? [String: Any])?["name"] as? String ?? ""
      // The asset is called AppIconKalpak, the first icon has no name.
      UIApplication.shared.setAlternateIconName(name == "capybara" ? nil : "AppIcon" + name.capitalized) { error in
        DispatchQueue.main.async { result(error == nil) }
      }
    case "openShortcuts":
      UIApplication.shared.open(URL(string: "shortcuts://")!) { result($0) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// The phone checks its owner itself and says only yes or no.
  private func ask(
    _ policy: LAPolicy, _ context: LAContext, _ title: Any?, _ result: @escaping FlutterResult
  ) {
    context.evaluatePolicy(policy, localizedReason: title as? String ?? "ARC Finance") { isOwner, _ in
      DispatchQueue.main.async { result(isOwner) }
    }
  }

  /// The system window with the apps that take the file.
  private func share(_ file: URL) -> Bool {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else {
      return false
    }
    while let next = top.presentedViewController { top = next }
    let window = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    // An iPad shows it as a bubble that needs a place.
    window.popoverPresentationController?.sourceView = top.view
    window.popoverPresentationController?.sourceRect = CGRect(
      x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 0, height: 0)
    window.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: file) }
    top.present(window, animated: true)
    return true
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
