import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct ArcLiveBundle: WidgetBundle {
  var body: some Widget { PaymentLiveActivity() }
}

private let honey = Color(red: 0.941, green: 0.690, blue: 0.290)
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
          .font(.footnote.weight(.semibold))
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
            .font(.title3.weight(.bold))
            .monospacedDigit()
            .strikethrough(state.mark == .undone)
        }
        Text(state.title).font(.subheadline.weight(.semibold)).lineLimit(1)
        Text(state.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
      }
      Spacer(minLength: 4)
      if let id = state.paymentId {
        Button(intent: UndoPaymentIntent(paymentId: id)) { Text("Отменить").font(.footnote.weight(.semibold)) }
          .buttonStyle(.bordered)
          .tint(honey)
      }
    }
  }
}

/// «Кочкор мүйүз», the ram's horns of the app, as a line.
private struct Horns: Shape {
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

private struct HornsRow: View {
  var body: some View {
    HStack(spacing: 0) {
      ForEach(0..<9, id: \.self) { _ in
        Horns().stroke(honey, style: .init(lineWidth: 1.8, lineCap: .round))
          .frame(maxWidth: .infinity).frame(height: 15)
      }
    }
    .accessibilityHidden(true)
  }
}
