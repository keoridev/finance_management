import SwiftUI

/// The colours of the Android widgets, res/values/colors.xml.
enum ArcColor {
  static let ground = Color(red: 0.055, green: 0.141, blue: 0.161)
  static let surface = Color(red: 0.090, green: 0.208, blue: 0.235)
  static let raised = Color(red: 0.129, green: 0.271, blue: 0.302)
  static let honey = Color(red: 0.941, green: 0.690, blue: 0.290)
  static let copper = Color(red: 0.847, green: 0.569, blue: 0.180)
  static let green = Color(red: 0.545, green: 0.827, blue: 0.627)
  static let moss = Color(red: 0.329, green: 0.627, blue: 0.424)
  static let muted = Color(red: 0.616, green: 0.718, blue: 0.729)
}

@available(iOS 17.0, *)
extension Font {
  static func golos(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .custom("Golos Text", size: size).weight(weight)
  }
}

/// «Кочкор мүйүз», the ram's horns of the app, as a line.
struct Horns: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let radius = min(rect.width * 0.20, rect.height * 0.32)
    for side in [-1.0, 1.0] {
      let center = CGPoint(x: rect.midX + side * rect.width * 0.27, y: rect.minY + rect.height * 0.38)
      path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
      path.addQuadCurve(
        to: CGPoint(x: center.x - side * radius, y: center.y),
        control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.62))
      for step in 1...32 {
        let t = Double(step) / 32
        let angle = Double.pi + t * 1.35 * 2 * .pi
        let r = radius * (1 - 0.8 * t)
        path.addLine(
          to: CGPoint(x: center.x + side * r * cos(angle), y: center.y + r * sin(angle)))
      }
    }
    return path
  }
}

@available(iOS 17.0, *)
struct HornsRow: View {
  var color = ArcColor.honey
  var count = 9
  var height: CGFloat = 15

  var body: some View {
    HStack(spacing: 0) {
      ForEach(0..<count, id: \.self) { _ in
        Horns().stroke(color, style: .init(lineWidth: height * 0.12, lineCap: .round))
          .frame(maxWidth: .infinity).frame(height: height)
      }
    }
    .accessibilityHidden(true)
  }
}
