import 'dart:math' as math;
import '../models/bank.dart';
import '../models/bank_statement.dart';
import 'mbank_parser_service.dart';

/// Reads the table of operations out of a bank statement. Every bank draws its
/// own table, so nothing is tied to one of them: the rows are found by their
/// dates, the columns by their headings and, where a statement has the balance
/// after each operation, the signs are checked against it.
class StatementParser {
  /// Null when the words are not a statement, e.g. of a receipt.
  static BankStatement? parse(List<StatementWord> words, {DateTime? now}) =>
      _StatementReader(words, now ?? DateTime.now()).read();
}

enum _Kind { expense, income, balance, fee, amount, date, currency, number, status, text }

class _Column {
  final _Kind kind;
  double left, right;

  _Column(this.kind, this.left, this.right);

  double distanceTo(double from, double to) => math.max(0, math.max(left - to, from - right));
  double overlapWith(double from, double to) => math.min(right, to) - math.max(left, from);
}

class _Line {
  final List<StatementWord> words;
  _Line(this.words);

  int get page => words.first.page;
  double get left => words.first.x;
  double get middle => words.first.middle;
  double get height => words.map((w) => w.height).reduce(math.max);
  late final String text = words.map((w) => w.text).join(' ');
}

/// A sum inside a line: the words from [first] to [last].
class _Money {
  final double value;
  final int sign;
  final String? currency;
  final double left, right;
  final List<StatementWord> words;

  /// Has tyiyn, a sign or a currency, so it is not a number of something.
  final bool isCertain;

  /// Stands apart, not inside a sentence.
  final bool isAlone;

  const _Money({
    required this.value,
    required this.sign,
    required this.currency,
    required this.left,
    required this.right,
    required this.words,
    required this.isCertain,
    required this.isAlone,
  });
}

/// An operation before the signs are known.
class _Draft {
  final DateTime date;
  double amount;
  final double fee;
  bool? isIncome;
  double? balance;
  final String text;

  _Draft(this.date, this.amount, this.isIncome, this.balance, this.fee, this.text);
}

class _StatementReader {
  final List<StatementWord> source;
  final DateTime now;

  _StatementReader(this.source, this.now);

  static final RegExp _date = RegExp(r'^(\d{1,2})[./\-](\d{1,2})[./\-](\d{4}|\d{2})(?:г\.?)?[,;.]?$');
  static final RegExp _isoDate = RegExp(r'^(\d{4})[.\-/](\d{2})[.\-/](\d{2})[,;]?$');
  static final RegExp _time = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?[,;]?$');
  static final RegExp _number = RegExp(
    r"^([+\-−–]?)(\d{1,3}(?:[  ',]\d{3})+(?:[.,]\d{1,2})?|\d{1,3}(?:\.\d{3})+,\d{1,2}|\d+(?:[.,]\d{1,2})?)([−–\-]?)$",
  );
  static final RegExp _thousands = RegExp(r'^[+\-−–]?\d{1,3}(?: \d{3})*$');
  static final RegExp _nextThousand = RegExp(r'^\d{3}(?:[.,]\d{1,2})?[−–\-]?$');
  static final RegExp _currency = RegExp(r'^(kgs|сом(?:ов|а)?|som|⃀|с\.?|usd|\$|eur|€|rub|руб\.?|₽|kzt|₸|uzs|cny|try)[.,;]?$', caseSensitive: false);
  static final RegExp _withCurrency = RegExp(r'^([+\-−–]?[\d.,]*\d)(kgs|сом|⃀|usd|\$|eur|€|rub|₽|kzt|₸)$', caseSensitive: false);
  static final RegExp _letters = RegExp('[A-Za-zА-Яа-яЁёҮүӨөҢң]');

  static const List<String> _months = [
    'янв', 'фев', 'мар', 'апр', 'ма', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек', //
  ];

  /// Lines that belong to the statement, not to an operation.
  static final RegExp _service = RegExp(
    r'(?:входящ|исходящ|начальн|конечн|текущ|доступн)\S*\s+(?:остаток|баланс|сальдо)|(?:остаток|баланс|сальдо)\s+(?:на|средств)|'
    r'^\s*(?:итого|всего|оборот|остаток|баланс|сальдо|страниц|стр\.|page|выписка|дата печати|дата формирования|'
    r'сформирован|подпись|печать|м\.\s?п\.|исполнитель|жыйынтыгы|total|opening|closing)',
    caseSensitive: false,
  );
  static final RegExp _cancelled = RegExp('отклон[её]н|отмен[её]н|неуспешн|declined|cancell?ed', caseSensitive: false);
  static final RegExp _openingLabel = RegExp(
    r'(?:входящ|начальн)\S*\s+(?:остаток|баланс|сальдо)|(?:остаток|баланс|сальдо)\s+на начало|opening balance',
    caseSensitive: false,
  );
  static final RegExp _closingLabel = RegExp(
    r'(?:исходящ|конечн)\S*\s+(?:остаток|баланс|сальдо)|(?:остаток|баланс|сальдо)\s+на конец|closing balance',
    caseSensitive: false,
  );

  static final Map<_Kind, RegExp> _headings = {
    _Kind.expense: RegExp('расход|списан|снят|дебет|чыгым|debit|withdraw|paid out'),
    _Kind.income: RegExp('приход|поступл|зачислен|кредит|пополнен|киреше|кирүү|credit|deposit|paid in'),
    _Kind.balance: RegExp('остат|баланс|сальдо|калдык|balance'),
    _Kind.fee: RegExp('комисс|fee'),
    _Kind.amount: RegExp('сумма|суммасы|amount'),
    _Kind.date: RegExp('дата|күнү|date|время|time'),
    _Kind.currency: RegExp('валют|currency'),
    _Kind.number: RegExp('№|номер|n/n|п/п'),
    _Kind.status: RegExp('статус|status|код|мсс|mcc'),
    _Kind.text: RegExp('описан|назначен|операци|детал|содержан|контрагент|получател|отправител|маалымат|тип|вид|description|details|merchant|purpose|type'),
  };
  static const Set<_Kind> _sums = {_Kind.expense, _Kind.income, _Kind.balance, _Kind.fee, _Kind.amount};

  late final List<_Line> _lines = _linesOf(source);
  late final int _year = _findYear();
  String _accountCurrency = 'KGS';

  BankStatement? read() {
    if (_lines.isEmpty) return null;
    final blocks = _blocks();
    if (blocks.isEmpty) return null;

    final before = _lines.take(_lines.indexOf(blocks.first.$2.first)).toList();
    final about = before.map((l) => l.text).join('\n');
    _accountCurrency = _currencyOf(about);

    final drafts = <_Draft>[];
    final loose = <(_Draft, List<_Money>)>[];
    var hasMinus = false, hasPlus = false;
    for (final (date, lines, columns) in blocks) {
      final block = _read(date, lines, columns);
      if (block == null) continue;
      drafts.add(block.$1);
      loose.add((block.$1, block.$2));
      hasMinus |= block.$2.first.sign < 0;
      hasPlus |= block.$2.first.sign > 0;
    }
    if (drafts.isEmpty) return null;

    _findBalances(loose);
    _checkWithBalances(drafts, _labelled(_openingLabel));
    for (final draft in drafts) {
      // A statement that marks only one direction leaves the other bare.
      if (draft.isIncome == null && hasMinus != hasPlus) draft.isIncome = hasMinus;
    }

    final rows = [for (final draft in drafts) _name(draft)];
    final period = _dates(about);
    // Not List.sort: operations of one day keep the order of the statement.
    final isOldestFirst = rows.first.date.isBefore(rows.last.date);
    final ordered = isOldestFirst ? rows.reversed.toList() : rows;
    final sorted = ordered.indexed.toList()
      ..sort((a, b) {
        final byDate = b.$2.date.compareTo(a.$2.date);
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });

    return BankStatement(
      bank: Bank.of(about) ?? Bank.of(_lines.where((l) => _service.hasMatch(l.text)).map((l) => l.text).join('\n')),
      cardDigits: _cardDigits(about),
      currency: _accountCurrency,
      opening: _labelled(_openingLabel),
      closing: _labelled(_closingLabel),
      until: period.isEmpty ? null : period.reduce((a, b) => a.isAfter(b) ? a : b),
      rows: [for (final (_, row) in sorted) row],
    );
  }

  // Lines and dates

  static List<_Line> _linesOf(List<StatementWord> source) {
    final words = source.where((w) => w.text.trim().isNotEmpty).toList()
      ..sort((a, b) => a.page != b.page ? a.page.compareTo(b.page) : a.middle.compareTo(b.middle));
    final groups = <List<StatementWord>>[];
    for (final word in words) {
      final last = groups.lastOrNull;
      if (last != null &&
          last.first.page == word.page &&
          (word.middle - last.first.middle).abs() < 0.5 * math.min(word.height, last.first.height)) {
        last.add(word);
      } else {
        groups.add([word]);
      }
    }
    return [for (final group in groups) _Line(group..sort((a, b) => a.x.compareTo(b.x)))];
  }

  int _findYear() {
    for (final word in source) {
      final match = _date.firstMatch(word.text) ?? _isoDate.firstMatch(word.text);
      final year = RegExp(r'20\d\d').firstMatch(match?.group(0) ?? '');
      if (year != null) return int.parse(year.group(0)!);
    }
    return now.year;
  }

  static DateTime? _valid(int year, int month, int day) {
    if (year < 100) year += 2000;
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(year, month, day);
  }

  /// The date that begins at [i], and how many words it takes.
  (DateTime, int)? _dateAt(List<StatementWord> words, int i) {
    final text = words[i].text;
    final plain = _date.firstMatch(text);
    if (plain != null) {
      final date = _valid(int.parse(plain[3]!), int.parse(plain[2]!), int.parse(plain[1]!));
      return date == null ? null : (date, 1);
    }
    final iso = _isoDate.firstMatch(text);
    if (iso != null) {
      final date = _valid(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
      return date == null ? null : (date, 1);
    }
    // «12 декабря 2026», «12 дек.»
    if (i + 1 < words.length && RegExp(r'^\d{1,2}$').hasMatch(text)) {
      final name = words[i + 1].text.toLowerCase();
      final month = name.length < 3 || !RegExp(r'^[а-я]+[.,]?$').hasMatch(name)
          ? -1
          : _months.indexWhere(name.startsWith);
      if (month < 0 || (month == 4 && !RegExp(r'^ма[йя][.,]?$').hasMatch(name))) return null;
      final year = i + 2 < words.length && RegExp(r'^20\d\d').hasMatch(words[i + 2].text)
          ? int.parse(words[i + 2].text.substring(0, 4))
          : null;
      var date = _valid(year ?? _year, month + 1, int.parse(text));
      if (date == null) return null;
      if (year == null && date.isAfter(now.add(const Duration(days: 1)))) {
        date = DateTime(date.year - 1, date.month, date.day);
      }
      return (date, year == null ? 2 : 3);
    }
    return null;
  }

  static List<DateTime> _dates(String text) => [
    for (final match in RegExp(r'(?<!\d)(\d{1,2})[./](\d{1,2})[./](\d{4})').allMatches(text))
      ?_valid(int.parse(match[3]!), int.parse(match[2]!), int.parse(match[1]!)),
  ];

  /// The date a line begins with. A number of the row may come before it.
  (DateTime, int, int)? _leadingDate(_Line line) {
    for (var i = 0; i < math.min(2, line.words.length); i++) {
      final found = _dateAt(line.words, i);
      if (found != null) return (found.$1, i, found.$2);
      if (!RegExp(r'^\d+[.)]?$').hasMatch(line.words[i].text)) return null;
    }
    return null;
  }

  // Rows

  /// The lines of every operation with its date and the columns of its page.
  List<(DateTime, List<_Line>, List<_Column>)> _blocks() {
    final dated = <int, DateTime>{};
    final places = <int, double>{};
    for (var i = 0; i < _lines.length; i++) {
      final found = _leadingDate(_lines[i]);
      if (found == null || _service.hasMatch(_lines[i].text)) continue;
      dated[i] = found.$1;
      places[i] = _lines[i].words[found.$2].x;
    }
    if (dated.isEmpty) return const [];

    // The dates of the operations stand under each other.
    bool isNear(double a, double b) => (a - b).abs() < 14;
    var column = places.values.first;
    var most = 0;
    for (final x in places.values) {
      final count = places.values.where((other) => isNear(x, other)).length;
      if (count > most) {
        most = count;
        column = x;
      }
    }
    dated.removeWhere((i, _) => !isNear(places[i]!, column));

    final headings = _findHeadings(dated.keys.first);
    final withSum = dated.keys.where((i) => _moneyIn(_lines[i]).isNotEmpty).length;
    if (withSum * 2 < dated.length) {
      final byDay = _groupedByDay(dated);
      if (byDay.isNotEmpty) return byDay;
    }

    final anchors = dated.keys.toList();
    final taken = {for (final i in anchors) i: <int>[i]};
    for (var a = 0; a <= anchors.length; a++) {
      final from = a == 0 ? _afterHeading(anchors.first, headings) : anchors[a - 1] + 1;
      final to = a == anchors.length ? _lines.length : anchors[a];
      final between = <int>[];
      for (var i = from; i < to; i++) {
        if (_isHeading(i, headings)) continue;
        if (_service.hasMatch(_lines[i].text)) {
          // Everything after the totals is not about the last operation.
          if (a == anchors.length || _lines[i].page != _lines[to].page) break;
          continue;
        }
        between.add(i);
      }
      final split = _split(
        a == 0 ? null : anchors[a - 1],
        between,
        a == anchors.length ? null : anchors[a],
      );
      if (a > 0) taken[anchors[a - 1]]!.addAll(between.take(split));
      if (a < anchors.length) taken[anchors[a]]!.insertAll(0, between.skip(split));
    }

    return [
      for (final i in anchors)
        (dated[i]!, [for (final l in taken[i]!) _lines[l]], _columnsFor(_lines[i].page, headings)),
    ];
  }

  /// How many of the lines [between] two operations belong to the upper one.
  /// Rows of a table stand further apart than the lines inside one.
  int _split(int? upper, List<int> between, int? lower) {
    if (between.isEmpty) return 0;
    final all = [?upper, ...between, ?lower];
    final gaps = <double>[
      for (var i = 0; i + 1 < all.length; i++)
        _lines[all[i]].page == _lines[all[i + 1]].page
            ? _lines[all[i + 1]].middle - _lines[all[i]].middle
            : double.infinity,
    ];
    if (upper == null) {
      // Only what touches the first operation.
      var from = between.length;
      while (from > 0 && gaps[from - 1] < 2 * _lines[between[from - 1]].height) {
        from--;
      }
      return from;
    }
    if (lower == null) {
      var to = 0;
      while (to < between.length && gaps[to] < 2.4 * _lines[between[to]].height) {
        to++;
      }
      return to;
    }
    final widest = gaps.reduce(math.max);
    final narrowest = gaps.reduce(math.min);
    return widest > narrowest * 1.2 ? gaps.indexOf(widest) : between.length;
  }

  /// A history: the day is a heading, the operations under it have no date.
  List<(DateTime, List<_Line>, List<_Column>)> _groupedByDay(Map<int, DateTime> days) {
    final result = <(DateTime, List<_Line>, List<_Column>)>[];
    DateTime? day;
    final waiting = <_Line>[];
    for (var i = days.keys.first; i < _lines.length; i++) {
      if (days[i] != null) {
        day = days[i];
        waiting.clear();
        continue;
      }
      final line = _lines[i];
      if (_service.hasMatch(line.text)) continue;
      final hasSum = _moneyIn(line).any((m) => m.isCertain);
      if (hasSum) {
        result.add((day!, [...waiting, line], const []));
        waiting.clear();
      } else if (result.isNotEmpty &&
          result.last.$1 == day &&
          result.last.$2.last.page == line.page &&
          line.middle - result.last.$2.last.middle < 1.8 * line.height) {
        result.last.$2.add(line);
      } else {
        waiting.add(line);
      }
    }
    return result;
  }

  // Headings

  /// Columns by the page, and the lines they take.
  (Map<int, List<_Column>>, Set<int>) _findHeadings(int firstRow) {
    final columns = <int, List<_Column>>{};
    final taken = <int>{};
    for (final page in {for (final l in _lines) l.page}) {
      var best = -1;
      var most = 1;
      for (var i = 0; i < _lines.length; i++) {
        final line = _lines[i];
        if (line.page != page || _leadingDate(line) != null) continue;
        if (_moneyIn(line).any((m) => m.isCertain)) continue;
        final kinds = {for (final c in _headingCells(line.words)) c.kind};
        if (kinds.length > most && kinds.any(_sums.contains)) {
          most = kinds.length;
          best = i;
        }
      }
      if (best < 0) continue;

      // A heading may take two or three lines.
      final height = _lines[best].height;
      final words = <StatementWord>[];
      for (var i = math.max(0, best - 2); i <= math.min(_lines.length - 1, best + 2); i++) {
        final line = _lines[i];
        if (line.page != page ||
            (line.middle - _lines[best].middle).abs() > 2.6 * height ||
            _leadingDate(line) != null ||
            _moneyIn(line).any((m) => m.isCertain) ||
            (i != best && _headingCells(line.words).isEmpty && RegExp(r'\d').hasMatch(line.text))) {
          continue;
        }
        if (i != best && _headingCells(line.words).isEmpty && i < best) continue;
        taken.add(i);
        words.addAll(line.words);
      }
      columns[page] = _headingCells(words);
    }
    return (columns, taken);
  }

  static List<_Column> _headingCells(List<StatementWord> words) {
    // Words of one heading stand close to each other or one over another.
    final cells = <List<StatementWord>>[];
    for (final word in [...words]..sort((a, b) => a.x.compareTo(b.x))) {
      final cell = cells.where((c) {
        final left = c.map((w) => w.x).reduce(math.min);
        final right = c.map((w) => w.right).reduce(math.max);
        return word.x < right + 0.6 * word.height && word.right > left;
      }).firstOrNull;
      if (cell == null) {
        cells.add([word]);
      } else {
        cell.add(word);
      }
    }

    final result = <_Column>[];
    for (final cell in cells) {
      cell.sort((a, b) => (a.middle - b.middle).abs() > a.height / 2 ? a.middle.compareTo(b.middle) : a.x.compareTo(b.x));
      final named = [
        for (final word in cell)
          for (final kind in const [_Kind.expense, _Kind.income, _Kind.balance])
            if (_headings[kind]!.hasMatch(word.text.toLowerCase())) (kind, word),
      ];
      // «Расход Приход Остаток» printed close together.
      if ({for (final (kind, _) in named) kind}.length > 1) {
        for (final (kind, word) in named) {
          result.add(_Column(kind, word.x, word.right));
        }
        continue;
      }
      final text = cell.map((w) => w.text.toLowerCase()).join(' ');
      if (text.length > 60) continue;
      final kind = _headings.entries.where((e) => e.value.hasMatch(text)).firstOrNull?.key;
      if (kind == null) continue;
      result.add(_Column(
        kind,
        cell.map((w) => w.x).reduce(math.min),
        cell.map((w) => w.right).reduce(math.max),
      ));
    }
    return result;
  }

  static bool _isHeading(int line, (Map<int, List<_Column>>, Set<int>) headings) => headings.$2.contains(line);

  int _afterHeading(int row, (Map<int, List<_Column>>, Set<int>) headings) {
    for (var i = row - 1; i >= 0; i--) {
      if (_isHeading(i, headings)) return i + 1;
    }
    return row;
  }

  /// A heading is often printed on the first page only.
  static List<_Column> _columnsFor(int page, (Map<int, List<_Column>>, Set<int>) headings) {
    for (var p = page; p >= 0; p--) {
      final columns = headings.$1[p];
      if (columns != null) return columns;
    }
    return const [];
  }

  // Sums

  static String _code(String raw) {
    final lower = raw.toLowerCase();
    if (lower.startsWith('usd') || lower.startsWith(r'$')) return 'USD';
    if (lower.startsWith('eur') || lower.startsWith('€')) return 'EUR';
    if (lower.startsWith('ru') || lower.startsWith('ру') || lower.startsWith('₽')) return 'RUB';
    if (lower.startsWith('kzt') || lower.startsWith('₸')) return 'KZT';
    if (lower.startsWith('uzs')) return 'UZS';
    if (lower.startsWith('cny')) return 'CNY';
    if (lower.startsWith('try')) return 'TRY';
    return 'KGS';
  }

  static double? _value(String digits) {
    final decimal = RegExp(r'[.,](\d{1,2})$').firstMatch(digits);
    final whole = (decimal == null ? digits : digits.substring(0, decimal.start)).replaceAll(RegExp(r'\D'), '');
    return double.tryParse(decimal == null ? whole : '$whole.${decimal[1]}');
  }

  static bool _isSign(String text) => const {'+', '-', '−', '–'}.contains(text);

  final Map<_Line, List<_Money>> _known = {};

  List<_Money> _moneyIn(_Line line) => _known[line] ??= _findMoney(line);

  List<_Money> _findMoney(_Line line) {
    final words = line.words;
    final result = <_Money>[];
    // What belongs to dates is not money.
    final busy = <int>{};
    for (var i = 0; i < words.length; i++) {
      final date = _dateAt(words, i);
      if (date != null) busy.addAll([for (var k = 0; k < date.$2; k++) i + k]);
      if (_time.hasMatch(words[i].text)) busy.add(i);
    }

    double gap(int a, int b) => words[b].x - words[a].right;

    var i = 0;
    while (i < words.length) {
      final start = i;
      if (busy.contains(i)) {
        i++;
        continue;
      }
      var text = words[i].text.replaceAll(' ', ' ');
      if (_isSign(text) && i + 1 < words.length && gap(i, i + 1) < 0.8 * words[i + 1].height) {
        i++;
        text += words[i].text;
      }
      String? currency;
      final joined = _withCurrency.firstMatch(text);
      if (joined != null) {
        text = joined[1]!;
        currency = _code(joined[2]!);
      }
      while (currency == null &&
          i + 1 < words.length &&
          _thousands.hasMatch(text) &&
          !busy.contains(i + 1) &&
          gap(i, i + 1) < 0.6 * words[i].height) {
        final next = _withCurrency.firstMatch(words[i + 1].text);
        final digits = next?[1] ?? words[i + 1].text;
        if (!_nextThousand.hasMatch(digits)) break;
        text += ' $digits';
        if (next != null) currency = _code(next[2]!);
        i++;
      }
      final match = _number.firstMatch(text);
      final value = match == null ? null : _value(match[2]!);
      if (match == null || value == null || text.length > 16) {
        i = start + 1;
        continue;
      }
      var end = i;
      if (currency == null &&
          i + 1 < words.length &&
          _currency.hasMatch(words[i + 1].text) &&
          gap(i, i + 1) < 1.2 * words[i].height) {
        end = ++i;
        currency = _code(words[i].text);
      }
      final sign = match[1]!.isNotEmpty ? match[1]! : match[3]!;

      bool isText(int k) =>
          k >= 0 &&
          k < words.length &&
          !busy.contains(k) &&
          _letters.hasMatch(words[k].text) &&
          !_currency.hasMatch(words[k].text);
      final touchesLeft = isText(start - 1) && gap(start - 1, start) < 0.9 * words[start].height;
      final touchesRight = isText(end + 1) && gap(end, end + 1) < 0.9 * words[end].height;

      result.add(_Money(
        value: value,
        sign: sign.isEmpty ? 0 : (sign == '+' ? 1 : -1),
        currency: currency,
        left: words[start].x,
        right: words[end].right,
        words: words.sublist(start, end + 1),
        isCertain: sign.isNotEmpty || currency != null || RegExp(r'[.,]\d{2}$').hasMatch(match[2]!),
        isAlone: !touchesLeft && !touchesRight,
      ));
      i = end + 1;
    }
    return result;
  }

  static _Column? _columnOf(double left, double right, List<_Column> columns) {
    _Column? best;
    for (final column in columns) {
      if (best == null) {
        best = column;
        continue;
      }
      final near = column.distanceTo(left, right).compareTo(best.distanceTo(left, right));
      if (near < 0 || (near == 0 && column.overlapWith(left, right) > best.overlapWith(left, right))) {
        best = column;
      }
    }
    return best;
  }

  /// The operation and the sums it was read from, the amount first.
  (_Draft, List<_Money>)? _read(DateTime date, List<_Line> lines, List<_Column> columns) {
    final whole = lines.map((l) => l.text).join(' ');
    if (_cancelled.hasMatch(whole)) return null;

    final byKind = <_Kind, List<_Money>>{};
    final free = <_Money>[];
    final all = [for (final line in lines) ..._moneyIn(line)];
    for (final money in all.where((m) => m.isAlone)) {
      final kind = columns.isEmpty ? null : _columnOf(money.left, money.right, columns)?.kind;
      if (kind != null && _sums.contains(kind)) {
        (byKind[kind] ??= []).add(money);
      } else if (money.isCertain) {
        free.add(money);
      }
    }

    _Money? amount;
    bool? isIncome;
    final spent = byKind[_Kind.expense]?.where((m) => m.value > 0).firstOrNull;
    final got = byKind[_Kind.income]?.where((m) => m.value > 0).firstOrNull;
    if (spent != null || got != null) {
      amount = spent ?? got;
      isIncome = spent == null;
    } else {
      final sums = (byKind[_Kind.amount] ?? const <_Money>[]).where((m) => m.value > 0).toList();
      // «Сумма операции» in dollars, then «Сумма в валюте счёта».
      amount = sums.where((m) => m.currency == _accountCurrency).firstOrNull ?? sums.lastOrNull;
      amount ??= free.where((m) => m.value > 0).firstOrNull;
      amount ??= columns.any((c) => _sums.contains(c.kind))
          ? null
          : all.where((m) => m.isCertain && m.value > 0).lastOrNull;
      if (amount == null) return null;
      if (amount.sign != 0) isIncome = amount.sign > 0;
    }

    final spare = free.where((m) => m != amount).toList();
    final used = <StatementWord>{
      ...amount!.words,
      for (final sums in byKind.values) ...sums.expand((m) => m.words),
      ...spare.expand((m) => m.words),
    };
    return (
      _Draft(
        _withTime(date, lines),
        amount.value,
        isIncome,
        byKind[_Kind.balance]?.firstOrNull?.value,
        byKind[_Kind.fee]?.firstOrNull?.value ?? 0,
        _describe(lines, columns, used),
      ),
      [amount, ...spare],
    );
  }

  static DateTime _withTime(DateTime date, List<_Line> lines) {
    for (final line in lines) {
      for (final word in line.words) {
        final time = _time.firstMatch(word.text);
        if (time == null) continue;
        final hour = int.parse(time[1]!), minute = int.parse(time[2]!);
        if (hour < 24 && minute < 60) return DateTime(date.year, date.month, date.day, hour, minute);
      }
    }
    // Without a time the operation is put in the middle of its day.
    return DateTime(date.year, date.month, date.day, 12);
  }

  /// The words that are left when the date and the sums are taken away.
  String _describe(List<_Line> lines, List<_Column> columns, Set<StatementWord> used) {
    final texts = columns.where((c) => c.kind == _Kind.text).toList();
    final parts = List.generate(math.max(1, texts.length), (_) => <String>[]);
    for (final line in lines) {
      final words = line.words;
      for (var i = 0; i < words.length; i++) {
        final date = _dateAt(words, i);
        if (date != null) {
          i += date.$2 - 1;
          continue;
        }
        final word = words[i];
        if (used.contains(word) || _time.hasMatch(word.text)) continue;
        final kind = _columnOf(word.x, word.right, columns)?.kind;
        if (kind == _Kind.number || kind == _Kind.status || kind == _Kind.currency) continue;
        final isFirst = i == 0 && line.words.length > 1 && _dateAt(words, 1) != null;
        if (isFirst || _currency.hasMatch(word.text) && word.text.length > 1) continue;
        final column = texts.length < 2 ? 0 : texts.indexOf(_columnOf(word.x, word.right, texts)!);
        parts[column].add(word.text);
      }
    }
    return parts.map((p) => p.join(' ')).where((p) => p.isNotEmpty).join(', ');
  }

  // Balances

  /// Without headings the last sum of a row may be the balance after it.
  static void _findBalances(List<(_Draft, List<_Money>)> rows) {
    if (rows.length < 3 || rows.any((r) => r.$1.balance != null)) return;
    if (rows.any((r) => r.$2.length < 2)) return;
    final amounts = [for (final (draft, _) in rows) draft.amount];
    final balances = [for (final (_, sums) in rows) sums.last.value];
    if (math.max(_matches(amounts, balances, -1), _matches(amounts, balances, 1)) * 2 < rows.length) return;
    for (var i = 0; i < rows.length; i++) {
      rows[i].$1.balance = balances[i];
    }
  }

  static int _matches(List<double> amounts, List<double> balances, int step) {
    var count = 0;
    for (var i = 0; i < amounts.length; i++) {
      final before = i + step;
      if (before < 0 || before >= amounts.length) continue;
      if (((balances[i] - balances[before]).abs() - amounts[i]).abs() < 0.01) count++;
    }
    return count;
  }

  /// The change of the balance tells the sign and whether the fee is on top.
  static void _checkWithBalances(List<_Draft> rows, double? opening) {
    if (rows.length < 2 || rows.any((r) => r.balance == null)) return;
    final amounts = [for (final r in rows) r.amount];
    final balances = [for (final r in rows) r.balance!];
    final step = _matches(amounts, balances, -1) >= _matches(amounts, balances, 1) ? -1 : 1;
    if (_matches(amounts, balances, step) == 0) return;
    for (var i = 0; i < rows.length; i++) {
      final at = i + step;
      final before = at >= 0 && at < rows.length ? balances[at] : opening;
      if (before == null) continue;
      final change = balances[i] - before;
      final row = rows[i];
      if ((change.abs() - row.amount).abs() < 0.01) {
        row.isIncome = change > 0;
      } else if (row.fee > 0 && (-change - row.amount - row.fee).abs() < 0.01) {
        row.isIncome = false;
        row.amount += row.fee;
      }
    }
  }

  double? _labelled(RegExp label) {
    for (final line in _lines) {
      final match = label.firstMatch(line.text);
      if (match == null) continue;
      final sums = _moneyIn(line).where((m) => m.isCertain).toList();
      if (sums.isNotEmpty) return sums.last.sign < 0 ? -sums.last.value : sums.last.value;
    }
    return null;
  }

  // Names

  static String _currencyOf(String about) {
    final match = RegExp(
      r'(?:валюта|currency)[^\n]{0,20}?(kgs|сом|usd|eur|rub|kzt|доллар|евро|рубл)',
      caseSensitive: false,
    ).firstMatch(about);
    final name = match?[1]?.toLowerCase() ?? '';
    if (name == 'доллар') return 'USD';
    if (name == 'евро') return 'EUR';
    return _code(name);
  }

  static String? _cardDigits(String about) {
    final masked = RegExp(r'[*xX•·]{2,}\s?(\d{4})(?!\d)').firstMatch(about);
    if (masked != null) return masked[1];
    final full = RegExp(r'(?:сч[её]т|карт|эсеп|account|card)[^\d\n]{0,30}(\d[\d ]{10,22}\d)', caseSensitive: false).firstMatch(about);
    final digits = full?[1]?.replaceAll(' ', '');
    return digits?.substring(digits.length - 4);
  }

  /// Everything banks write before the name of the shop.
  static final RegExp _opening = RegExp(
    r'^(?:(?:безналичн\S*|розничн\S*|онлайн|интернет|qr|pos|pay|ecom|purchase|payment|retail|'
    r'оплат\S*|покупк\S*|списани\S*|плат[её]ж\S*|проведени\S*|операци\S*|товар\S*|услуг\S*|работ\S*|терминал\S*|карт\S*|'
    r'торгов\S*|точк\S*|коммунальн\S*|сч[её]т\S*|в|и|по|с|со|за|на|через|для)(?:[\s:,.\-–/]+|$))+',
    caseSensitive: false,
  );
  static final RegExp _place = RegExp(r'[\s,/\\>]+(?:bishkek|osh|бишкек|ош|kg|kgz|кыргызстан|kyrgyzstan)\.?$', caseSensitive: false);
  static final RegExp _codes = RegExp(r'(?<![\p{L}\d])(?:[*xX•]{2,}\s?\d{2,4}|\d[\d*xX•]{4,}|(?:rrn|ref|mcc|id|код|№)[:\s]*\d+)(?![\p{L}\d])', unicode: true, caseSensitive: false);
  static final RegExp _transfer = RegExp('перевод|перевел|перевёл|transfer|p2p|которуу', caseSensitive: false);

  /// «Перевод клиенту Айбек Б.», «Перевод от Гульнара К.»
  static final RegExp _person = RegExp(
    r'(?:клиенту|клиента|от|кому|получатель:?|отправитель:?)\s+((?:[А-ЯЁҮӨҢA-Z][\p{L}\-]*\.?\s?){1,3})',
    unicode: true,
  );

  static String? _shopIn(String text) {
    var name = text.replaceAll(_codes, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (_transfer.hasMatch(name)) return _person.firstMatch(name)?[1]?.trim();
    name = name.replaceFirst(_opening, '');
    while (_place.hasMatch(name)) {
      name = name.replaceFirst(_place, '');
    }
    name = name.replaceAll(RegExp(r"""^[\s"'«,.:;/\\\-]+|[\s"'»,:;/\\\-]+$"""), '');
    if (_letters.allMatches(name).length < 2) return null;
    name = name[0].toUpperCase() + name.substring(1);
    if (name.length <= 40) return name;
    final cut = name.lastIndexOf(' ', 40);
    return name.substring(0, cut > 10 ? cut : 40);
  }

  StatementRow _name(_Draft draft) {
    Map<String, dynamic> event(bool isIncome) => {
      'source': 'statement',
      'body': draft.text,
      'amount': draft.amount,
      'isIncome': isIncome,
      'merchant': _shopIn(draft.text),
    };
    // «1.00 сом» only makes the text readable for the rules of messages.
    final isIncome = draft.isIncome ??
        MBankParserService.parse('${draft.text} 1.00 сом')?.type.name == 'income';
    final parsed = MBankParserService.fromEvent(event(isIncome))!;
    return StatementRow(
      date: draft.date,
      amount: draft.amount,
      isIncome: isIncome,
      isSignKnown: draft.isIncome != null,
      balance: draft.balance,
      title: parsed.title,
      categoryId: parsed.categoryId,
      text: draft.text,
    );
  }
}
