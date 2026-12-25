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
      result(PendingRecords.hasReview)
    case "readShared":
      result(PendingRecords.takeReview())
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
}
