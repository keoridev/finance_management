import SwiftUI
import WidgetKit

struct ArcEntry: TimelineEntry {
  let date: Date
  let data: WidgetData
}

struct ArcProvider: TimelineProvider {
  func placeholder(in context: Context) -> ArcEntry { ArcEntry(date: .now, data: .sample) }

  func getSnapshot(in context: Context, completion: @escaping (ArcEntry) -> Void) {
    completion(ArcEntry(date: .now, data: context.isPreview ? .sample : WidgetStore.load()))
  }

  /// The sum for a day changes at midnight, also when the app stays closed.
  func getTimeline(in context: Context, completion: @escaping (Timeline<ArcEntry>) -> Void) {
    let data = WidgetStore.load()
    let now = Date()
    let calendar = Calendar.current
    var dates = [now]
    if let at = data.recorded?.at.addingTimeInterval(QuickView.undoTime), at > now { dates.append(at) }
    for day in 1...7 {
      if let next = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now)) { dates.append(next) }
    }
    completion(Timeline(entries: dates.map { ArcEntry(date: $0, data: data) }, policy: .atEnd))
  }
}

struct BalanceWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "ArcBalance", provider: ArcProvider()) { BalanceWidgetView(entry: $0) }
      .configurationDisplayName("Баланс")
      .description("Сколько денег и сколько потрачено сегодня")
      .supportedFamilies([.systemSmall, .systemMedium])
      .contentMarginsDisabled()
  }
}

private struct BalanceWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: ArcEntry

  var body: some View {
    BalanceView(data: entry.data, date: entry.date, isWide: family == .systemMedium)
      .containerBackground(ArcColor.honey, for: .widget)
  }
}

struct DailyWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "ArcDaily", provider: ArcProvider()) { DailyWidgetView(entry: $0) }
      .configurationDisplayName("Можно в день")
      .description("Сколько можно тратить до зарплаты или конца месяца")
      .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
      .contentMarginsDisabled()
  }
}

private struct DailyWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: ArcEntry

  var body: some View {
    if family == .systemSmall {
      DailyView(data: entry.data, date: entry.date).containerBackground(ArcColor.green, for: .widget)
    } else {
      DailyLockView(data: entry.data, date: entry.date, family: family).containerBackground(.clear, for: .widget)
    }
  }
}

struct QuickWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "ArcQuick", provider: ArcProvider()) { entry in
      QuickView(data: entry.data, date: entry.date).containerBackground(ArcColor.surface, for: .widget)
    }
    .configurationDisplayName("Записать в один тап")
    .description("Частые траты записываются сразу, приложение не открывается")
    .supportedFamilies([.systemMedium])
    .contentMarginsDisabled()
  }
}
