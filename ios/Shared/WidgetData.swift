import Foundation

/// What the app has told the widgets, as on Android in WidgetStore.kt.
struct WidgetData: Codable, Equatable {
  struct QuickButton: Codable, Equatable {
    var title: String
    var amount: Double
    var categoryId: String
  }

  /// The purchase that was recorded by a button of the widget last.
  struct Recorded: Codable, Equatable {
    var id: String
    var title: String
    var amount: Double
    var at: Date
  }

  /// Ready to be shown, with stars when the sums are hidden in the app.
  var balance = "0\u{00A0}сом"
  var accountName = "Общий баланс"
  var todaySpent = "Сегодня без трат"
  /// The same two as numbers, to count what was recorded without the app.
  var total: Double?
  var spentToday = 0.0
  /// The day the spending belongs to: yesterday's is not today's.
  var day = 0
  /// What is free until the day number [until], in som.
  var free = 0
  var until = -1
  var isToSalary = false
  var isHidden = false
  var isKyrgyz = false
  var buttons = [
    QuickButton(title: "Маршрутка", amount: 25, categoryId: "cat_transport"),
    QuickButton(title: "Кофе", amount: 150, categoryId: "cat_restaurants"),
    QuickButton(title: "Обед", amount: 350, categoryId: "cat_restaurants"),
    QuickButton(title: "Такси", amount: 180, categoryId: "cat_transport"),
  ]
  var recorded: Recorded?

  static let hiddenSum = "***\u{00A0}сом"

  /// For the gallery of widgets, where nothing of the person is shown.
  static var sample: WidgetData {
    var data = WidgetData()
    data.balance = "43\u{00A0}315\u{00A0}сом"
    data.todaySpent = "Сегодня −915\u{00A0}сом"
    data.day = dayNumber(Date())
    data.free = 24_800
    data.until = data.day + 19
    data.isToSalary = true
    return data
  }

  /// Days that are left, with today; nil when they are over.
  func daysLeft(on date: Date) -> Int? {
    let left = until - Self.dayNumber(date) + 1
    return (1...31).contains(left) ? left : nil
  }

  /// Counted from the date: right also when the app was not opened for days.
  func perDay(on date: Date) -> Int { daysLeft(on: date).map { max(free, 0) / $0 } ?? 0 }

  func spent(on date: Date) -> String {
    day == Self.dayNumber(date) ? todaySpent : say("Сегодня без трат")
  }

  /// Something was recorded, or taken back, while the app was closed.
  mutating func add(_ change: Double, spent: Double, on date: Date) {
    guard let total else { return }
    let today = Self.dayNumber(date)
    self.total = total + change
    balance = (total + change < 0 && !isHidden ? "-" : "") + sum(abs(total + change))
    spentToday = max(0, (day == today ? spentToday : 0) + spent)
    day = today
    todaySpent = spentToday == 0 ? say("Сегодня без трат") : say("Сегодня") + " −" + sum(spentToday)
    free += Int(change.rounded(.down))
  }

  func sum(_ value: Double) -> String { isHidden ? Self.hiddenSum : Self.som(value) }

  /// The number of the local calendar day since 1970-01-01.
  static func dayNumber(_ date: Date, _ zone: TimeZone = .current) -> Int {
    Int(((date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))) / 86_400).rounded(.down))
  }

  /// «650,5», to be said as a part of a phrase.
  static func plain(_ value: Double) -> String {
    som(value).filter { $0.isNumber || $0 == "," }
  }

  static func som(_ value: Double) -> String {
    let formatter = NumberFormatter()
    // Of the phone's own language some write 1240 without a space.
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = "\u{00A0}"
    formatter.decimalSeparator = ","
    let isWhole = value == value.rounded()
    formatter.minimumFractionDigits = isWhole ? 0 : 2
    formatter.maximumFractionDigits = isWhole ? 0 : 2
    return (formatter.string(from: NSNumber(value: value)) ?? "\(value)") + "\u{00A0}сом"
  }

  // The words.

  func say(_ text: String) -> String { isKyrgyz ? Self.kyrgyz[text] ?? text : text }

  /// «До зарплаты 20 дней»
  func untilWhen(on date: Date) -> String {
    guard let left = daysLeft(on: date) else { return "" }
    if left == 1 { return say(isToSalary ? "Зарплата завтра" : "Последний день месяца") }
    let days = isKyrgyz ? "\(left) күн" : "\(left) \(Self.plural(left, "день", "дня", "дней"))"
    return say(isToSalary ? "До зарплаты" : "До конца месяца") + " " + days
  }

  static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    if (11...14).contains(n % 100) { return many }
    switch n % 10 {
    case 1: return one
    case 2...4: return few
    default: return many
    }
  }

  private static let kyrgyz = [
    "Общий баланс": "Жалпы баланс", "Сегодня": "Бүгүн", "Сегодня без трат": "Бүгүн чыгаша жок",
    "Расход": "Чыгаша", "Доход": "Киреше", "Можно в день": "Күнүнө болот", "в день": "күнүнө",
    "Откройте ARC, чтобы посчитать": "Эсептөө үчүн ARC тиркемесин ачыңыз",
    "Свободных денег до зарплаты нет": "Айлыкка чейин бош акча жок",
    "Свободных денег до конца месяца нет": "Айдын аягына чейин бош акча жок",
    "Зарплата завтра": "Айлык эртең", "Последний день месяца": "Айдын акыркы күнү",
    "До зарплаты": "Айлыкка чейин", "До конца месяца": "Айдын аягына чейин",
    "Записать в один тап": "Бир басуу менен жазуу", "Другая сумма": "Башка сумма",
    "Записано": "Жазылды", "Записываю": "Жазып жатам", "Не записано": "Жазылган жок",
    "Сказать": "Айтуу", "На что потратили?": "Эмнеге короттуңуз?", "Отменено": "Жокко чыгарылды",
    "Частые траты": "Көп кайталанган чыгашалар", "Свободных денег нет": "Бош акча жок",
    "Откройте ARC Finance на iPhone": "iPhone'до ARC Finance тиркемесин ачыңыз",
    "Запишется, когда iPhone будет рядом": "iPhone жанда болгондо жазылат", "Отменить": "Жокко чыгаруу", "Обед": "Түшкү тамак",
    "На что ушли деньги?": "Акча эмнеге кетти?", "Разделить счёт": "Эсепти бөлүү",
    "Другая категория": "Башка категория", "Ещё": "Дагы", "Убрать из долгов": "Карыздан алуу",
    "Категория записана": "Категория жазылды", "Записано и запомнено": "Жазылды жана эсте калды",
    "Расход записан": "Чыгаша жазылды", "Доход записан": "Киреше жазылды",
    "Поступление": "Түшүү", "Платёж": "Төлөм",
  ]
}

/// The app and its widgets are two programs, this is the place they share.
enum WidgetStore {
  private static let key = "arc_widget_data"

  /// The group is named after the app, so it changes together with its id.
  static let shared: UserDefaults? =
    (Bundle.main.object(forInfoDictionaryKey: "ArcGroup") as? String).flatMap(UserDefaults.init(suiteName:))

  static func load() -> WidgetData {
    guard let raw = shared?.data(forKey: key) else { return WidgetData() }
    return (try? JSONDecoder().decode(WidgetData.self, from: raw)) ?? WidgetData()
  }

  static func save(_ data: WidgetData) {
    shared?.set(try? JSONEncoder().encode(data), forKey: key)
  }

  static func change(_ body: (inout WidgetData) -> Void) {
    var data = load()
    body(&data)
    save(data)
  }

  /// The call «syncWidgetData» of the app.
  static func read(_ call: [String: Any], isKyrgyz: Bool, now: Date = Date()) -> WidgetData {
    var data = load()
    data.balance = call["balance"] as? String ?? data.balance
    data.accountName = call["accountName"] as? String ?? data.accountName
    data.todaySpent = call["todaySpent"] as? String ?? data.todaySpent
    data.total = call["total"] as? Double
    data.spentToday = call["spentToday"] as? Double ?? 0
    data.day = WidgetData.dayNumber(now)
    data.free = call["free"] as? Int ?? data.free
    data.until = call["until"] as? Int ?? data.until
    data.isToSalary = call["toSalary"] as? Bool ?? data.isToSalary
    data.isHidden = call["isHidden"] as? Bool ?? false
    data.isKyrgyz = isKyrgyz
    let buttons = (call["quickButtons"] as? [[String: Any]] ?? []).compactMap { button in
      (button["title"] as? String).flatMap { title in
        (button["amount"] as? Double).map {
          WidgetData.QuickButton(
            title: title, amount: $0, categoryId: button["categoryId"] as? String ?? "cat_other_expense")
        }
      }
    }
    if !buttons.isEmpty { data.buttons = buttons }
    return data
  }
}
