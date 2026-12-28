import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x >= y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

class _Backdrop extends CustomPainter {
  const _Backdrop(this.mode);

  final int mode;

  @override
  void paint(Canvas canvas, Size size) {
    if (mode < 2) {
      canvas.drawColor(mode == 0 ? Colors.white : Colors.black, BlendMode.src);
      return;
    }
    // Alternating light, dark and saturated cells behind both ink and focus.
    const colors = [Colors.white, Colors.black, Colors.red, Colors.blue];
    final paint = Paint();
    for (var y = 0; y < size.height; y += 6) {
      for (var x = 0; x < size.width; x += 6) {
        paint.color = colors[((x ~/ 6) + (y ~/ 6)) % colors.length];
        canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 6, 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Backdrop oldDelegate) => mode != oldDelegate.mode;
}

Widget _host({
  required Brightness brightness,
  required Widget child,
  bool highContrast = true,
}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(highContrast: highContrast),
    child: DropletBrightness(
      brightness: Theme.of(context).brightness,
      child: child!,
    ),
  ),
  home: Scaffold(body: Center(child: child)),
);

Color _paintedBacker(WidgetTester tester) {
  final box = tester.widget<DecoratedBox>(
    find
        .descendant(
          of: find.byType(DropletSurface),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  return (box.decoration as ShapeDecoration).color!;
}

Future<List<Color>> _pixels(
  WidgetTester tester,
  GlobalKey boundaryKey,
  List<Offset> points,
) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final result = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final ByteData bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return points.map((point) {
        final i = (point.dy.floor() * image.width + point.dx.floor()) * 4;
        return Color.fromARGB(
          bytes.getUint8(i + 3),
          bytes.getUint8(i),
          bytes.getUint8(i + 1),
          bytes.getUint8(i + 2),
        );
      }).toList();
    } finally {
      image.dispose();
    }
  });
  return result!;
}

void main() {
  for (final brightness in Brightness.values) {
    for (var mode = 0; mode < 3; mode++) {
      testWidgets('idle text and keyboard focus: $brightness backdrop $mode', (
        tester,
      ) async {
        final boundaryKey = GlobalKey();
        final focus = FocusNode();
        addTearDown(focus.dispose);
        var presses = 0;
        await tester.pumpWidget(
          _host(
            brightness: brightness,
            child: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox(
                width: 260,
                height: 100,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(painter: _Backdrop(mode)),
                    Center(
                      child: DropletTextButton(
                        onPressed: () => presses++,
                        focusNode: focus,
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final text = find.text('Save');
        final native = find.byType(DropletActionTarget);
        final ink = DefaultTextStyle.of(tester.element(text)).style.color!;
        final backer = _paintedBacker(tester);
        expect(backer.a, 1);
        expect(_contrast(ink, backer), greaterThanOrEqualTo(4.5));
        expect(find.byType(BackdropFilter), findsNothing);

        final origin = tester.getTopLeft(find.byKey(boundaryKey));
        final rect = tester.getRect(native).shift(-origin);
        final bodyPoint = Offset(rect.left + 10, rect.center.dy);
        final borderPoints = List.generate(
          5,
          (i) => Offset(rect.left + i + .5, rect.center.dy),
        );
        final idle = await _pixels(tester, boundaryKey, [
          bodyPoint,
          ...borderPoints,
        ]);
        expect(idle.first, backer);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        final style = tester.widget<DropletActionTarget>(native).style;
        final side = style.side!.resolve({WidgetState.focused})!;
        expect(side.width, greaterThanOrEqualTo(2));
        expect(_contrast(side.color, backer), greaterThanOrEqualTo(3));
        final focused = await _pixels(tester, boundaryKey, [
          bodyPoint,
          ...borderPoints,
        ]);
        expect(focused.first, backer);
        // Ignore any antialiased or outside-edge pixels. Witness a pixel
        // which was opaque backer and became the actual contrasting ink.
        expect(
          List.generate(
            borderPoints.length,
            (i) => idle[i + 1] == backer && focused[i + 1] == ink,
          ),
          contains(true),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(presses, 1);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('default variants and disabled/custom tint pair real ink', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      for (final button in <Widget>[
        DropletButton(onPressed: () {}, child: const Text('Label')),
        DropletFilledButton(onPressed: () {}, child: const Text('Label')),
        DropletOutlinedButton(onPressed: () {}, child: const Text('Label')),
        const DropletFilledButton(onPressed: null, child: Text('Label')),
        DropletButton(
          material: const DropletMaterial.solid(Color(0xFF777777)),
          onPressed: () {},
          child: const Text('Label'),
        ),
        DropletIconButton(onPressed: () {}, icon: const Icon(Icons.add)),
      ]) {
        await tester.pumpWidget(_host(brightness: brightness, child: button));
        await tester.pumpAndSettle();
        final icon = find.byIcon(Icons.add);
        final ink = icon.evaluate().isEmpty
            ? DefaultTextStyle.of(tester.element(find.text('Label')))
                  .style
                  .color!
            : IconTheme.of(tester.element(icon)).color!;
        final backer = _paintedBacker(tester);
        expect(backer.a, 1);
        expect(ink.a, 1);
        expect(_contrast(ink, backer), greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets('explicit button paints remain authoritative', (tester) async {
    const side = BorderSide(color: Colors.yellow, width: 4);
    const style = DropletButtonStyle(
      foregroundColor: WidgetStatePropertyAll(Colors.purple),
      iconColor: WidgetStatePropertyAll(Colors.orange),
      backgroundColor: WidgetStatePropertyAll(Colors.green),
      overlayColor: WidgetStatePropertyAll(Colors.blue),
      side: WidgetStatePropertyAll(side),
    );
    await tester.pumpWidget(
      _host(
        brightness: Brightness.light,
        child: DropletTextButton(
          onPressed: () {},
          material: const DropletMaterial.solid(Colors.red),
          style: style,
          child: const Text('Custom'),
        ),
      ),
    );
    final native = tester
        .widget<DropletActionTarget>(find.byType(DropletActionTarget))
        .style;
    const focused = {WidgetState.focused};
    expect(native.foregroundColor!.resolve(focused), Colors.purple);
    expect(native.iconColor!.resolve(focused), Colors.orange);
    expect(native.backgroundColor!.resolve(focused), Colors.green);
    expect(native.overlayColor!.resolve(focused), Colors.blue);
    expect(native.side!.resolve(focused), side);
    expect(_paintedBacker(tester).toARGB32(), Colors.red.toARGB32());
  });

  testWidgets('transparent passive surface follows contrast mode only', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      for (final highContrast in [false, true]) {
        await tester.pumpWidget(
          _host(
            brightness: brightness,
            highContrast: highContrast,
            child: const DropletSurface(
              material: DropletMaterial.solid(Colors.transparent),
              child: SizedBox(width: 48, height: 48),
            ),
          ),
        );
        // MaterialApp animates ThemeData across brightness changes. Observe
        // the settled actual theme, not the preceding theme's first frame.
        await tester.pumpAndSettle();
        expect(
          _paintedBacker(tester),
          !highContrast
              ? Colors.transparent
              : brightness == Brightness.dark
              ? Colors.black
              : Colors.white,
        );
      }
    }
  });

  testWidgets('normal idle text button remains transparent', (tester) async {
    await tester.pumpWidget(
      _host(
        brightness: Brightness.light,
        highContrast: false,
        child: DropletTextButton(onPressed: () {}, child: const Text('Save')),
      ),
    );
    expect(_paintedBacker(tester), Colors.transparent);
  });
}
