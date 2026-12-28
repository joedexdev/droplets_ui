import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/cohesion_painter_probe.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(380, 340);
const _origin = Offset(24, 30);
const _layers = [
  DropletSearchLayer(
    value: 'apps',
    label: 'Apps',
    icon: Icon(Icons.apps),
    items: [DropletSearchItem(value: 'notes', label: 'Notes')],
  ),
  DropletSearchLayer(
    value: 'files',
    label: 'Files',
    icon: Icon(Icons.folder),
    items: [DropletSearchItem(value: 'file', label: 'Friday notes')],
  ),
  DropletSearchLayer(
    value: 'people',
    label: 'People',
    icon: Icon(Icons.people),
    items: [DropletSearchItem(value: 'person', label: 'Noah')],
  ),
  DropletSearchLayer(
    value: 'actions',
    label: 'Actions',
    icon: Icon(Icons.bolt),
    items: [DropletSearchItem(value: 'action', label: 'New note')],
  ),
];
const _material = DropletMaterial(
  tint: Colors.transparent,
  optics: DropletOptics(
    refraction: 1.6,
    dispersion: 0,
    magnify: 0,
    thickness: 20.16,
    light: 0,
  ),
);

Finder get _lens => find.byType(DropletCohesionSurface);
DropletCohesionSurface _surface(WidgetTester tester) =>
    tester.widget<DropletCohesionSurface>(_lens);
bool _actualShader() =>
    _lens.evaluate().length == 1 &&
    find
        .descendant(
          of: _lens,
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && isActualCohesionPainter(w.painter),
          ),
        )
        .evaluate()
        .isNotEmpty;

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String reason,
) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 700; i++) {
    expect(tester.takeException(), isNull);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail(reason);
}

class _GridPainter extends CustomPainter {
  const _GridPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFE6E6E6), BlendMode.src);
    for (var x = 0; x < size.width; x += 8) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), 0, 4, size.height),
        Paint()
          ..color = x % 16 == 0
              ? const Color(0xFF163A85)
              : const Color(0xFFE48A2A),
      );
    }
    for (var y = 0; y < size.height; y += 10) {
      canvas.drawRect(
        Rect.fromLTWH(0, y.toDouble(), size.width, 2),
        Paint()..color = const Color(0xFF14765F),
      );
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => false;
}

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey stage) async =>
    (await tester.runAsync<Uint8List>(() async {
      final boundary =
          stage.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

void _mapped(DropletCohesionSurface lens) {
  final source = lens.source;
  final sx = source.image.width / _size.width,
      sy = source.image.height / _size.height;
  expect(source.isValid, isTrue);
  expect(source.region.left, closeTo(_origin.dx * sx, .05));
  expect(source.region.top, closeTo(_origin.dy * sy, .05));
  expect(source.region.width, closeTo(lens.outputSize.width * sx, .05));
  expect(source.region.height, closeTo(lens.outputSize.height * sy, .05));
  expect(source.image.width * source.image.height, lessThanOrEqualTo(520000));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'scene-backed Search uses one warped bud field and retained native editor',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(600, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.runAsync<void>(
        () => DropletCohesionSurface.precache(_material),
      );
      final editor = TextEditingController(),
          focus = FocusNode(),
          stage = GlobalKey();
      const meltDelay = Duration(milliseconds: 91);
      final meltFrames = <({Duration elapsed, double height, bool shader})>[];
      Stopwatch? queryClock;
      var observeMelt = false;

      // Live integration-test pumps include a real wait, vsync and rendering.
      // Observe the frame that actually draws, not the requested pump duration.
      void observeMeltFrame(Duration _) {
        if (!observeMelt || queryClock == null) return;
        final elapsed = queryClock!.elapsed;
        if (elapsed >= meltDelay) return;
        tester.binding.addPostFrameCallback((_) {
          if (!observeMelt) return;
          // Read the mounted element directly: this callback runs during
          // pump's guarded scope, so WidgetTester.widget is not legal here.
          final elements = _lens.evaluate().toList(growable: false);
          final surface = elements.length == 1
              ? elements.single.widget as DropletCohesionSurface
              : null;
          meltFrames.add((
            elapsed: elapsed,
            height: surface?.outputSize.height ?? double.nan,
            shader: _actualShader(),
          ));
        });
        tester.binding.scheduleFrameCallback(observeMeltFrame);
      }

      // Register before mounting the control. This clocks the real edit
      // slightly BEFORE its own query listener starts the 91ms timeout.
      // Consequently a frame classified as predeadline cannot be late
      // merely because observing the control took additional time.
      void observeQuery() {
        if (observeMelt && queryClock == null && editor.text == 'n') {
          queryClock = Stopwatch()..start();
          tester.binding.scheduleFrameCallback(observeMeltFrame);
        }
      }

      editor.addListener(observeQuery);
      Widget host({DropletMaterial material = _material, double scale = 1}) =>
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: RepaintBoundary(
                  key: stage,
                  child: SizedBox.fromSize(
                    size: _size,
                    child: DropletScene(
                      maxPixels: 520000,
                      background: const CustomPaint(
                        painter: _GridPainter(),
                        child: SizedBox.expand(),
                      ),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 24, top: 30),
                          child: Transform.scale(
                            scale: scale,
                            alignment: Alignment.topLeft,
                            child: SizedBox(
                              width: 320,
                              child: DropletSearchBar.layered(
                                layers: _layers,
                                controller: editor,
                                focusNode: focus,
                                layersAfter: Duration.zero,
                                maxResultsHeight: 200,
                                limit: 3,
                                material: material,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
      ui.Image? witness;
      try {
        await tester.pumpWidget(host());
        await _until(
          tester,
          _actualShader,
          'actual shared cohesion shader required',
        );
        final first = _surface(tester);
        _mapped(first);
        expect(first.geometry.shapes.length, 1);
        final atlas = first.source.image;
        final retained = atlas.clone();
        witness = retained;
        final handles = retained.debugGetOpenHandleStackTraces()?.length;
        final field = find.byKey(
          const ValueKey('liquid-layered-search-editor'),
        );
        final identity = tester.element(field);
        focus.requestFocus();
        await tester.pump();
        await _until(
          tester,
          () =>
              _actualShader() &&
              _surface(tester).geometry.shapes.length > 1 &&
              _surface(tester).geometry.smoothness > 0,
          'actual shared smooth-min neck during budding',
        );
        expect(identical(_surface(tester).source.image, atlas), isTrue);
        await _until(
          tester,
          () =>
              _actualShader() &&
              _surface(tester).geometry.shapes.length == 4 &&
              _surface(tester).geometry.shapes.first.bounds.width == 152 &&
              _surface(tester).geometry.smoothness == 0,
          'settled three-droplet geometry',
        );
        final settled = _surface(tester);
        _mapped(settled);
        expect(identical(settled.source.image, atlas), isTrue);
        expect(tester.element(field), same(identity));
        if (handles != null) {
          expect(retained.debugGetOpenHandleStackTraces()?.length, handles);
        }
        final bent = await _pixels(tester, stage);

        // Same actual scene, geometry, foreground and source. Only refraction
        // changes, so a clipped/tinted-only path cannot pass the pixel gate.
        await tester.pumpWidget(
          host(
            material: _material.copyWith(
              optics: _material.optics.copyWith(refraction: 0),
            ),
          ),
        );
        await _until(
          tester,
          () =>
              _actualShader() &&
              _surface(tester).material.optics.refraction == 0,
          'zero-bend control shader',
        );
        final flat = await _pixels(tester, stage);
        var changed = 0;
        for (var y = 4; y < 44; y++) {
          for (var x = 156; x < 320; x++) {
            final local = Offset(x + .5, y + .5);
            if (settled.geometry.distanceTo(local) > -2) continue;
            final i =
                ((y + _origin.dy.toInt()) * _size.width.toInt() +
                    x +
                    _origin.dx.toInt()) *
                4;
            var delta = 0;
            for (var c = 0; c < 3; c++) {
              delta += (bent[i + c] - flat[i + c]).abs();
            }
            if (delta > 30) changed++;
          }
        }
        expect(
          changed,
          greaterThan(30),
          reason:
              'real refraction must move scene stripes inside droplet pixels',
        );

        await tester.pumpWidget(host());
        await tester.pump();
        expect(_surface(tester).geometry.shapes.length, 4);
        expect(_surface(tester).outputSize.height, closeTo(48, .1));
        observeMelt = true;
        await tester.enterText(field, 'n');
        await tester.pump();
        // Keep sampling actual predeadline frames until growth. The
        // deterministic widget test separately checks the exact 90/91ms
        // boundary; a native run must still witness at least one real
        // predeadline shader frame, never silently skip this gate.
        await _until(
          tester,
          () =>
              _actualShader() &&
              _surface(tester).outputSize.height > 120 &&
              _surface(tester).geometry.shapes.length == 1,
          'query melts droplets and grows real optical body',
        );
        observeMelt = false;
        expect(queryClock, isNotNull);
        debugPrint('SEARCH_MELT_NATIVE frames: $meltFrames');
        expect(
          meltFrames,
          isNotEmpty,
          reason: 'No rendered pre-91ms frame observed; native timing evidence missing',
        );
        for (final frame in meltFrames) {
          expect(frame.elapsed, lessThan(meltDelay));
          expect(frame.shader, isTrue);
          expect(
            frame.height,
            closeTo(48, .1),
            reason: 'height before the actual 91ms deadline: ${frame.elapsed}',
          );
        }
        final grown = _surface(tester);
        _mapped(grown);
        expect(identical(grown.source.image, atlas), isTrue);
        expect(tester.element(field), same(identity));
        expect(editor.text, 'n');

        // Translation-only scene sampler must not pretend scaled geometry
        // can use the same rectangular coordinates.
        await tester.pumpWidget(host(scale: .9));
        await _until(
          tester,
          () => _lens.evaluate().isEmpty,
          'scaled ancestor must fall back',
        );
        expect(tester.element(field), same(identity));
        await tester.pumpWidget(host());
        await _until(tester, _actualShader, 'translation mapping must recover');
        _mapped(_surface(tester));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        if (handles != null) {
          expect(retained.debugGetOpenHandleStackTraces()?.length, 1);
        }
      } finally {
        observeMelt = false;
        editor.removeListener(observeQuery);
        await tester.pumpWidget(const SizedBox.shrink());
        witness?.dispose();
        editor.dispose();
        focus.dispose();
      }
    },
  );
  testWidgets('wide Search fourth droplet samples the same retained source', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final stage = GlobalKey();
    final editor = TextEditingController();
    final focus = FocusNode();
    Widget host(DropletMaterial material) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: stage,
            child: SizedBox.fromSize(
              size: _size,
              child: DropletScene(
                maxPixels: 520000,
                background: const CustomPaint(
                  painter: _GridPainter(),
                  child: SizedBox.expand(),
                ),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 24, top: 30),
                    child: SizedBox(
                      width: 352,
                      child: DropletSearchBar.layered(
                        layers: _layers,
                        controller: editor,
                        focusNode: focus,
                        layersAfter: Duration.zero,
                        maxResultsHeight: 200,
                        material: material,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(host(_material));
      await _until(tester, _actualShader, 'wide Search must use real shader');
      final atlas = _surface(tester).source.image;
      focus.requestFocus();
      await tester.pump();
      await _until(
        tester,
        () =>
            _actualShader() &&
            _surface(tester).geometry.shapes.length == 5 &&
            _surface(tester).geometry.shapes.first.bounds.width == 128 &&
            _surface(tester).geometry.smoothness == 0,
        'all four droplets must settle in one shared optical field',
      );
      final settled = _surface(tester);
      _mapped(settled);
      expect(settled.source.image, same(atlas));
      final fourth = settled.geometry.shapes.last;
      expect(fourth.bounds, const Rect.fromLTWH(304, 0, 48, 48));
      final bent = await _pixels(tester, stage);
      await tester.pumpWidget(
        host(
          _material.copyWith(optics: _material.optics.copyWith(refraction: 0)),
        ),
      );
      await _until(
        tester,
        () =>
            _actualShader() && _surface(tester).material.optics.refraction == 0,
        'fourth droplet zero-bend counterfactual',
      );
      expect(_surface(tester).source.image, same(atlas));
      final flat = await _pixels(tester, stage);
      var changed = 0, exterior = 0;
      for (var y = 0; y < 48; y++) {
        for (var x = 296; x < 352; x++) {
          final p = Offset(x + .5, y + .5);
          final i = ((y + 30) * _size.width.toInt() + x + 24) * 4;
          final delta =
              (bent[i] - flat[i]).abs() +
              (bent[i + 1] - flat[i + 1]).abs() +
              (bent[i + 2] - flat[i + 2]).abs();
          if (fourth.distanceTo(p) < -2 && delta > 30) changed++;
          if (settled.geometry.distanceTo(p) > 2 && delta > exterior) {
            exterior = delta;
          }
        }
      }
      expect(
        changed,
        greaterThan(30),
        reason: 'the fifth shape must really refract scene stripes',
      );
      expect(exterior, 0);
      debugPrint('SEARCH_FOURTH_DROPLET changed=$changed exterior=$exterior');
      final button = find.byKey(
        const ValueKey(('liquid-search-droplet', 'actions')),
      );
      expect(button, findsOneWidget);
      await tester.tap(button);
      await _until(
        tester,
        () => find.text('New note').evaluate().isNotEmpty,
        'fourth droplet selects its real search layer',
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      editor.dispose();
      focus.dispose();
    }
  });
}
