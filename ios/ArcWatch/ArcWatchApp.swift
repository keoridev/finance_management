import SwiftUI

@main
struct ArcWatchApp: App {
  @StateObject private var link = PhoneLink()

  init() {
    // For the pictures of the build: there is no iPhone next to it.
    #if DEBUG
    if ProcessInfo.processInfo.arguments.contains("--sample") { WidgetStore.save(.sample) }
    #endif
  }

  var body: some Scene {
    WindowGroup {
      WatchHome(link: link).onAppear(perform: link.start)
    }
  }
}

struct WatchHome: View {
  @ObservedObject var link: PhoneLink
  @Environment(\.accessibilityReduceMotion) private var isStill

  var body: some View {
    ZStack {
      switch link.stage {
      case .home: BudgetPage(data: link.data, onPhrase: link.send)
      case .waiting(let text):
        Note(title: link.data.say("Записываю"), text: text) { ProgressView().tint(ArcColor.honey) }
      case .done(let told, let ids):
        Note(title: link.data.say("Записано"), text: told, ornament: ArcColor.green) {
          Button(link.data.say("Отменить")) { link.undo(ids) }.font(.golos(15, .semibold))
        }
      case .notice(let text): Note(title: "", text: text) { EmptyView() }
      }
    }
    .animation(isStill ? nil : .easeOut(duration: 0.25), value: link.stage)
  }
}

private struct BudgetPage: View {
  let data: WidgetData
  let onPhrase: (String) -> Void
  @Environment(\.scenePhase) private var phase
  @State private var now = Date()

  var body: some View {
    let isKnown = data.daysLeft(on: now) != nil
    let perDay = data.perDay(on: now)
    ScrollView {
      VStack(alignment: .leading, spacing: 4) {
        if isKnown, perDay > 0 {
          Text(data.say("Можно в день")).font(.golos(14)).foregroundStyle(ArcColor.muted)
          Text(data.sum(Double(perDay)))
            .font(.golos(34, .bold)).lineLimit(1).minimumScaleFactor(0.5)
            .privacySensitive()
        } else {
          Text(data.say(isKnown ? "Свободных денег нет" : "Откройте ARC Finance на iPhone"))
            .font(.golos(19, .semibold))
        }
        if isKnown {
          Text(data.untilWhen(on: now)).font(.golos(13)).foregroundStyle(ArcColor.muted)
        }
        HornsRow(count: 8, height: 14).padding(.vertical, 5)
        TextFieldLink(prompt: Text(data.say("На что потратили?"))) {
          Label(data.say("Сказать"), systemImage: "mic.fill")
            .font(.golos(17, .bold))
            .foregroundStyle(ArcColor.ground)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(ArcColor.honey, in: RoundedRectangle(cornerRadius: 16))
        } onSubmit: { onPhrase($0) }
        .buttonStyle(.plain)
        if isKnown {
          Text(data.say("Частые траты")).font(.golos(13)).foregroundStyle(ArcColor.muted).padding(.top, 10)
          ForEach(Array(data.buttons.prefix(4).enumerated()), id: \.offset) { _, button in
            Button {
              onPhrase("\(button.title) \(WidgetData.plain(button.amount))")
            } label: {
              HStack {
                Text(data.say(button.title)).lineLimit(1)
                Spacer(minLength: 6)
                Text(data.sum(button.amount)).fontWeight(.bold).foregroundStyle(ArcColor.honey).lineLimit(1)
              }
              .font(.golos(15))
              .padding(.horizontal, 12)
              .frame(minHeight: 44)
              .background(ArcColor.raised, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 4)
    }
    .containerBackground(ArcColor.ground.gradient, for: .navigation)
    .background(ArcColor.ground)
    // The hand is raised: the day may have changed.
    .onChange(of: phase) { now = Date() }
  }
}

private struct Note<Action: View>: View {
  let title: String
  let text: String
  var ornament = ArcColor.honey
  @ViewBuilder let action: Action

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if !title.isEmpty { Text(title).font(.golos(14)).foregroundStyle(ArcColor.muted) }
      Text(text).font(.golos(20, .bold)).lineLimit(4).minimumScaleFactor(0.6)
      HornsRow(color: ornament, count: 8, height: 14)
      action
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .padding(.horizontal, 6)
    .background(ArcColor.ground)
  }
}
