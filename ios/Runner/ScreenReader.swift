import CoreImage
import Foundation
import ImageIO
import Vision

/// Reads the letters of a picture on the phone itself. Nothing is sent anywhere.
@available(iOS 15.0, *)
enum ScreenReader {
  static func lines(in data: Data) throws -> [TextLine] {
    rows(
      try recognise(data).compactMap { found in
        found.topCandidates(1).first.map { ($0.string, found.boundingBox) }
      })
  }

  /// A receipt: the columns of a line stay together, with a wide gap between them.
  static func receipt(_ data: Data) throws -> String {
    rowsOf(
      try recognise(data).compactMap { found in
        found.topCandidates(1).first.map { ($0.string, found.boundingBox) }
      }
    )
    .map { row in row.sorted { $0.1.minX < $1.1.minX }.map(\.0).joined(separator: "   ") }
    .joined(separator: "\n")
  }

  /// What the QR code of a receipt says.
  static func qr(in data: Data) -> String? {
    guard let image = CIImage(data: data) else { return nil }
    let detector = CIDetector(
      ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
    return detector?.features(in: image).lazy.compactMap { ($0 as? CIQRCodeFeature)?.messageString }.first
  }

  /// Every word with its place: a part of the picture, zero is at the bottom.
  static func words(in data: Data) throws -> [(String, CGRect)] {
    try recognise(data).flatMap { found -> [(String, CGRect)] in
      guard let line = found.topCandidates(1).first else { return [] }
      let text = line.string
      return text.split(separator: " ").compactMap { word in
        let range = word.startIndex..<word.endIndex
        guard let box = try? line.boundingBox(for: range)?.boundingBox else { return nil }
        // The height of the line: the letters themselves are of different height.
        return (
          String(word),
          CGRect(
            x: box.minX, y: found.boundingBox.minY, width: box.width,
            height: found.boundingBox.height)
        )
      }
    }
  }

  private static func recognise(_ data: Data) throws -> [VNRecognizedTextObservation] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    let wanted = ["ru-RU", "en-US"]
    let known = (try? request.supportedRecognitionLanguages()) ?? []
    request.recognitionLanguages = wanted.filter(known.contains)
    // The camera turns pictures with a mark in the file.
    try VNImageRequestHandler(data: data, orientation: orientation(of: data), options: [:]).perform([request])
    return request.results ?? []
  }

  private static func orientation(of data: Data) -> CGImagePropertyOrientation {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let raw = properties[kCGImagePropertyOrientation] as? UInt32
    else { return .up }
    return CGImagePropertyOrientation(rawValue: raw) ?? .up
  }

  /// A label on the left and its value on the right become one line, top down.
  static func rows(_ words: [(String, CGRect)]) -> [TextLine] {
    rowsOf(words).flatMap { row -> [TextLine] in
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

  private static func rowsOf(_ words: [(String, CGRect)]) -> [[(String, CGRect)]] {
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
    return rows
  }
}
