import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/controls/liquid_checkbox_cap.dart';
import 'package:material_ui/material_ui.dart';

class _AdversarialBackdrop extends CustomPainter {
  const _AdversarialBackdrop(this.mode);

  final int mode;

  @override
  void paint(Canvas canvas, Size size) {
    if (mode < 2) {
      canvas.drawColor(mode == 0 ? Colors.white : Colors.black, BlendMode.src);
      return;
    }
    const colors = [Colors.white, Colors.black, Colors.red, Colors.blue];
    for (var y = 0; y < size.height; y += 4) {
      for (var x = 0; x < size.width; x += 4) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 4, 4),
          Paint()..color = colors[(x ~/ 4 + y ~/ 4) % colors.length],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_AdversarialBackdrop oldDelegate) =>
      mode != oldDelegate.mode;
}

double _ratio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x >= y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

Future<List<Color>> _pixels(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      // 120x80 fixture, box centered at (60,40), sampled away from
      // rounded corners. Offsets 8, 10, 15 lie in fill, outline, focus.
      return [0, 8, 10, 15, 2].map((dx) {
        final i = (40 * image.width + 60 + dx) * 4;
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
  }))!;
}

void main() {
  for (final brightness in Brightness.values) {
    for (var mode = 0; mode < 3; mode++) {
      testWidgets('opaque checkbox and focus: $brightness backdrop $mode', (
        tester,
      ) async {
        final boundary = GlobalKey();
        final focus = FocusNode();
        final semantics = tester.ensureSemantics();
        final changes = <bool?>[];
        const label = 'تحديد الكل';
        final neutral = brightness == Brightness.light
            ? Colors.white
            : Colors.black;
        Widget host(bool? value, {bool enabled = true, bool contrast = true}) =>
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: Scaffold(
                body: Center(
                  child: Builder(
                    builder: (context) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        highContrast: contrast,
                        platformBrightness: brightness,
                        textScaler: TextScaler.linear([1.0, 1.5, 2.0][mode]),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: RepaintBoundary(
                          key: boundary,
                          child: SizedBox(
                            width: 120,
                            height: 80,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CustomPaint(
                                  painter: _AdversarialBackdrop(mode),
                                ),
                                Center(
                                  child: LiquidCheckbox(
                                    value: value,
                                    tristate: true,
                                    onChanged: enabled ? changes.add : null,
                                    focusNode: focus,
                                    semanticLabel: label,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
        ReferenceCheckboxCap cap() => tester.widget<ReferenceCheckboxCap>(
          find.byType(ReferenceCheckboxCap),
        );
        final native = find.byType(LiquidCheckbox);
        try {
          await tester.pumpWidget(host(false));
          await tester.pumpAndSettle();
          expect(native, findsOneWidget);
          expect(find.bySemanticsLabel(label), findsOneWidget);
          expect(tester.getSize(native), const Size.square(48));
          expect(cap().frame.direction, TextDirection.rtl);
          expect(find.byType(LiquidSurface), findsNothing);
          final unchecked = await _pixels(tester, boundary);
          expect(unchecked[0], neutral);
          expect(_ratio(unchecked[2], unchecked[0]), greaterThanOrEqualTo(3));
          expect(unchecked[3], neutral);

          focus.requestFocus();
          await tester.pumpAndSettle();
          expect(focus.hasFocus, isTrue);
          expect(cap().focused, isTrue);
          final focused = await _pixels(tester, boundary);
          expect(_ratio(focused[3], neutral), greaterThanOrEqualTo(3));
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
          await tester.pump();
          expect(changes, [true]);
          expect(cap().frame.fill, 0, reason: 'Caller still owns the state');

          await tester.pumpWidget(host(true));
          expect(cap().frame.fill, 1);
          expect(cap().frame.mixed, 0);
          expect(focus.hasFocus, isTrue);
          await tester.pumpAndSettle();
          final selected = await _pixels(tester, boundary);
          expect(selected.last, cap().frame.mark);
          expect(selected[1], cap().frame.accent);
          expect(_ratio(selected.last, selected[1]), greaterThanOrEqualTo(3));
          expect(_ratio(selected[1], neutral), greaterThanOrEqualTo(3));
          await tester.tap(native);
          expect(changes, [true, null]);
          await tester.pumpWidget(host(null));
          expect(cap().frame.mixed, 1);
          await tester.pumpAndSettle();
          final mixed = await _pixels(tester, boundary);
          expect(mixed[0], cap().frame.mark);
          expect(mixed[1], cap().frame.accent);
          expect(_ratio(mixed[0], mixed[1]), greaterThanOrEqualTo(3));

          await tester.pumpWidget(host(null, enabled: false));
          await tester.pumpAndSettle();
          final disabled = await _pixels(tester, boundary);
          expect(disabled[0], cap().frame.mark);
          expect(disabled[1], cap().frame.accent);
          expect(_ratio(disabled[0], disabled[1]), greaterThanOrEqualTo(3));
          expect(disabled[1], isNot(mixed[1]));
          final node = tester.getSemantics(find.bySemanticsLabel(label));
          expect(
            node.getSemanticsData().flagsCollection.isEnabled,
            ui.Tristate.isFalse,
          );
          expect(
            node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
            isFalse,
          );
          await tester.tap(native);
          expect(changes, [true, null]);

          await tester.pumpWidget(host(false, contrast: false));
          await tester.pumpAndSettle();
          expect(cap().frame.well.a, lessThan(1));
          expect(cap().frame.mark, Colors.white);
        } finally {
          semantics.dispose();
          await tester.pumpWidget(const SizedBox.shrink());
          focus.dispose();
        }
      });
    }
  }

  testWidgets(
    'explicit checkbox colors and side are retained in contrast mode',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(highContrast: true),
                child: Center(
                  child: LiquidCheckbox(
                    value: false,
                    onChanged: (_) {},
                    fillColor: const WidgetStatePropertyAll(Colors.yellow),
                    checkColor: Colors.red,
                    side: const BorderSide(color: Colors.green, width: 1),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final cap = tester.widget<ReferenceCheckboxCap>(
        find.byType(ReferenceCheckboxCap),
      );
      expect(cap.frame.well, Colors.yellow);
      expect(cap.frame.accent, Colors.yellow);
      expect(cap.frame.mark, Colors.red);
      expect(cap.frame.side, const BorderSide(color: Colors.green, width: 1));
    },
  );
}
