import SwiftUI
import WidgetKit

/// The sum for a day on the lock screen of the iPhone and on the face of the
/// watch, where the system takes the colours away.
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
    #if os(watchOS)
    case .accessoryCorner:
      Text(!isKnown ? "ARC" : data.isHidden ? "***" : Self.short(amount))
        .font(.golos(17, .bold))
        .privacySensitive()
        .widgetLabel(isKnown ? data.untilWhen(on: date) : "ARC Finance")
    #endif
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
