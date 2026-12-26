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
    case "requestNotificationPermission":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
        DispatchQueue.main.async { result(ok) }
      }
    case "openShortcuts":
      UIApplication.shared.open(URL(string: "shortcuts://")!) { result($0) }
    default:
      result(FlutterMethodNotImplemented)
    }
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
