import '../l10n/tr.dart';

/// Tips shown by the capybara. The Android widget has the same list in
/// ArcCapyWidgetProvider.kt.
const capybaraTips = [
  'Подождите день перед крупной покупкой. Если завтра она всё ещё нужна — берите.',
  'Скидка 70% — это всё равно потраченные 30%.',
  'Записывайте трату сразу: вечером половина забудется.',
  'Отложите часть зарплаты в день зарплаты, а не в конце месяца.',
  'Проверьте подписки. Одну наверняка можно отключить.',
  'Список продуктов дома экономит больше, чем акции в магазине.',
  'Такси дважды в неделю — это уже отдельная статья бюджета.',
  'Небольшой запас на счёте спокойнее, чем новая вещь в шкафу.',
  'Сто сом в день — это 36 500 сом за год.',
  'Лимит на кафе работает, если смотреть на него до обеда, а не после.',
];

/// The tip of the day; [taps] moves to the following ones.
String capybaraTip({DateTime? now, int taps = 0}) {
  final date = now ?? DateTime.now();
  final day = DateTime.utc(date.year, date.month, date.day)
          .millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  return tr(capybaraTips[(day + taps) % capybaraTips.length]);
}
