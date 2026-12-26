import UIKit
import UniformTypeIdentifiers

/// The system window with files. The app sees only the picked one.
@available(iOS 14.0, *)
final class FilePicker: NSObject, UIDocumentPickerDelegate {
  /// The window keeps its delegate weakly.
  private static var current: FilePicker?
  private let done: (URL?) -> Void

  private init(_ done: @escaping (URL?) -> Void) { self.done = done }

  /// Gives a copy of the file, or nil when the window was closed.
  static func open(_ types: [UTType], done: @escaping (URL?) -> Void) {
    show(UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true), done)
  }

  private static func show(_ window: UIDocumentPickerViewController, _ done: @escaping (URL?) -> Void) {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else {
      return done(nil)
    }
    while let next = top.presentedViewController { top = next }
    let picker = FilePicker(done)
    current = picker
    window.delegate = picker
    top.present(window, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finish(urls.first)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(nil) }

  private func finish(_ url: URL?) {
    Self.current = nil
    done(url)
  }
}
