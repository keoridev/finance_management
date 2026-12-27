import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../l10n/tr.dart';
import '../models/shyrdak.dart';
import '../models/transaction_category.dart';
import '../theme/app_colors.dart';
import 'felt_ornament.dart';

/// The rug on the screen. With [isSewing] the last piece is stitched on when it
/// is shown.
class ShyrdakView extends StatefulWidget {
  final Shyrdak rug;
  final TransactionCategory? Function(String id) categoryOf;

  /// The number of a day from 0, or null.
  final int? selected;
  final ValueChanged<int>? onSelected;
  final bool isSewing;

  const ShyrdakView({
    super.key,
    required this.rug,
    required this.categoryOf,
    this.selected,
    this.onSelected,
    this.isSewing = false,
  });

  @override
  State<ShyrdakView> createState() => _ShyrdakViewState();
}

class _ShyrdakViewState extends State<ShyrdakView> with SingleTickerProviderStateMixin {
  late final AnimationController _needle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    value: 1,
  );
  bool _isStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isStarted) return;
    _isStarted = true;
    if (widget.isSewing && !MediaQuery.disableAnimationsOf(context)) _needle.forward(from: 0);
  }

  @override
  void dispose() {
    _needle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rug = widget.rug;
    return Semantics(
      image: true,
      label: tr('Шырдак: пришито {0} из {1}', [rug.sewn, rug.pieces.length]),
      child: AspectRatio(
        aspectRatio: ShyrdakPainter.aspectRatio,
        child: LayoutBuilder(
          builder: (context, box) => GestureDetector(
            onTapUp: widget.onSelected == null
                ? null
                : (tap) {
                    final day = ShyrdakPainter.dayAt(tap.localPosition, box.biggest, rug.pieces.length);
                    if (day != null && rug.pieces[day] != null) widget.onSelected!(day);
                  },
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _needle,
                builder: (context, _) => CustomPaint(
                  size: Size.infinite,
                  painter: ShyrdakPainter(
                    rug: rug,
                    colorOf: (id) => widget.categoryOf(id)?.color ?? AppColors.catOther,
                    bare: AppColors.surface,
                    chalk: AppColors.textMuted.withValues(alpha: 0.45),
                    mark: AppColors.textPrimary,
                    selected: widget.selected,
                    sewing: _needle.value,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ShyrdakPainter extends CustomPainter {
  final Shyrdak rug;
  final Color Function(String id) colorOf;

  /// The place of a piece that is not sewn yet, and its chalk line.
  final Color bare;
  final Color chalk;

  /// Around the selected piece.
  final Color mark;
  final int? selected;

  /// From 0 to 1 while the last piece is being stitched on.
  final double sewing;

  const ShyrdakPainter({
    required this.rug,
    required this.colorOf,
    required this.bare,
    required this.chalk,
    required this.mark,
    this.selected,
    this.sewing = 1,
  });

  static const int columns = 7;
  static const int rows = 5;

  /// The border, in pieces.
  static const double _border = 0.5;
  static const double aspectRatio = (columns + _border * 2) / (rows + _border * 2);

  static const Color undyed = Color(0xFFEFE8D8);
  static const Color _cord = Color(0xFFFBF7EC);
  static const Color _stitch = Color(0xFF6B4A33);

  /// The places without a day: the corners always, and as many in the middle as
  /// a shorter month needs to be symmetrical.
  static Set<int> plainPlaces(int days) => {
    0,
    columns - 1,
    columns * (rows - 1),
    columns * rows - 1,
    ...switch (days) {
      30 => const [17],
      29 => const [16, 18],
      28 => const [16, 17, 18],
      _ => const <int>[],
    },
  };

  static List<int> placesOf(int days) {
    final plain = plainPlaces(days);
    return [for (var i = 0; i < columns * rows; i++) if (!plain.contains(i)) i];
  }

  static Rect _cellAt(int place, double side) => Rect.fromLTWH(
    (_border + place % columns) * side,
    (_border + place ~/ columns) * side,
    side,
    side,
  );

  static int? dayAt(Offset tap, Size size, int days) {
    final side = size.width / (columns + _border * 2);
    final places = placesOf(days);
    for (var i = 0; i < places.length; i++) {
      if (_cellAt(places[i], side).contains(tap)) return i;
    }
    return null;
  }

  /// A dyed felt of the same tone, dark enough to be the pattern.
  static Color deep(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness(0.3).withSaturation(math.min(hsl.saturation, 0.55)).toColor();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final side = size.width / (columns + _border * 2);
    final edge = rug.isEmpty ? const Color(0xFF8A6A50) : deep(colorOf(rug.categories.first));
    _frame(canvas, size, side, edge);

    for (final place in plainPlaces(rug.pieces.length)) {
      _plain(canvas, _cellAt(place, side), edge);
    }
    final places = placesOf(rug.pieces.length);
    final last = rug.last;
    for (final (i, piece) in rug.pieces.indexed) {
      final cell = _cellAt(places[i], side);
      if (piece == null || (i == last && sewing < 0.05)) {
        _bare(canvas, cell);
      } else if (i != last || sewing == 1) {
        _piece(canvas, cell, piece);
      }
    }
    _seams(canvas, side);

    if (last >= 0 && sewing < 1 && sewing >= 0.05) {
      // It comes down on its place, then the needle goes round it.
      final cell = _cellAt(places[last], side);
      final down = Curves.easeOutCubic.transform((sewing / 0.35).clamp(0.0, 1.0));
      _bare(canvas, cell);
      _piece(canvas, cell.inflate((1 - down) * side * 0.22), rug.pieces[last]!);
      final around = Path()..addRect(cell.deflate(side * 0.05));
      final metric = around.computeMetrics().first;
      final gone = metric.length * ((sewing - 0.35) / 0.65).clamp(0.0, 1.0);
      canvas.drawPath(
        metric.extractPath(0, gone),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = side * 0.05
          ..color = _cord,
      );
      if (metric.getTangentForOffset(gone) case final at? when gone > 0) {
        final needle = Paint()
          ..strokeWidth = side * 0.05
          ..strokeCap = StrokeCap.round
          ..color = mark;
        canvas.drawLine(at.position, at.position + Offset(side * 0.32, -side * 0.42), needle);
      }
    }
    if (selected case final day?) {
      canvas.drawRect(
        _cellAt(places[day], side),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.5, side * 0.07)
          ..color = mark,
      );
    }
  }

  /// A dark border with a row of teeth, «тумар».
  void _frame(Canvas canvas, Size size, double side, Color edge) {
    final rect = Offset.zero & size;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(side * 0.12)), Paint()..color = edge);
    final teeth = Path();
    final deepness = side * _border;
    final tooth = side / 2;
    void row(Offset from, Offset along, Offset inward, int count) {
      for (var i = 0; i < count; i++) {
        final a = from + along * i.toDouble() + inward * 0.9;
        final top = from + along * (i + 0.5) + inward * 0.28;
        teeth.addPolygon([a, top, a + along], true);
      }
    }

    row(Offset(deepness, 0), Offset(tooth, 0), Offset(0, deepness), columns * 2);
    row(Offset(deepness, size.height), Offset(tooth, 0), Offset(0, -deepness), columns * 2);
    row(Offset(0, deepness), Offset(0, tooth), Offset(deepness, 0), rows * 2);
    row(Offset(size.width, deepness), Offset(0, tooth), Offset(-deepness, 0), rows * 2);
    canvas.drawPath(teeth, Paint()..color = _cord);
  }

  /// A light cord hides every seam, held by small stitches.
  void _seams(Canvas canvas, double side) {
    final cord = Paint()
      ..strokeWidth = math.max(1, side * 0.055)
      ..color = _cord;
    final from = side * _border;
    final right = from + columns * side, bottom = from + rows * side;
    for (var i = 0; i <= columns; i++) {
      canvas.drawLine(Offset(from + i * side, from), Offset(from + i * side, bottom), cord);
    }
    for (var i = 0; i <= rows; i++) {
      canvas.drawLine(Offset(from, from + i * side), Offset(right, from + i * side), cord);
    }
    if (side < _smallSide) return;
    final stitch = Paint()
      ..strokeWidth = 0.8
      ..color = _stitch.withValues(alpha: 0.5);
    final step = side / 6;
    for (var i = 0; i <= columns; i++) {
      for (var y = from + step / 2; y < bottom; y += step) {
        canvas.drawLine(Offset(from + i * side - 1, y - 1.2), Offset(from + i * side + 1, y + 1.2), stitch);
      }
    }
    for (var i = 0; i <= rows; i++) {
      for (var x = from + step / 2; x < right; x += step) {
        canvas.drawLine(Offset(x - 1.2, from + i * side - 1), Offset(x + 1.2, from + i * side + 1), stitch);
      }
    }
  }

  /// Horns are not seen on smaller pieces.
  static const double _smallSide = 22;

  void _bare(Canvas canvas, Rect cell) {
    canvas.drawRect(cell, Paint()..color = bare);
    final side = cell.width;
    final line = Paint()
      ..strokeWidth = 1
      ..color = chalk;
    canvas.drawPath(
      _rhombus(cell.center, side * 0.2),
      line..style = PaintingStyle.stroke,
    );
  }

  void _plain(Canvas canvas, Rect cell, Color edge) {
    canvas.drawRect(cell, Paint()..color = edge);
    final side = cell.width;
    canvas.drawPath(_rhombus(cell.center, side * 0.36), Paint()..color = _cord);
    canvas.drawPath(_rhombus(cell.center, side * 0.24), Paint()..color = edge);
    canvas.drawPath(_rhombus(cell.center, side * 0.12), Paint()..color = _cord);
  }

  static Path _rhombus(Offset c, double r) => Path()
    ..addPolygon([c + Offset(0, -r), c + Offset(r, 0), c + Offset(0, r), c + Offset(-r, 0)], true);

  void _piece(Canvas canvas, Rect cell, RugPiece piece) {
    final [first, ...rest] = piece.categories.isEmpty ? const [''] : piece.categories;
    paintCell(
      canvas,
      cell,
      size: piece.size,
      ground: first.isEmpty ? undyed : colorOf(first),
      thread: first.isEmpty ? _stitch : deep(colorOf(rest.firstOrNull ?? first)),
    );
  }

  /// One piece; [size] 0 is a day without spending.
  static void paintCell(Canvas canvas, Rect cell, {required int size, required Color ground, required Color thread}) {
    final side = cell.width;
    canvas.drawRect(cell, Paint()..color = ground);
    if (size == 0) {
      final cross = Paint()
        ..strokeWidth = math.max(1, side * 0.045)
        ..strokeCap = StrokeCap.round
        ..color = _stitch.withValues(alpha: 0.55);
      final r = side * 0.1;
      canvas
        ..drawLine(cell.center + Offset(-r, -r), cell.center + Offset(r, r), cross)
        ..drawLine(cell.center + Offset(r, -r), cell.center + Offset(-r, r), cross);
      return;
    }
    final center = cell.center;
    final fill = Paint()..color = thread;
    if (side < _smallSide) {
      canvas.drawPath(_rhombus(center, side * const [0.0, 0.2, 0.31, 0.44][size]), fill);
      return;
    }
    if (size == 1) {
      canvas
        ..drawPath(_rhombus(center, side * 0.25), fill)
        ..drawPath(_rhombus(center, side * 0.11), Paint()..color = ground);
      return;
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = side * (size == 2 ? 0.07 : 0.055)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = thread;
    final horn = size == 2 ? _horn(side * 0.4, side * 0.4) : _horn(side * 0.44, side * 0.245);
    for (var turn = 0; turn < 4; turn += size == 2 ? 2 : 1) {
      for (final mirror in const [-1.0, 1.0]) {
        canvas
          ..save()
          ..translate(center.dx, center.dy)
          ..rotate(turn * math.pi / 2)
          ..scale(mirror, 1)
          ..drawPath(horn, line)
          ..restore();
      }
    }
    if (size == 3) canvas.drawPath(_rhombus(center, side * 0.12), fill);
  }

  /// From the middle of the piece up, then outwards.
  static Path _horn(double h, double halfWidth) {
    final center = Offset(halfWidth * 0.55, -h * 0.68);
    final radius = math.min(halfWidth * 0.43, h * 0.32);
    return spiralPath(
      center: center,
      radius: radius,
      from: Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(0, -h * 0.4, center.dx - radius, center.dy),
    );
  }

  @override
  bool shouldRepaint(ShyrdakPainter old) =>
      old.rug != rug || old.selected != selected || old.sewing != sewing || old.bare != bare || old.mark != mark;
}
