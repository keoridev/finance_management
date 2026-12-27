import SwiftUI
import WidgetKit

/// The sum for a day on the face of the Apple Watch and in its stack.
@main
struct ArcFace: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "ArcFace", provider: FaceProvider()) { FaceView(entry: $0) }
      .configurationDisplayName("Можно в день")
      .description("Сколько можно тратить до зарплаты или конца месяца")
      .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
  }
}

struct FaceEntry: TimelineEntry {
  let date: Date
  let data: WidgetData
}

struct FaceProvider: TimelineProvider {
  func placeholder(in context: Context) -> FaceEntry { FaceEntry(date: .now, data: .sample) }

  func getSnapshot(in context: Context, completion: @escaping (FaceEntry) -> Void) {
    completion(FaceEntry(date: .now, data: context.isPreview ? .sample : WidgetStore.load()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<FaceEntry>) -> Void) {
    let data = WidgetStore.load()
    let start = Calendar.current.startOfDay(for: .now)
    let days = (1...7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }
    completion(Timeline(entries: ([.now] + days).map { FaceEntry(date: $0, data: data) }, policy: .atEnd))
  }
}

private struct FaceView: View {
  @Environment(\.widgetFamily) private var family
  let entry: FaceEntry

  var body: some View {
    DailyLockView(data: entry.data, date: entry.date, family: family).containerBackground(.clear, for: .widget)
  }
}
