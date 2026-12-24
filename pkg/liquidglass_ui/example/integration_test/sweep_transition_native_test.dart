import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

const _size = Size(320, 240);

Future<ui.Image> _pattern(bool old) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(
    old ? const Color(0xFF15734B) : const Color(0xFFCE522B),
    BlendMode.src,
  );
  for (var x = 8.0; x < _size.width; x += 16) {
    canvas.drawRect(
      Rect.fromLTWH(x, 0, 7, _size.height),
      Paint()..color = old ? const Color(0xFFCBA146) : const Color(0xFF1F52CD),
    );
  }
  for (var y = 15.0; y < _size.height; y += 30) {
    canvas.drawRect(
      Rect.fromLTWH(0, y, _size.width, 5),
      Paint()..color = old ? const Color(0xFFBF3150) : const Color(0xFF27B784),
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
    'prepared optical Sweep paints actual pixels and supports rewind',
    (tester) async {
      final field = PageWaveField(
        width: _size.width,
        height: _size.height,
        origin: (x: 0, y: 120),
        from: .left,
      );
      await tester.runAsync(LiquidSweepTransition.precache);
      final old = (await tester.runAsync(() => _pattern(true)))!;
      final next = (await tester.runAsync(() => _pattern(false)))!;
      final lease = (await tester.runAsync(
        () => PageSweepTextures.prepare(
          field: field,
          oldPage: old,
          newPage: next,
          cancellation: PageSweepPreparation(),
        ),
      ))!;
      final animation = AnimationController(
        vsync: tester,
        duration: LiquidSweepTransition.opticalDuration(field),
      );
      final boundary = GlobalKey(), childKey = GlobalKey();
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      var incoming = 0, outgoing = 0;
      Widget host({
        bool reduced = false,
        bool useLease = true,
        bool mismatch = false,
      }) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: mismatch ? 300 : _size.width,
                height: _size.height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => outgoing++,
                      child: RawImage(image: old, fit: BoxFit.fill),
                    ),
                    LiquidSweepTransition.optical(
                      field: field,
                      textures: useLease ? lease : null,
                      animation: animation,
                      child: Focus(
                        focusNode: focus,
                        child: Semantics(
                          label: 'New page',
                          child: GestureDetector(
                            key: childKey,
                            behavior: HitTestBehavior.opaque,
                            onTap: () => incoming++,
                            child: RawImage(image: next, fit: BoxFit.fill),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final sweep = find.byType(LiquidSweepSurface);
      Future<Uint8List> seek(double progress) async {
        animation.value = progress;
        await tester.pumpAndSettle();
        return _capture(tester, boundary);
      }

      try {
        await tester.pumpWidget(host());
        await tester.pumpAndSettle();
        final element = childKey.currentContext;
        expect(tester.getSize(find.byKey(boundary)), _size);
        final baselineOld = await seek(0);
        final baselineNew = await seek(1);
        expect(_changed(baselineOld, baselineNew), greaterThan(1000));
        const progress = .12;
        final during = await seek(progress);
        expect(sweep, findsOneWidget);
        final surface = tester.widget<LiquidSweepSurface>(sweep);
        expect(surface.textures, same(lease));
        expect(surface.elapsed, const Duration(microseconds: 374400));
        expect(field.at(surface.elapsed!).hasCleared, isFalse);
        expect(field.at(surface.elapsed!).energy, greaterThan(0));
        expect(_changed(during, baselineOld), greaterThan(100));
        expect(_changed(during, baselineNew), greaterThan(100));
        // Widget finders can retain a detached debugSemantics node after an
        // endpoint-to-partial rewind. Query the attached semantics tree.
        expect(find.semantics.byLabel('New page').evaluate(), isEmpty);
        expect(focus.canRequestFocus, isFalse);
        await tester.tapAt(tester.getCenter(find.byKey(boundary)));
        expect((incoming, outgoing), (0, 1));
        await seek(.95);
        expect(find.semantics.byLabel('New page').evaluate(), isEmpty);
        expect(focus.canRequestFocus, isFalse);
        expect(
          field
              .at(tester.widget<LiquidSweepSurface>(sweep).elapsed!)
              .hasCleared,
          isTrue,
        );
        final rewound = await seek(progress);
        expect(find.semantics.byLabel('New page').evaluate(), isEmpty);
        expect(
          listEquals(rewound, during),
          isTrue,
          reason: 'old source is restored from live lease after clear',
        );
        expect(listEquals(await seek(0), baselineOld), isTrue);
        expect(find.semantics.byLabel('New page').evaluate(), isEmpty);
        expect(listEquals(await seek(1), baselineNew), isTrue);
        expect(find.semantics.byLabel('New page').evaluate(), hasLength(1));
        expect(focus.canRequestFocus, isTrue);
        await tester.tapAt(tester.getCenter(find.byKey(boundary)));
        expect((incoming, outgoing), (1, 1));

        await seek(progress);
        await tester.pumpWidget(host(useLease: false));
        await tester.pumpAndSettle();
        expect(sweep, findsNothing);
        final fallback = await _capture(tester, boundary);
        expect(
          _changed(during, fallback),
          greaterThan(100),
          reason: 'real optical path is not the band fallback',
        );
        await tester.pumpWidget(host(mismatch: true));
        await tester.pumpAndSettle();
        expect(sweep, findsNothing);
        await tester.pumpWidget(host(reduced: true));
        await tester.pumpAndSettle();
        expect(sweep, findsNothing);
        expect(
          listEquals(await _capture(tester, boundary), baselineNew),
          isTrue,
        );
        expect(animation.value, progress);
        expect(childKey.currentContext, same(element));
        expect(lease.disposed, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
        expect(lease.disposed, isFalse);
        expect(lease.newPage.sharp.width, 320);
        animation.value = .2;
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        lease.dispose();
        old.dispose();
        next.dispose();
        animation.dispose();
        focus.dispose();
        semantics.dispose();
      }
    },
  );
}
