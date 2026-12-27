import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// «Открыть в ARC Finance» while the app was closed.
  override func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    SharedFile.take(connectionOptions.urlContexts)
    WidgetAction.take(connectionOptions.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    SharedFile.take(URLContexts)
    WidgetAction.take(URLContexts)
  }
}

/// A button of a widget that opens the app. It waits here for the Flutter side.
enum WidgetAction {
  private static let known: Set = ["add_expense", "add_income"]
  private static var waiting: String?
  static var isAppReady = false
  static var onArrival: ((String) -> Void)?

  static func take(_ contexts: Set<UIOpenURLContext>) {
    guard let url = contexts.first(where: { $0.url.scheme == "arcfinance" })?.url,
      let action = url.host, known.contains(action)
    else { return }
    if isAppReady, let onArrival { onArrival(action) } else { waiting = action }
  }

  static func take() -> String? {
    defer { waiting = nil }
    return waiting
  }
}

/// A PDF another app has opened in this one. It waits here for the Flutter side.
enum SharedFile {
  private(set) static var data: Data?
  static var onArrival: (() -> Void)?

  static func take(_ contexts: Set<UIOpenURLContext>) {
    guard let url = contexts.first(where: { $0.url.isFileURL })?.url else { return }
    let isOpened = url.startAccessingSecurityScopedResource()
    defer { if isOpened { url.stopAccessingSecurityScopedResource() } }
    data = try? Data(contentsOf: url)
    // The system leaves a copy for the app to delete.
    if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
    if data != nil { onArrival?() }
  }

  static func remove() -> Data? {
    defer { data = nil }
    return data
  }
}
