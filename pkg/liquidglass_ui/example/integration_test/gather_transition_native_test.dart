import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

const _size = Size(320, 240);
final _field = PageGatherField(
  viewportWidth: 320,
  viewportHeight: 240,
  origin: (x: 160, y: 120),
  span: 160,
  keep: (left: 140, top: 100, width: 40, height: 40),
);

Future<ui.Image> _pattern() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xFFCE522B), BlendMode.src);
  for (var x = 8.0; x < _size.width; x += 16) {
    canvas.drawRect(
      Rect.fromLTWH(x, 0, 7, _size.height),
      Paint()..color = const Color(0xFF1F52CD),
    );
  }
  for (var y = 15.0; y < _size.height; y += 30) {
    canvas.drawRect(
      Rect.fromLTWH(0, y, _size.width, 5),
      Paint()..color = const Color(0xFF27B784),
    );
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(320, 240);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

int _changed(Uint8List a, Uint8List b) {
  var count = 0;
  for (var i = 0; i < a.length; i += 4) {
    if ((a[i] - b[i]).abs() > 8 ||
        (a[i + 1] - b[i + 1]).abs() > 8 ||
        (a[i + 2] - b[i + 2]).abs() > 8) {
      count++;
    }
  }
  return count;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'controlled Gather paints reversible real pixels and retains source',
    (tester) async {
      await tester.runAsync(LiquidGatherTransition.precache);
      final image = (await tester.runAsync(_pattern))!;
      final foreground = image.clone();
      final source = LiquidGatherTransitionSource(
        image: LiquidImageSource(image),
        metadata: PageOpticalSource(
          identity: Object(),
          logicalWidth: 320,
          logicalHeight: 240,
          pixelWidth: 320,
          pixelHeight: 240,
        ),
      );
      final animation = AnimationController(
        vsync: tester,
        duration: LiquidGatherTransition.referenceDuration,
      );
      final boundary = GlobalKey(), childKey = GlobalKey();
      var released = false, taps = 0;
      Widget host({bool reduced = false, bool hasSource = true}) =>
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: LiquidTheme(
                data: const LiquidThemeData(),
                child: Center(
                  child: RepaintBoundary(
                    key: boundary,
                    child: LiquidGatherTransition(
                      field: _field,
                      animation: animation,
                      source: hasSource ? source : null,
                      child: GestureDetector(
                        key: childKey,
                        behavior: HitTestBehavior.opaque,
                        onTap: () => taps++,
                        child: RawImage(image: foreground, fit: BoxFit.fill),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
      Future<Uint8List> seek(int ms) async {
        animation.value = ms / 1460;
        await tester.pumpAndSettle();
        return _capture(tester, boundary);
      }

      try {
        await tester.pumpWidget(host());
        await tester.pumpAndSettle();
        expect(tester.getSize(find.byKey(boundary)), _size);
        final element = childKey.currentContext;
        final baseline = await seek(0);
        image.dispose();
        released = true;
        final lean = await seek(360);
        final ripple = await seek(630);
        final returnedLean = await seek(360);
        expect(_changed(baseline, lean), greaterThan(100));
        expect(_changed(baseline, ripple), greaterThan(100));
        expect(_changed(lean, ripple), greaterThan(100));
        expect(listEquals(lean, returnedLean), isTrue);
        expect(listEquals(await seek(1460), baseline), isTrue);
        expect(listEquals(await seek(0), baseline), isTrue);
        await seek(360);
        await tester.tap(find.byKey(childKey));
        expect(taps, 1);
        await tester.pumpWidget(host(reduced: true));
        await tester.pumpAndSettle();
        expect(listEquals(await _capture(tester, boundary), baseline), isTrue);
        await tester.pumpWidget(host(hasSource: false));
        await tester.pumpAndSettle();
        expect(listEquals(await _capture(tester, boundary), baseline), isTrue);
        expect(childKey.currentContext, same(element));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        animation.dispose();
        foreground.dispose();
        if (!released) image.dispose();
      }
    },
  );
}
