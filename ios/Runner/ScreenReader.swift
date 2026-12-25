import Foundation
import ImageIO
import Vision

/// Reads the letters of a picture on the phone itself. Nothing is sent anywhere.
@available(iOS 15.0, *)
enum ScreenReader {
  static func lines(in data: Data) throws -> [TextLine] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    let wanted = ["ru-RU", "en-US"]
    let known = (try? request.supportedRecognitionLanguages()) ?? []
    request.recognitionLanguages = wanted.filter(known.contains)
    try VNImageRequestHandler(data: data, options: [:]).perform([request])

    let words = (request.results ?? []).compactMap { found -> (String, CGRect)? in
      found.topCandidates(1).first.map { ($0.string, found.boundingBox) }
    }
    return rows(words)
  }

  /// A label on the left and its value on the right become one line, top down.
  static func rows(_ words: [(String, CGRect)]) -> [TextLine] {
    var rows: [[(String, CGRect)]] = []
    for word in words.sorted(by: { $0.1.midY > $1.1.midY }) {
      if let first = rows.last?.first,
        abs(first.1.midY - word.1.midY) < min(first.1.height, word.1.height) * 0.5
      {
        rows[rows.count - 1].append(word)
      } else {
        rows.append([word])
      }
    }
    return rows.flatMap { row -> [TextLine] in
      let sorted = row.sorted { $0.1.minX < $1.1.minX }
      // Three and more in a row are tabs or buttons, each with its own meaning.
      if sorted.count > 2 {
        return sorted.map { TextLine(text: $0.0, height: Double($0.1.height)) }
      }
      return [
        TextLine(
          text: sorted.map(\.0).joined(separator: " "),
          height: Double(sorted.map(\.1.height).max() ?? 0))
      ]
    }
  }
}
