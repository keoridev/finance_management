import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct ArcLiveBundle: WidgetBundle {
  var body: some Widget {
    BalanceWidget()
    DailyWidget()
    QuickWidget()
    PaymentLiveActivity()
  }
}

private let honey = ArcColor.honey

struct PaymentLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: PaymentAttributes.self) { context in
      PaymentCard(state: context.state)
      .padding(context.state.buttons.isEmpty ? 16 : 12)
      .activityBackgroundTint(Color(red: 0.086, green: 0.094, blue: 0.090))
      .activitySystemActionForegroundColor(honey)
      .foregroundStyle(.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.bottom) {
          PaymentCard(state: context.state).padding(.horizontal, 4)
        }
      } compactLeading: {
        Horns().stroke(honey, style: .init(lineWidth: 2, lineCap: .round)).frame(width: 24, height: 17)
      } compactTrailing: {
        Text(context.state.amount.isEmpty ? "Сумма?" : context.state.amount)
          .font(.golos(13, .semibold))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      } minimal: {
        Horns().stroke(honey, style: .init(lineWidth: 2, lineCap: .round)).frame(width: 20, height: 14)
      }
      .keylineTint(honey)
    }
  }
}
