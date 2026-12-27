import SwiftUI
import WidgetKit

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

/// The button of a widget. Its link opens the app on the right screen.
@available(iOS 17.0, *)
private struct WidgetLink: View {
  let title: String
  let action: String
  let ink: Color
  let ground: Color

  var body: some View {
    Link(destination: URL(string: "arcfinance://\(action)")!) {
      Text(title)
        .font(.golos(15, .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ground, in: RoundedRectangle(cornerRadius: 14))
    }
  }
}

@available(iOS 17.0, *)
struct BalanceView: View {
  let data: WidgetData
  let date: Date
  let isWide: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 3) {
        Text(data.accountName).font(.golos(13)).lineLimit(1)
        Text(data.balance)
          .font(.golos(isWide ? 30 : 25, .bold))
          .lineLimit(1)
          .minimumScaleFactor(0.5)
          .privacySensitive()
        Text(data.spent(on: date)).font(.golos(13)).lineLimit(isWide ? 1 : 2).privacySensitive()
      }
      .foregroundStyle(ArcColor.ground)
      .padding(.horizontal, 16)
      .padding(.top, isWide ? 14 : 16)
      Spacer(minLength: 4)
      HornsRow(color: ArcColor.copper, count: isWide ? 12 : 6, height: isWide ? 15 : 17)
        .padding(.horizontal, 10)
        .padding(.bottom, isWide ? 0 : 14)
        .widgetAccentable()
      if isWide {
        HStack(spacing: 10) {
          WidgetLink(title: data.say("Расход"), action: "add_expense", ink: ArcColor.honey, ground: ArcColor.ground)
          WidgetLink(title: data.say("Доход"), action: "add_income", ink: ArcColor.ground, ground: ArcColor.honey)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(height: 56)
        .background(ArcColor.copper)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }
}

@available(iOS 17.0, *)
struct DailyView: View {
  let data: WidgetData
  let date: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      if data.daysLeft(on: date) == nil {
        Text(data.say("Откройте ARC, чтобы посчитать")).font(.golos(16, .semibold))
      } else if data.perDay(on: date) <= 0 {
        Text(data.say(data.isToSalary ? "Свободных денег до зарплаты нет" : "Свободных денег до конца месяца нет"))
          .font(.golos(16, .semibold))
      } else {
        Text(data.say("Можно в день")).font(.golos(13))
        Text(data.sum(Double(data.perDay(on: date))))
          .font(.golos(26, .bold))
          .lineLimit(1)
          .minimumScaleFactor(0.5)
          .privacySensitive()
        Text(data.untilWhen(on: date)).font(.golos(13)).lineLimit(2)
      }
      Spacer(minLength: 4)
      HornsRow(color: ArcColor.moss, count: 6, height: 17).padding(.horizontal, -6).widgetAccentable()
    }
    .foregroundStyle(ArcColor.ground)
    .padding(.horizontal, 16)
    .padding(.top, 16)
    .padding(.bottom, 14)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }
}

@available(iOS 17.0, *)
struct QuickView: View {
  let data: WidgetData
  let date: Date

  /// How long the last record can be taken back here.
  static let undoTime: TimeInterval = 60

  private var recorded: WidgetData.Recorded? {
    data.recorded.flatMap { date.timeIntervalSince($0.at) < Self.undoTime ? $0 : nil }
  }

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 1) {
          Text(data.say(recorded == nil ? "Записать в один тап" : "Записано"))
            .font(.golos(13)).foregroundStyle(ArcColor.muted)
          Text(recorded.map { "\(data.say($0.title)), \(data.sum($0.amount))" } ?? data.balance)
            .font(.golos(20, .bold)).foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.6)
            .privacySensitive()
        }
        .contentTransition(.opacity)
        Spacer(minLength: 0)
        if let recorded {
          Button(intent: UndoQuickPaymentIntent(paymentId: recorded.id)) { pill(data.say("Отменить")) }
            .buttonStyle(.plain)
        } else {
          Link(destination: URL(string: "arcfinance://add_expense")!) { pill(data.say("Другая сумма")) }
        }
      }
      .frame(height: 42)
      HStack(spacing: 8) {
        ForEach(Array(data.buttons.prefix(4).enumerated()), id: \.offset) { _, button in
          Button(intent: QuickPaymentIntent(button)) {
            VStack(spacing: 3) {
              Text(data.say(button.title)).font(.golos(12)).foregroundStyle(ArcColor.muted)
              Text(data.sum(button.amount)).font(.golos(14, .bold)).foregroundStyle(.white).privacySensitive()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ArcColor.raised, in: RoundedRectangle(cornerRadius: 14))
          }
          .buttonStyle(.plain)
        }
      }
    }
    .padding(14)
  }

  private func pill(_ text: String) -> some View {
    Text(text)
      .font(.golos(14, .bold))
      .lineLimit(1)
      .foregroundStyle(ArcColor.ground)
      .padding(.horizontal, 14)
      .frame(height: 36)
      .background(ArcColor.honey, in: RoundedRectangle(cornerRadius: 13))
      .widgetAccentable()
  }
}

/// On the lock screen, where the system takes the colours away.
@available(iOS 17.0, *)
struct DailyLockView: View {
  let data: WidgetData
  let date: Date
  let family: WidgetFamily

  private var isKnown: Bool { data.daysLeft(on: date) != nil }
  private var amount: Int { data.perDay(on: date) }

  /// «1 240», or «12,4к»: the circle is small.
  static func short(_ value: Int) -> String {
    if value < 10_000 { return WidgetData.som(Double(value)).replacingOccurrences(of: "\u{00A0}сом", with: "") }
    let thousands = Double(value / 100) / 10
    return (thousands < 100 && thousands != thousands.rounded()
      ? String(format: "%.1f", thousands).replacingOccurrences(of: ".", with: ",")
      : "\(Int(thousands))") + "к"
  }

  var body: some View {
    switch family {
    case .accessoryInline:
      Text(isKnown ? "\(data.sum(Double(amount))) \(data.say("в день"))" : "ARC Finance")
    case .accessoryCircular:
      // The ring goes round as the days until the salary go by.
      Gauge(value: Double(data.daysLeft(on: date) ?? 0), in: 0...31) {
        Text("сом")
      } currentValueLabel: {
        Text(!isKnown ? "ARC" : data.isHidden ? "***" : Self.short(amount)).privacySensitive()
      }
      .gaugeStyle(.accessoryCircular)
      .accessibilityLabel("\(data.say("Можно в день")): \(data.sum(Double(amount)))")
    default:
      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 5) {
          Horns().stroke(style: .init(lineWidth: 1.6, lineCap: .round)).frame(width: 18, height: 12)
            .widgetAccentable()
          Text(data.say("Можно в день")).font(.golos(13, .medium))
        }
        Text(isKnown ? data.sum(Double(amount)) : data.say("Откройте ARC, чтобы посчитать"))
          .font(.golos(isKnown ? 22 : 13, .bold))
          .minimumScaleFactor(0.6)
          .privacySensitive()
        if isKnown { Text(data.untilWhen(on: date)).font(.golos(12)).opacity(0.8).lineLimit(1) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
