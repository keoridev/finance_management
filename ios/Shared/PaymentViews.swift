import AppIntents
import SwiftUI

/// The payment on the lock screen and in the opened island.
@available(iOS 17.0, *)
struct PaymentCard: View {
  let state: PaymentAttributes.ContentState

  var body: some View {
    VStack(spacing: state.buttons.isEmpty ? 12 : 8) {
      PaymentRow(state: state)
      if state.buttons.isEmpty { HornsRow() } else { PaymentButtons(state: state) }
    }
  }
}

@available(iOS 17.0, *)
struct PaymentRow: View {
  let state: PaymentAttributes.ContentState

  private var symbol: String {
    switch state.mark {
    case .done: "checkmark"
    case .question: "questionmark"
    case .undone: "arrow.uturn.backward"
    }
  }

  /// The system gives 160 points for everything: the buttons need the room.
  private var isLow: Bool { !state.buttons.isEmpty }

  var body: some View {
    HStack(spacing: 12) {
      if !isLow {
        Image(systemName: symbol)
          .font(.system(size: 17, weight: .bold))
          .foregroundStyle(PaymentButtons.ink)
          .frame(width: 38, height: 38)
          .background(ArcColor.honey, in: Circle())
          .contentTransition(.symbolEffect(.replace))
      }
      VStack(alignment: .leading, spacing: 1) {
        if isLow {
          HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(state.amount).font(.golos(17, .bold)).monospacedDigit().layoutPriority(1)
            Text(state.title).font(.golos(14, .semibold))
          }
          .lineLimit(1)
        } else {
          if !state.amount.isEmpty {
            Text(state.amount)
              .font(.golos(20, .bold))
              .monospacedDigit()
              .strikethrough(state.mark == .undone)
          }
          Text(state.title).font(.golos(15, .semibold)).lineLimit(1)
        }
        Text(state.detail)
          .font(.golos(12)).foregroundStyle(.secondary)
          .lineLimit(isLow ? 1 : 2).minimumScaleFactor(0.8)
      }
      Spacer(minLength: 4)
      if let id = state.paymentId {
        Button(intent: UndoPaymentIntent(paymentId: id)) {
          Text(WidgetStore.load().say("Отменить")).font(.golos(13, .semibold))
        }
        .buttonStyle(.bordered)
        .tint(ArcColor.honey)
      }
    }
  }
}

/// What can be done with a payment without opening the app, two in a row.
@available(iOS 17.0, *)
struct PaymentButtons: View {
  static let ink = Color(red: 0.102, green: 0.122, blue: 0.114)

  let state: PaymentAttributes.ContentState

  private var rows: [[PaymentButton]] {
    stride(from: 0, to: state.buttons.count, by: 2).map { Array(state.buttons[$0..<min($0 + 2, state.buttons.count)]) }
  }

  var body: some View {
    VStack(spacing: 6) {
      ForEach(rows, id: \.self) { row in
        HStack(spacing: 6) {
          ForEach(row, id: \.self) { button in
            Button(intent: PressPaymentIntent(paymentId: state.paymentId ?? "", button: button.id)) { label(button) }
              .buttonStyle(.plain)
          }
        }
      }
    }
  }

  private func label(_ button: PaymentButton) -> some View {
    HStack(spacing: 7) {
      Image(systemName: button.symbol)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(button.tint.map(Color.init(argb:)) ?? ArcColor.honey)
        .frame(width: 18)
      Text(button.name).font(.golos(13, .semibold))
      if !button.detail.isEmpty { Text(button.detail).font(.golos(12)).foregroundStyle(.secondary) }
      Spacer(minLength: 0)
    }
    .lineLimit(1)
    .minimumScaleFactor(0.7)
    .foregroundStyle(.white)
    .padding(.horizontal, 10)
    .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
    .background(Color(red: 0.157, green: 0.173, blue: 0.165), in: RoundedRectangle(cornerRadius: 10))
    .contentShape(Rectangle())
  }
}

extension Color {
  /// As Flutter writes them down.
  init(argb: Int) {
    self.init(
      red: Double(argb >> 16 & 0xFF) / 255, green: Double(argb >> 8 & 0xFF) / 255, blue: Double(argb & 0xFF) / 255)
  }
}
