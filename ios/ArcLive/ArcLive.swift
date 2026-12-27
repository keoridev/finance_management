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
private let ink = Color(red: 0.102, green: 0.122, blue: 0.114)

struct PaymentLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: PaymentAttributes.self) { context in
      VStack(spacing: 12) {
        PaymentRow(state: context.state)
        HornsRow()
      }
      .padding(16)
      .activityBackgroundTint(Color(red: 0.086, green: 0.094, blue: 0.090))
      .activitySystemActionForegroundColor(honey)
      .foregroundStyle(.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.bottom) {
          VStack(spacing: 10) {
            PaymentRow(state: context.state)
            HornsRow()
          }
          .padding(.horizontal, 4)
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

private struct PaymentRow: View {
  let state: PaymentAttributes.ContentState

  private var symbol: String {
    switch state.mark {
    case .done: "checkmark"
    case .question: "questionmark"
    case .undone: "arrow.uturn.backward"
    }
  }

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .bold))
        .foregroundStyle(ink)
        .frame(width: 38, height: 38)
        .background(honey, in: Circle())
        .contentTransition(.symbolEffect(.replace))
      VStack(alignment: .leading, spacing: 1) {
        if !state.amount.isEmpty {
          Text(state.amount)
            .font(.golos(20, .bold))
            .monospacedDigit()
            .strikethrough(state.mark == .undone)
        }
        Text(state.title).font(.golos(15, .semibold)).lineLimit(1)
        Text(state.detail).font(.golos(12)).foregroundStyle(.secondary).lineLimit(2)
      }
      Spacer(minLength: 4)
      if let id = state.paymentId {
        Button(intent: UndoPaymentIntent(paymentId: id)) { Text("Отменить").font(.golos(13, .semibold)) }
          .buttonStyle(.bordered)
          .tint(honey)
      }
    }
  }
}
