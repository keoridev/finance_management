import PDFKit
import UIKit

/// The words of a PDF with their places. The table of a statement is put
/// together by the Flutter side, the same way for both systems.
enum PdfReader {
  enum Failure: Error { case locked, unreadable }

  struct Word {
    let page: Int
    /// The top left corner is zero, as on Android.
    let box: CGRect
    let text: String
  }

  static func words(in data: Data) throws -> [Word] {
    guard let document = PDFDocument(data: data) else { throw Failure.unreadable }
    if document.isLocked { throw Failure.locked }
    let pages = (0..<min(document.pageCount, 200)).compactMap { document.page(at: $0) }
    let words = pages.enumerated().flatMap { index, page in written(on: page, number: index + 1) }
    if words.contains(where: { $0.text.contains(where: \.isNumber) }) { return words }
    // A scan: every page takes seconds.
    guard #available(iOS 15.0, *) else { return words }
    return try pages.prefix(12).enumerated().flatMap { index, page in
      try drawn(on: page, number: index + 1)
    }
  }

  private static func written(on page: PDFPage, number: Int) -> [Word] {
    guard let text = page.string as NSString? else { return [] }
    let height = page.bounds(for: .cropBox).maxY
    var words: [Word] = []
    var start = 0
    for index in 0...text.length {
      let isEnd =
        index == text.length
        || CharacterSet.whitespacesAndNewlines.contains(
          Unicode.Scalar(text.character(at: index)) ?? " ")
      guard isEnd else { continue }
      if index > start {
        let range = NSRange(location: start, length: index - start)
        if let box = page.selection(for: range)?.bounds(for: page), !box.isEmpty {
          words.append(
            Word(
              page: number,
              box: CGRect(x: box.minX, y: height - box.maxY, width: box.width, height: box.height),
              text: text.substring(with: range)))
        }
      }
      start = index + 1
    }
    return words
  }

  @available(iOS 15.0, *)
  private static func drawn(on page: PDFPage, number: Int) throws -> [Word] {
    let size = page.bounds(for: .cropBox).size
    let picture = page.thumbnail(of: CGSize(width: size.width * 3, height: size.height * 3), for: .cropBox)
    guard let data = picture.pngData() else { return [] }
    return try ScreenReader.words(in: data).map { text, box in
      Word(
        page: number,
        box: CGRect(
          x: box.minX * size.width, y: (1 - box.maxY) * size.height,
          width: box.width * size.width, height: box.height * size.height),
        text: text)
    }
  }

  /// Lines of text for the rules that read receipts.
  static func text(of words: [Word]) -> String {
    var lines: [[Word]] = []
    for word in words.sorted(by: { ($0.page, $0.box.midY) < ($1.page, $1.box.midY) }) {
      if let first = lines.last?.first, first.page == word.page,
        abs(first.box.midY - word.box.midY) < min(first.box.height, word.box.height) / 2
      {
        lines[lines.count - 1].append(word)
      } else {
        lines.append([word])
      }
    }
    return lines.map { line in
      line.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ")
    }.joined(separator: "\n")
  }

  /// What the Flutter side takes, the same as from ShareReading.kt.
  static func describe(_ data: Data) throws -> [String: Any] {
    let words = try words(in: data)
    let text = text(of: words)
    let reading = BankText.readMessage(text)
    var result: [String: Any] = [
      "text": text, "isBalance": false, "isIncome": reading.isIncome,
      "candidates": reading.candidates,
      "words": [
        "texts": words.map(\.text),
        "boxes": words.flatMap {
          [Double($0.page), $0.box.minX, $0.box.minY, $0.box.width, $0.box.height].map { Double($0) }
        },
      ],
    ]
    if reading.kind == .payment {
      result["amount"] = reading.sum?.amount
      result["currency"] = reading.sum?.currency
      result["merchant"] = reading.merchant
      result["cardDigits"] = reading.digits
    }
    return result
  }
}
