// Draws the icons of the app that can be chosen in the settings and writes them
// for Android, for the iPhone and for the settings themselves:
//
//     flutter test tool/app_icons.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:finance_management/widgets/capybara.dart';
import 'package:finance_management/widgets/som_coin.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _honey = Color(0xFFF0B04A);
const _res = 'android/app/src/main/res';

/// The ground colours are repeated in res/values/colors.xml.
const _grounds = {
  'capybara': Color(0xFF0E2429),
  'kalpak': Color(0xFF7FC3CF),
  'tunduk': Color(0xFFB4362B),
  'coin': Color(0xFF1F5F49),
};

/// Every drawing is 108 wide, the way Android wants it: only the middle 72 are
/// seen, and of them only the round 66 for sure.
Widget _drawing(String name) => switch (name) {
  'capybara' => const _Placed(width: 120 * 0.46, left: 25.94, top: 30.08, child: Capybara(size: 120)),
  'kalpak' => const _Placed(
    width: 120 * 0.78,
    left: -13,
    top: 31,
    child: Capybara(size: 120, mandarinHeight: null, clothes: {CapybaraItem.kalpak}),
  ),
  'coin' => const _Placed(width: 50, left: 29, top: 29, child: SomCoinFace(size: 120)),
  _ => const CustomPaint(size: Size.square(108), painter: _Tunduk()),
};

class _Placed extends StatelessWidget {
  final double width, left, top;
  final Widget child;

  const _Placed({required this.width, required this.left, required this.top, required this.child});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 108,
    child: Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          child: SizedBox.square(dimension: width, child: FittedBox(child: child)),
        ),
      ],
    ),
  );
}

/// The ring of a yurt with its crossed poles inside and the roof poles around.
class _Tunduk extends CustomPainter {
  const _Tunduk();

  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(54, 54);
    const ring = 19.0;
    final line = Paint()
      ..color = _honey
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 20; i++) {
      final angle = i / 20 * 2 * math.pi;
      final way = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(center + way * 25.5, center + way * 31, line..strokeWidth = 3.6);
    }
    canvas
      ..save()
      ..clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: ring)));
    for (final angle in const [math.pi / 4, -math.pi / 4]) {
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..rotate(angle);
      for (final shift in const [-6.5, 0.0, 6.5]) {
        canvas.drawPath(
          Path()
            ..moveTo(-ring, shift * 0.6)
            ..quadraticBezierTo(0, shift * 1.6, ring, shift * 0.6),
          line..strokeWidth = 2.7,
        );
      }
      canvas.restore();
    }
    canvas
      ..restore()
      ..drawCircle(center, ring, line..strokeWidth = 5);
  }

  @override
  bool shouldRepaint(_Tunduk old) => false;
}

/// One colour for the icons that take the colours of the wallpaper: the lighter
/// a part is, the denser.
const _dense = ColorFilter.matrix([
  0, 0, 0, 0, 255, //
  0, 0, 0, 0, 255, //
  0, 0, 0, 0, 255, //
  0.43, 0.86, 0.14, 0, -60,
]);

/// A PNG without transparency, which the App Store does not take.
Uint8List _opaque(ByteData rgba, int side) {
  final raw = BytesBuilder();
  for (var y = 0; y < side; y++) {
    raw.addByte(0);
    for (var x = 0; x < side; x++) {
      final at = (y * side + x) * 4;
      raw
        ..addByte(rgba.getUint8(at))
        ..addByte(rgba.getUint8(at + 1))
        ..addByte(rgba.getUint8(at + 2));
    }
  }
  final table = [
    for (var n = 0; n < 256; n++)
      Iterable<int>.generate(8).fold(n, (c, _) => c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1),
  ];
  Uint8List number(int value) => Uint8List(4)..buffer.asByteData().setUint32(0, value);
  final file = BytesBuilder()..add(const [137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    final crc = body.fold(0xFFFFFFFF, (c, b) => table[(c ^ b) & 0xFF] ^ (c >> 8)) ^ 0xFFFFFFFF;
    file
      ..add(number(data.length))
      ..add(body)
      ..add(number(crc));
  }

  chunk('IHDR', [...number(side), ...number(side), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibCodec(level: 9).encode(raw.takeBytes()));
  chunk('IEND', const []);
  return file.takeBytes();
}

void main() {
  testWidgets('icons', (tester) async {
    tester.view
      ..physicalSize = const Size(1200, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();

    /// Shows [child], 108 wide, at [side] pixels.
    Future<ui.Image> draw(Widget child, int side, {bool isWhole = true}) async {
      // Without the edges that are never seen, a drawing is 72 wide.
      final width = isWhole ? 108.0 : 72.0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox.square(
                dimension: width,
                child: ClipRect(
                  child: OverflowBox(
                    maxWidth: 108,
                    maxHeight: 108,
                    child: SizedBox.square(dimension: 108, child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return boundary.toImage(pixelRatio: side / width);
    }

    void write(String path, List<int> bytes) => File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);

    Future<void> save(String path, ui.Image image) async {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      write(path, bytes!.buffer.asUint8List());
    }

    await tester.runAsync(() async {
      for (final MapEntry(key: name, value: ground) in _grounds.entries) {
        final drawing = _drawing(name);
        final whole = ColoredBox(color: ground, child: drawing);
        await save('assets/icons/$name.png', await draw(whole, 192, isWhole: false));
        // The first one is already drawn, as a vector.
        if (name == 'capybara') continue;
        await save('$_res/drawable-xxxhdpi/ic_${name}_foreground.png', await draw(drawing, 432));
        await save(
          '$_res/drawable-xxxhdpi/ic_${name}_monochrome.png',
          await draw(ColorFiltered(colorFilter: _dense, child: drawing), 432),
        );
        await save(
          '$_res/mipmap-xxxhdpi/ic_launcher_$name.png',
          await draw(ClipRRect(clipper: const _Middle(), child: whole), 192, isWhole: false),
        );
        const side = 1024;
        final big = await draw(whole, side, isWhole: false);
        final title = name[0].toUpperCase() + name.substring(1);
        write(
          'ios/Runner/Assets.xcassets/AppIcon$title.appiconset/Icon.png',
          _opaque((await big.toByteData())!, side),
        );
      }
    });
  });
}

/// Round corners of the part that is seen.
class _Middle extends CustomClipper<RRect> {
  const _Middle();

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    Rect.fromCenter(center: size.center(Offset.zero), width: 72, height: 72),
    const Radius.circular(17),
  );

  @override
  bool shouldReclip(_Middle old) => false;
}
