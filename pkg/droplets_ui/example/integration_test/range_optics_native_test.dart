import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_reference_track.dart';
import 'package:material_ui/material_ui.dart';

const _stageSize = Size(420, 180);
const _width = 320.0;
const _values = DropletRangeValues(.25, .75);
const _active = Color(0xFF3291FF);
const _inactive = Color(0xFFC6C5C9);
const _matte = Color(0xFFDEDFE2);

Future<Uint8List> _rgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey stage) async =>
    (await tester.runAsync(() async {
      final boundary =
          stage.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        expect(image.width, _stageSize.width);
        expect(image.height, _stageSize.height);
        return await _rgba(image);
      } finally {
        image.dispose();
      }
    }))!;

Future<void> _until(
  WidgetTester tester,
  bool Function() ready,
  String reason,
) async {
  final clock = Stopwatch()..start();
  for (var i = 0; i < 600; i++) {
    expect(tester.takeException(), isNull);
    if (ready()) return;
    if (clock.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail(reason);
}

Finder _lens(String name) => find.descendant(
  of: find.byKey(ValueKey('range-lens-$name')),
  matching: find.byType(DropletSurface),
);
Finder _painter(String name) => find.descendant(
  of: _lens(name),
  matching: find.byWidgetPredicate(
    (w) =>
        w is CustomPaint &&
        w.painter.runtimeType.toString() == '_ExplicitPainter',
  ),
);
ReferenceRangeGlass _glass(WidgetTester tester) =>
    tester.widget<ReferenceRangeGlass>(find.byType(ReferenceRangeGlass));

void _sample(
  DropletImageSource source,
  Uint8List pixels,
  Rect lens,
  Offset p,
  Color expected,
) {
  final sx = source.region.width / lens.width;
  final sy = source.region.height / lens.height;
  final x = (source.region.left + (p.dx - lens.left) * sx).floor();
  final y = (source.region.top + (p.dy - lens.top) * sy).floor();
  expect(x, inInclusiveRange(0, source.image.width - 1));
  expect(y, inInclusiveRange(0, source.image.height - 1));
  final i = (y * source.image.width + x) * 4;
  final argb = expected.toARGB32();
  expect(pixels.sublist(i, i + 4), [
    (argb >> 16) & 255,
    (argb >> 8) & 255,
    argb & 255,
    255,
  ]);
}

({int changed, int exterior, double mae}) _compare(
  Uint8List bent,
  Uint8List flat,
  Rect bounds,
  double radius,
) {
  final inner = RRect.fromRectAndRadius(
    bounds.deflate(2),
    Radius.circular(math.max(0, radius - 2)),
  );
  var changed = 0, exterior = 0, count = 0, sum = 0;
  final width = _stageSize.width.toInt();
  for (var y = 0; y < _stageSize.height; y++) {
    for (var x = 0; x < width; x++) {
      final p = Offset(x + .5, y + .5);
      final i = (y * width + x) * 4;
      for (var c = 0; c < 3; c++) {
        final delta = (bent[i + c] - flat[i + c]).abs();
        if (inner.contains(p)) {
          count++;
          sum += delta;
          if (delta > 4) changed++;
        } else if (!bounds.inflate(2).contains(p)) {
          exterior = math.max(exterior, delta);
        }
      }
    }
  }
  expect(count, greaterThan(100));
  return (changed: changed, exterior: exterior, mae: sum / count);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final direction in TextDirection.values) {
    testWidgets(
      'both native range thumbs refract the same retained interval ($direction)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(640, 640);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final stage = GlobalKey();
        final requests = <DropletRangeValues>[];
        Widget host({
          DropletMaterial? material,
          DropletRangeValues values = _values,
          DropletMotion motion = DropletMotion.none,
        }) => MaterialApp(
          theme: ThemeData.light(),
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: stage,
                child: ColoredBox(
                  color: _matte,
                  child: SizedBox.fromSize(
                    size: _stageSize,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 49.375,
                          right: _stageSize.width - _width - 49.375,
                          top: 63.625,
                          child: Directionality(
                            textDirection: direction,
                            child: DropletRangeSlider(
                              values: values,
                              onChanged: requests.add,
                              motion: motion,
                              material: material,
                              activeColor: _active,
                              inactiveColor: _inactive,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        ui.Image? originalImage;
        Rect? firstRegion;
        TestGesture? gesture;
        try {
          await tester.pumpWidget(host());
          await tester.pumpAndSettle();
          final initial = _glass(tester);
          expect(initial.track.interval.width, greaterThan(80));
          expect(initial.start.press, 0);
          expect(initial.end.press, 0);

          for (final name in ['start', 'end']) {
            final selected = name == 'start';
            final center = selected ? initial.track.start : initial.track.end;
            final origin = tester.getTopLeft(find.byType(ReferenceRangeGlass));
            gesture = await tester.startGesture(origin + center);
            final sign = direction == TextDirection.ltr ? 1.0 : -1.0;
            await gesture.moveBy(Offset((selected ? 1 : -1) * sign * 25, 0));
            await _until(
              tester,
              () => _painter(name).evaluate().length == 1,
              'Selected native thumb must use actual explicit shader ($name)',
            );
            await tester.pumpAndSettle();
            final glass = _glass(tester);
            final active = selected ? glass.start : glass.end;
            final passive = selected ? glass.end : glass.start;
            expect(active.press, 1);
            expect(passive.press, 0);
            expect(glass.startOnTop, selected);
            expect(glass.track, initial.track);
            expect(
              tester
                  .widget<DropletRangeSlider>(find.byType(DropletRangeSlider))
                  .values,
              _values,
            );
            expect(requests, isNotEmpty);
            expect(_lens(selected ? 'end' : 'start'), findsNothing);
            final surface = tester.widget<DropletSurface>(_lens(name));
            final source = surface.source!;
            expect(surface.renderer, DropletRenderMode.explicit);
            expect(source.isValid, isTrue);
            expect(
              source.image.width * source.image.height,
              lessThanOrEqualTo(262144),
            );
            expect(surface.material!.optics.refraction, greaterThan(0));
            if (originalImage == null) {
              originalImage = source.image;
              firstRegion = source.region;
            } else {
              expect(
                source.image,
                same(originalImage),
                reason: 'Both independent lenses reuse one unchanged retained interval texture',
              );
              expect(source.region, isNot(firstRegion));
            }

            final raw = (await tester.runAsync(() => _rgba(source.image)))!;
            final rect = glass.track.rect, interval = glass.track.interval;
            _sample(
              source,
              raw,
              active.rect,
              Offset((rect.left + interval.left) / 2, rect.center.dy),
              _inactive,
            );
            _sample(source, raw, active.rect, interval.center, _active);
            _sample(
              source,
              raw,
              active.rect,
              Offset((rect.right + interval.right) / 2, rect.center.dy),
              _inactive,
            );
            _sample(
              source,
              raw,
              active.rect,
              Offset(interval.center.dx, rect.top - 10),
              _matte,
            );

            final bounds = tester
                .getRect(_lens(name))
                .shift(-tester.getTopLeft(find.byKey(stage)));
            final bent = await _capture(tester, stage);
            final noBend = surface.material!.copyWith(
              optics: surface.material!.optics.copyWith(
                refraction: 0,
                dispersion: 0,
              ),
            );
            await tester.pumpWidget(host(material: noBend));
            await _until(
              tester,
              () => _painter(name).evaluate().length == 1,
              'Counterfactual must retain native explicit shader',
            );
            await tester.pumpAndSettle();
            final next = tester.widget<DropletSurface>(_lens(name)).source!;
            expect(next.image, same(source.image));
            expect(next.region, source.region);
            expect(_glass(tester).track, initial.track);
            final flat = await _capture(tester, stage);
            final delta = _compare(bent, flat, bounds, active.radius);
            debugPrint('RANGE_OPTICS $direction $name $delta');
            expect(delta.changed, greaterThan(30));
            expect(delta.mae, greaterThan(.25));
            expect(delta.exterior, lessThanOrEqualTo(1));
            await gesture.cancel();
            gesture = null;
            await tester.pumpAndSettle();
            await tester.pumpWidget(host());
            await tester.pumpAndSettle();
            expect(_glass(tester).start.press, 0);
            expect(_glass(tester).end.press, 0);
            expect(find.byType(DropletSurface), findsNothing);
          }

          // Start in the fully clear state, then retarget to the other
          // native thumb while the outgoing press spring is still closing.
          // Both simultaneously active samplers must share the SAME image.
          final origin = tester.getTopLeft(find.byType(ReferenceRangeGlass));
          final sign = direction == TextDirection.ltr ? 1.0 : -1.0;
          gesture = await tester.startGesture(origin + initial.track.start);
          await gesture.moveBy(Offset(sign * 25, 0));
          await _until(
            tester,
            () => _painter('start').evaluate().length == 1,
            'Outgoing clear lens before handoff',
          );
          const slowHandoff = DropletMotion(
            press: DropletSpringSpec(omega: 4, zeta: 1),
          );
          await tester.pumpWidget(host(motion: slowHandoff));
          await gesture.cancel();
          gesture = null;
          await tester.pump();
          gesture = await tester.startGesture(origin + initial.track.end);
          await gesture.moveBy(Offset(-sign * 25, 0));
          await _until(
            tester,
            () =>
                _painter('start').evaluate().length == 1 &&
                _painter('end').evaluate().length == 1,
            'Both actual optical lenses must coexist during native handoff',
          );
          final startSource = tester
              .widget<DropletSurface>(_lens('start'))
              .source!;
          final endSource = tester.widget<DropletSurface>(_lens('end')).source!;
          expect(startSource.image, same(endSource.image));
          expect(startSource.image, same(originalImage));
          expect(startSource.region, isNot(endSource.region));
          expect(_glass(tester).startOnTop, isFalse);
          expect(_glass(tester).track, initial.track);
          await gesture.cancel();
          gesture = null;
          await tester.pumpWidget(host());
          await tester.pumpAndSettle();

          // Accepted interval changes invalidate the actual texture; stale
          // sampling cannot continue just because a new thumb is selected.
          final oldImage = originalImage!.clone();
          try {
            await tester.pumpWidget(
              host(values: const DropletRangeValues(.35, .65)),
            );
            await tester.pumpAndSettle();
            final accepted = _glass(tester);
            expect(
              accepted.track.interval.width,
              lessThan(initial.track.interval.width),
            );
            gesture = await tester.startGesture(
              tester.getTopLeft(find.byType(ReferenceRangeGlass)) +
                  accepted.track.start,
            );
            await gesture.moveBy(
              Offset(direction == TextDirection.ltr ? 25 : -25, 0),
            );
            await _until(
              tester,
              () => _painter('start').evaluate().length == 1,
              'Updated interval shader',
            );
            final next = tester.widget<DropletSurface>(_lens('start')).source!;
            expect(next.image, isNot(same(originalImage)));
            final raw = (await tester.runAsync(() => _rgba(next.image)))!;
            final updated = _glass(tester);
            _sample(
              next,
              raw,
              updated.start.rect,
              updated.track.interval.center,
              _active,
            );
          } finally {
            oldImage.dispose();
          }
          expect(tester.takeException(), isNull);
        } finally {
          await gesture?.cancel();
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  }
}
