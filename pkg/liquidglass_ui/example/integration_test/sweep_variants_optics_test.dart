import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_page_optics.dart'
    show PageWaveSample;
import 'package:liquidglass_ui/src/foundation/liquid_sweep_decorations.dart';
import 'package:liquidglass_ui_example/catalog_choice.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/sweep_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/sweep_options_demo.dart';
import 'package:flutter/widgets.dart';

final _waveFinder = find.byType(LiquidSweepSurface);
LiquidSweepSurface _wave(WidgetTester tester) =>
    tester.widget<LiquidSweepSurface>(_waveFinder);

LiquidGatherSurface? _gather(WidgetTester tester) {
  final finder = find.byType(LiquidGatherSurface);
  return finder.evaluate().isEmpty
      ? null
      : tester.widget<LiquidGatherSurface>(finder);
}

bool _painter(String name) => find
    .byWidgetPredicate(
      (w) => w is CustomPaint && w.painter.runtimeType.toString() == name,
    )
    .evaluate()
    .isNotEmpty;

bool _status(String value) =>
    find.text(value).evaluate().isNotEmpty ||
    find
        .byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.liveRegion == true &&
              w.properties.label == value,
        )
        .evaluate()
        .isNotEmpty;

void _noError(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  expect(find.byType(LiquidSweepTransition), findsNothing);
  expect(find.textContaining('Optics unavailable'), findsNothing);
}

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String description,
) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 900; i++) {
    _noError(tester);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 30)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail('Missing actual optical frame: $description');
}

class _Pixels {
  const _Pixels(this.width, this.height, this.bytes);
  final int width, height;
  final Uint8List bytes;

  static Future<_Pixels> read(ui.Image image) async {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return _Pixels(
      image.width,
      image.height,
      Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  }

  double tap(PagePoint uv, int channel) {
    final x = (uv.x * width - .5).clamp(0.0, width - 1.0);
    final y = (uv.y * height - .5).clamp(0.0, height - 1.0);
    final x0 = x.floor(), y0 = y.floor(), fx = x - x0, fy = y - y0;
    final x1 = math.min(x0 + 1, width - 1), y1 = math.min(y0 + 1, height - 1);
    double at(int a, int b) => bytes[(b * width + a) * 4 + channel].toDouble();
    return (at(x0, y0) * (1 - fx) + at(x1, y0) * fx) * (1 - fy) +
        (at(x0, y1) * (1 - fx) + at(x1, y1) * fx) * fy;
  }

  int changed(_Pixels other, {Rect? excluding, _Pixels? also}) {
    expect((width, height), (other.width, other.height));
    if (also != null) expect((width, height), (also.width, also.height));
    bool differs(int i, _Pixels pixels) {
      var delta = 0;
      for (var c = 0; c < 3; c++) {
        delta += (bytes[i + c] - pixels.bytes[i + c]).abs();
      }
      return delta > 15;
    }

    var count = 0;
    for (var y = 8; y < height - 8; y++) {
      for (var x = 8; x < width - 8; x++) {
        if (excluding?.contains(Offset(x + .5, y + .5)) ?? false) continue;
        final i = (y * width + x) * 4;
        if (differs(i, other) && (also == null || differs(i, also))) count++;
      }
    }
    return count;
  }
}

class _Host {
  final boundary = GlobalKey();

  Widget tree(Widget demo, {bool reduced = false}) => WidgetsApp(
    color: const Color(0xffececee),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: DefaultTextStyle(
      style: const TextStyle(color: Color(0xff171717), fontSize: 14),
      child: MediaQuery(
        data: MediaQueryData(
          devicePixelRatio: 1,
          size: const Size(500, 850),
          disableAnimations: reduced,
        ),
        child: SingleChildScrollView(
          child: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(width: 320, child: demo),
            ),
          ),
        ),
      ),
    ),
  );

  Future<_Pixels> capture(WidgetTester tester) async {
    final root =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final render = tester.renderObject<RenderBox>(_waveFinder);
    final origin = render.localToGlobal(Offset.zero, ancestor: root);
    final size = render.size;
    return (await tester.runAsync<_Pixels>(() async {
      final image = await root.toImage(pixelRatio: 1);
      try {
        final shot = await _Pixels.read(image);
        final w = size.width.round(), h = size.height.round();
        final x = origin.dx.round(), y = origin.dy.round();
        expect(x + w, lessThanOrEqualTo(shot.width));
        expect(y + h, lessThanOrEqualTo(shot.height));
        final cropped = Uint8List(w * h * 4);
        for (var row = 0; row < h; row++) {
          final start = ((row + y) * shot.width + x) * 4;
          cropped.setRange(row * w * 4, (row + 1) * w * 4, shot.bytes, start);
        }
        return _Pixels(w, h, cropped);
      } finally {
        image.dispose();
      }
    }))!;
  }
}

Future<_Pixels> _snapshot(WidgetTester tester, ui.Image image) async {
  final lease = image.clone();
  try {
    return (await tester.runAsync(() => _Pixels.read(lease)))!;
  } finally {
    lease.dispose();
  }
}

class _PaletteSide {
  const _PaletteSide(this.sharp, this.near, this.far);
  final _Pixels sharp, near, far;
  static Future<_PaletteSide> read(
    WidgetTester tester,
    PageSweepImageSet set,
  ) async => _PaletteSide(
    await _snapshot(tester, set.sharp),
    await _snapshot(tester, set.near),
    await _snapshot(tester, set.far),
  );

  List<double> lens(PageWaveField field, PageWaveSample s) {
    final src = PageOpticalSource(
      identity: this,
      logicalWidth: field.width,
      logicalHeight: field.height,
      pixelWidth: sharp.width,
      pixelHeight: sharp.height,
    );
    double tap(double t, int c) {
      final uv = field.sampleUv(src, (
        x: s.source.x + s.split.x * t,
        y: s.source.y + s.split.y * t,
      ));
      final a = sharp.tap(uv, c), b = near.tap(uv, c), d = far.tap(uv, c);
      return (a * (1 - s.nearMix) + b * s.nearMix) * (1 - s.farMix) +
          d * s.farMix;
    }

    const spectrum = [
      [.571, 0.0, 0.0],
      [.343, .206, 0.0],
      [.086, .588, .086],
      [0.0, .206, .343],
      [0.0, 0.0, .571],
    ];
    final splitSq =
        (s.split.x * s.split.x + s.split.y * s.split.y) /
        (field.scale * field.scale);
    return [
      for (var c = 0; c < 3; c++)
        if (splitSq < .0625)
          tap(0, c)
        else
          [for (var i = 0; i < 5; i++) tap(i / 2 - 1, c) * spectrum[i][c]]
              .fold(0.0, (a, b) => a + b),
    ];
  }
}

/// Compare actual rendered options-demo pixels to the spatial CPU oracle and
/// actual retained page copies, not merely the widget's palette properties.
/// Only fully owned neutral-source interior pixels are used; the live kept
/// control, antialiased outer clip, and particle coverage are separate gates
/// in sweep_decorations_native_test.dart.
Future<void> _verifySpatialOptions(
  WidgetTester tester,
  _Host host,
  LiquidSweepSurface wave,
) async {
  final front = wave.field.at(wave.elapsed!);
  final field = wave.field, lease = wave.textures!;
  final during = await host.capture(tester);
  final old = await _PaletteSide.read(tester, lease.oldPage!);
  final next = await _PaletteSide.read(tester, lease.newPage);
  final two = !front.hasCleared;
  final stage = tester.getRect(_waveFinder);
  final kept = tester
      .getRect(find.byKey(const ValueKey('optical-page-trigger')))
      .shift(-stage.topLeft)
      .inflate(12);
  // The live editor is only built once. Its edited swatch must actually
  // enter BOTH captured pages, not just vanish when the optical surface runs.
  final swatch =
      tester.getCenter(
        find.byWidgetPredicate(
          (w) => w is LiquidTooltip && w.label == 'Colour 1: #ab1234',
        ),
      ) -
      stage.topLeft;
  for (final source in [old.sharp, next.sharp]) {
    final rgb = [
      for (var channel = 0; channel < 3; channel++)
        source.tap((
          x: swatch.dx / field.width,
          y: swatch.dy / field.height,
        ), channel),
    ];
    expect(
      rgb[0] - rgb[1],
      greaterThan(70),
      reason: 'edited red swatch was retained in the real page source',
    );
    expect(rgb[0] - rgb[2], greaterThan(50));
  }
  final palette = SweepPalette.fromColors(wave.palette);
  final decor = SweepDecorationFrame(field, front);
  final dots = SweepParticles(field).at(front).toList();
  final witnesses = <({List<double> expected, List<int> actual})>[];
  final errors = <double>[];
  for (var y = 24; y < during.height - 24; y += 3) {
    for (var x = 24; x < during.width - 24; x += 3) {
      final p = (x: x + .5, y: y + .5);
      if (kept.contains(Offset(p.x, p.y))) continue;
      if (dots.any(
        (d) =>
            (d.x - p.x) * (d.x - p.x) + (d.y - p.y) * (d.y - p.y) <
            math.pow(d.size / 2 + 1, 2),
      )) {
        continue;
      }
      final sample = decor.sample(p, palette);
      if (sample.band < .22 || sample.rim + sample.hair > .03) continue;
      final optical = field.sample(
        p,
        front,
        twoSources: two,
        release: 60 + field.swell + 12,
      );
      if (optical.ownership < .999) continue;
      final newRgb = next.lens(field, optical);
      final oldRgb = two ? old.lens(field, optical) : newRgb;
      final source = [
        for (var c = 0; c < 3; c++)
          newRgb[c] * (1 - optical.oldCover) + oldRgb[c] * optical.oldCover,
      ];
      if (source.reduce(math.max) - source.reduce(math.min) > 6) continue;
      final rgb = [sample.rgb.r, sample.rgb.g, sample.rgb.b];
      final expected = [
        for (var c = 0; c < 3; c++)
          source[c] * (1 - sample.alpha) + rgb[c] * 255 * sample.alpha,
      ];
      final i = (y * during.width + x) * 4;
      final actual = during.bytes.sublist(i, i + 3);
      for (var c = 0; c < 3; c++) {
        errors.add((actual[c] - expected[c]).abs());
      }
      witnesses.add((expected: expected, actual: actual));
    }
  }
  debugPrint(
    'SWEEP_OPTIONS phase=${wave.elapsed} witnesses=${witnesses.length} size=${during.width}x${during.height}',
  );
  expect(
    witnesses.length,
    greaterThan(24),
    reason: 'actual spatially colored interior witnesses',
  );
  errors.sort();
  expect(
    errors[(errors.length * .95).floor()],
    lessThanOrEqualTo(8),
    reason: 'actual options shader matches spatial palette',
  );
  double distance(List<num> a, List<num> b) =>
      (a[0] - b[0]).abs().toDouble() +
      (a[1] - b[1]).abs() +
      (a[2] - b[2]).abs();
  final first = witnesses.first;
  final other = witnesses.reduce(
    (a, b) =>
        distance(first.expected, a.expected) >
            distance(first.expected, b.expected)
        ? a
        : b,
  );
  expect(distance(first.expected, other.expected), greaterThan(30));
  expect(
    distance(first.actual, other.actual),
    greaterThan(25),
    reason: 'different colors coexist at the same actual wave time',
  );
}

Future<void> _prepare(WidgetTester tester) async {
  await tester.runAsync<void>(LiquidGatherSurface.precache);
  await tester.runAsync<void>(LiquidSweepSurface.precache);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(500, 850);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _waitGather(WidgetTester tester) => _until(
  tester,
  () =>
      (_gather(tester)?.frame?.gather ?? 0) > .2 && _painter('_GatherPainter'),
  'nonzero Gather with its actual shader',
);

Future<void> _waitWave(WidgetTester tester) => _until(tester, () {
  final wave = _wave(tester);
  return _status('Sweeping · live destination') &&
      wave.elapsed != null &&
      wave.elapsed! >= const Duration(milliseconds: 160) &&
      wave.field.at(wave.elapsed!).energy > 0 &&
      wave.textures != null &&
      _painter('_SweepPainter');
}, 'actual two-source wave with nonzero energy');

void _expectIdle(WidgetTester tester) {
  expect(_gather(tester), isNull);
  expect(_wave(tester).textures, isNull);
  expect(_wave(tester).elapsed, isNull);
  _noError(tester);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'payment variant gathers and sweeps real grid pages, keeps action identity and resets',
    (tester) async {
      await _prepare(tester);
      final host = _Host();
      const demo = SweepBasicDemo();
      try {
        await tester.pumpWidget(host.tree(demo));
        await tester.pumpAndSettle();
        _expectIdle(tester);
        final route = ModalRoute.of(
          tester.element(find.byType(SweepBasicDemo)),
        );
        final action = find.byType(LiquidActionButton);
        final identity = tester.element(action);
        final stage = tester.getRect(_waveFinder);
        final control = tester.getRect(action).shift(-stage.topLeft);
        expect(_wave(tester).field.from, PageWaveFrom.center);
        final before = await host.capture(tester);

        await tester.tap(find.text('Pay now'));
        await tester.pump();
        expect(find.text('Paying'), findsOneWidget);
        expect(tester.widget<LiquidActionButton>(action).onPressed, isNull);
        await _waitGather(tester);
        final gather = _gather(tester)!;
        expect(gather.source.isValid, isTrue);
        final under = _wave(tester).field.under!;
        expect(under.left, closeTo(control.left, .01));
        expect(under.top, closeTo(control.top, .01));
        expect(under.width, closeTo(control.width, .01));
        expect(under.height, closeTo(control.height, .01));
        expect(gather.field.keep, isNull);
        expect(gather.field.origin, (
          x: control.center.dx,
          y: control.center.dy,
        ));
        expect(tester.element(action), same(identity));
        final oldGather = await _snapshot(tester, gather.source.image);
        // The actual capture omits only the kept live button.
        final exclusion = control.inflate(12);
        expect(oldGather.changed(before, excluding: exclusion), lessThan(500));

        await _waitWave(tester);
        final wave = _wave(tester);
        final lease = wave.textures!;
        expect(lease.disposed, isFalse);
        expect(lease.trackedPixels, lessThanOrEqualTo(3000000));
        expect(lease.oldPage, isNotNull);
        expect(tester.element(action), same(identity));
        final during = await host.capture(tester);
        final oldPage = await _snapshot(tester, lease.oldPage!.sharp);
        final newPage = await _snapshot(tester, lease.newPage.sharp);
        expect(
          oldPage.changed(newPage, excluding: exclusion),
          greaterThan(100),
        );
        expect(
          during.changed(oldPage, excluding: exclusion, also: newPage),
          greaterThan(20),
          reason: 'native wave must produce pixels unlike either grid page',
        );
        await _until(
          tester,
          () => _status('Sweep complete'),
          'successful payment sweep',
        );
        _expectIdle(tester);
        expect(lease.disposed, isTrue);
        expect(tester.element(action), same(identity));
        expect(find.text('Back to the order').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Back to the order').hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Pay now'), findsOneWidget);
        expect(tester.element(action), same(identity));
        expect(
          ModalRoute.of(tester.element(find.byType(SweepBasicDemo))),
          same(route),
        );

        await tester.pumpWidget(host.tree(demo, reduced: true));
        await tester.pump();
        await tester.tap(find.text('Pay now'));
        await tester.pump(const Duration(milliseconds: 300));
        _expectIdle(tester); // no optical lease even during reduced-motion work
        expect(find.text('Paying'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 310));
        await tester.pumpAndSettle();
        _expectIdle(tester);
        expect(_status('Motion reduced · page changed directly'), isTrue);
        expect(find.text('Back to the order').hitTestable(), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'options variant uses all directions and edited palette on real wave; preserves local input',
    (tester) async {
      final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
      final previousPolicy = binding.framePolicy;
      final previousDilation = timeDilation;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      await _prepare(tester);
      final host = _Host();
      const demo = SweepOptionsDemo();
      try {
        await tester.pumpWidget(host.tree(demo));
        await tester.pumpAndSettle();
        _expectIdle(tester);
        final route = ModalRoute.of(
          tester.element(find.byType(SweepOptionsDemo)),
        );
        for (final (name, from) in const [
          ('Top', PageWaveFrom.top),
          ('Bottom', PageWaveFrom.bottom),
          ('Right', PageWaveFrom.right),
          ('Button', PageWaveFrom.center),
          ('Left', PageWaveFrom.left),
        ]) {
          final directionChoice = find.byKey(
            ValueKey('sweep-direction-${from.name}'),
          );
          expect(
            find.descendant(of: directionChoice, matching: find.text(name)),
            findsOneWidget,
          );
          await tester.ensureVisible(directionChoice);
          await tester.pumpAndSettle();
          expect(directionChoice.hitTestable(), findsOneWidget);
          await tester.tap(directionChoice);
          await tester.pumpAndSettle();
          final field = _wave(tester).field;
          expect(field.from, from);
          final expected = switch (from) {
            PageWaveFrom.top => (x: field.width / 2, y: 0.0),
            PageWaveFrom.bottom => (x: field.width / 2, y: field.height),
            PageWaveFrom.left => (x: 0.0, y: field.height / 2),
            PageWaveFrom.right => (x: field.width, y: field.height / 2),
            PageWaveFrom.center => (x: field.width / 2, y: field.height / 2),
          };
          expect(field.origin, expected);
          expect(field.under == null, from != PageWaveFrom.center);
        }

        await tester.tap(find.text('Kit'));
        await tester.pumpAndSettle();
        expect(_wave(tester).usesReferencePalette, isTrue);
        expect(_wave(tester).palette, isNull);
        await tester.tap(find.text('Green'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byWidgetPredicate(
            (w) => w is LiquidTooltip && w.label == 'Colour 1: #0d4d1e',
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), 'ab1234');
        await tester.tap(find.text('Apply'));
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) => w is LiquidTooltip && w.label == 'Colour 1: #ab1234',
          ),
          findsOneWidget,
        );
        const edited = [
          Color(0xFFAB1234),
          Color(0xFF3FAE2A),
          Color(0xFF86D44A),
          Color(0xFFE4F5DC),
        ];
        expect(_wave(tester).usesReferencePalette, isTrue);
        expect(_wave(tester).palette, edited);
        expect(
          ModalRoute.of(tester.element(find.byType(SweepOptionsDemo))),
          same(route),
        );

        await tester.tap(find.text('Play'));
        await tester.pump();
        await _waitGather(tester);
        expect(_gather(tester)!.field.origin.x, 0);
        final leftChip = find.byKey(const ValueKey('sweep-direction-left'));
        expect(tester.widget<CatalogChoice>(leftChip).onSelected, isNull);
        await _waitWave(tester);
        // A broad lower bound of 320ms admitted materially different crest
        // positions (333ms versus 366ms) on the live native scheduler. Use
        // the previously verified developed phase, with controlled sampling
        // resolution, not a witness-count-dependent search or lower threshold.
        timeDilation = 8;
        await tester.pump();
        await _until(
          tester,
          () => _wave(tester).elapsed! >= const Duration(milliseconds: 365),
          'developed spatial palette crest at 365ms',
        );
        final wave = _wave(tester);
        expect(wave.elapsed!, lessThan(const Duration(milliseconds: 380)));
        expect(wave.field.from, PageWaveFrom.left);
        expect(wave.usesReferencePalette, isTrue);
        expect(wave.palette, edited);
        final lease = wave.textures!;
        await _verifySpatialOptions(tester, host, wave);
        expect(
          _wave(tester).elapsed,
          wave.elapsed,
          reason: 'pixel capture and oracle must observe the same phase',
        );
        timeDilation = previousDilation;
        await tester.pump(const Duration(milliseconds: 100));
        expect(_wave(tester).palette, edited);
        await _until(
          tester,
          () => _status('Sweep complete'),
          'options wave completion',
        );
        _expectIdle(tester);
        expect(lease.disposed, isTrue);
        expect(tester.widget<CatalogChoice>(leftChip).onSelected, isNotNull);
        expect(find.text('Play it back'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is LiquidTooltip && w.label == 'Colour 1: #ab1234',
          ),
          findsOneWidget,
        );

        await tester.pumpWidget(host.tree(demo, reduced: true));
        await tester.pump();
        await tester.tap(find.text('Play it back'));
        await tester.pump(const Duration(milliseconds: 310));
        await tester.pumpAndSettle();
        _expectIdle(tester);
        expect(find.text('Play'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is LiquidTooltip && w.label == 'Colour 1: #ab1234',
          ),
          findsOneWidget,
        );
        expect(
          ModalRoute.of(tester.element(find.byType(SweepOptionsDemo))),
          same(route),
        );
      } finally {
        timeDilation = previousDilation;
        binding.framePolicy = previousPolicy;
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
