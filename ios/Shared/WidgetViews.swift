import SwiftUI
import WidgetKit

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
