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
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    super.scene(scene, openURLContexts: URLContexts)
    SharedFile.take(URLContexts)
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
