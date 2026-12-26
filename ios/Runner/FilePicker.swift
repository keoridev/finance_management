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

  /// Asks where to put a copy of [file].
  static func export(_ file: URL, done: @escaping (URL?) -> Void) {
    show(UIDocumentPickerViewController(forExporting: [file], asCopy: true), done)
  }

  /// Asks for a folder; the right to it has to be opened before every use.
  static func openFolder(done: @escaping (URL?) -> Void) {
    show(UIDocumentPickerViewController(forOpeningContentTypes: [.folder]), done)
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

/// The folder the person has chosen for the copies that are made by themselves.
enum BackupFolder {
  private static let key = "arc_backup_folder_bookmark"

  static func remember(_ folder: URL) throws -> String {
    let isOpened = folder.startAccessingSecurityScopedResource()
    defer { if isOpened { folder.stopAccessingSecurityScopedResource() } }
    UserDefaults.standard.set(try folder.bookmarkData(), forKey: key)
    return folder.lastPathComponent
  }

  /// Writes a copy and leaves only the newest ones. Ours only: whatever else
  /// lies in the folder is never touched.
  static func write(_ name: String, _ text: String, keep: Int) throws -> Bool {
    guard let bookmark = UserDefaults.standard.data(forKey: key) else { return false }
    var isStale = false
    let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale)
    let isOpened = folder.startAccessingSecurityScopedResource()
    defer { if isOpened { folder.stopAccessingSecurityScopedResource() } }
    if isStale, let fresh = try? folder.bookmarkData() { UserDefaults.standard.set(fresh, forKey: key) }
    try Data(text.utf8).write(to: folder.appendingPathComponent(name), options: .atomic)
    let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    for old in surplus(names, keep: keep) {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
    }
    return true
  }

  /// The date is in the name, so the names sort by it.
  static func surplus(_ names: [String], keep: Int) -> [String] {
    let copies = names.filter {
      $0.range(of: #"^arc-finance-\d{4}-\d{2}-\d{2}-\d{4}\.json$"#, options: .regularExpression) != nil
    }
    return Array(copies.sorted(by: >).dropFirst(max(keep, 1)))
  }
}
