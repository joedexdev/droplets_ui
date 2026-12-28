import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_demos/optical_page_demo.dart';
import 'package:material_ui/material_ui.dart';

const _startLabel = 'Sweep to next page';
const _gatherLabel = 'Gather & release';
const _waiting = 'Gathering · preparing the next page';
const _sweeping = 'Sweeping · live destination';
const _complete = 'Sweep complete';

class _Harness {
  final boundary = GlobalKey();

  Widget tree({
    PageWaveFrom from = PageWaveFrom.right,
    bool gather = true,
    bool sweep = true,
    bool reduced = false,
    double width = 320,
    double ratio = 1,
  }) => MaterialApp(
    home: Material(
      child: MediaQuery(
        data: MediaQueryData(
          devicePixelRatio: ratio,
          disableAnimations: reduced,
        ),
        child: DropletTheme(
          data: const DropletThemeData(),
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: boundary,
              child: OpticalPageDemo(
                from: from,
                gather: gather,
                sweep: sweep,
                compact: true,
                width: width,
                height: 180,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// Read the actual composite, including overlays, not a page's source
  /// boundary or a screenshot of the changing controls/status.
  Future<_Pixels> capture(WidgetTester tester) async {
    final output =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final page = tester.renderObject<RenderBox>(
      find.byType(DropletSweepSurface),
    );
    final origin = page.localToGlobal(Offset.zero, ancestor: output);
    final size = page.size;
    final ratio = MediaQuery.devicePixelRatioOf(
      tester.element(find.byType(DropletSweepSurface)),
    );
    return (await tester.runAsync<_Pixels>(() async {
      final image = await output.toImage(pixelRatio: ratio);
      try {
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        final raw = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final w = (size.width * ratio).round(),
            h = (size.height * ratio).round();
        final x = (origin.dx * ratio).round(), y = (origin.dy * ratio).round();
        expect(x, greaterThanOrEqualTo(0));
        expect(y, greaterThanOrEqualTo(0));
        expect(x + w, lessThanOrEqualTo(image.width));
        expect(y + h, lessThanOrEqualTo(image.height));
        final cropped = Uint8List(w * h * 4);
        for (var row = 0; row < h; row++) {
          final start = ((row + y) * image.width + x) * 4;
          cropped.setRange(row * w * 4, (row + 1) * w * 4, raw, start);
        }
        return _Pixels(w, h, cropped);
      } finally {
        image.dispose();
      }
    }))!;
  }
}

class _Pixels {
  const _Pixels(this.width, this.height, this.rgba);
  final int width, height;
  final Uint8List rgba;

  /// Count interior pixels with a material RGB change. Ignore the rounded
  /// clip edge and bookmark button/header, where hover/focus can differ.
  /// A direct old/new page swap cannot satisfy [differentFromBoth].
  int changed(_Pixels other, {_Pixels? differentFromBoth}) {
    expect((width, height), (other.width, other.height));
    if (differentFromBoth != null) {
      expect(
        (width, height),
        (differentFromBoth.width, differentFromBoth.height),
      );
    }
    var count = 0;
    bool differs(int i, _Pixels b) {
      var delta = 0;
      for (var c = 0; c < 3; c++) {
        delta += (rgba[i + c] - b.rgba[i + c]).abs();
      }
      return delta > 15;
    }

    final scale = width / 320;
    final edge = (12 * scale).round();
    for (var y = (54 * scale).round(); y < height - edge; y++) {
      for (var x = edge; x < width - edge; x++) {
        final i = (y * width + x) * 4;
        if (differs(i, other) &&
            (differentFromBoth == null || differs(i, differentFromBoth))) {
          count++;
        }
      }
    }
    return count;
  }
}

/// Read the actual retained snapshot, independently of the overlay, at its
/// native capture ratio. Avoid nearest-neighbor resampling artifacts.
Future<_Pixels> _snapshot(WidgetTester tester, ui.Image source) async {
  final retained = source.clone();
  try {
    return (await tester.runAsync<_Pixels>(() async {
      final data = (await retained.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      return _Pixels(
        retained.width,
        retained.height,
        Uint8List.fromList(bytes),
      );
    }))!;
  } finally {
    retained.dispose();
  }
}

DropletSweepSurface _wave(WidgetTester tester) =>
    tester.widget<DropletSweepSurface>(find.byType(DropletSweepSurface));

DropletGatherSurface? _gather(WidgetTester tester) {
  final finder = find.byType(DropletGatherSurface);
  return finder.evaluate().isEmpty
      ? null
      : tester.widget<DropletGatherSurface>(finder);
}

bool _ready(WidgetTester tester, [String label = _startLabel]) =>
    tester
        .widget<DropletButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(DropletButton),
          ),
        )
        .onPressed !=
    null;

bool _status(String value) => find.text(value).evaluate().isNotEmpty;

void _noError(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  expect(
    find.textContaining('Optics unavailable'),
    findsNothing,
    reason: 'Direct fallback is not successful optical playback.',
  );
}

/// Wait for the real native async capture/prepare work and advance the caller
/// ticker in small steps. pumpAndSettle would skip the optical witness frames.
/// A wall-clock and iteration bound prevent hanging if capture never settles.
Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String description,
) async {
  final watch = Stopwatch()..start();
  for (var frame = 0; frame < 900; frame++) {
    _noError(tester);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 30)) break;
    await tester.pump(const Duration(milliseconds: 16));
    // Yield to native image decoding/raster completion without advancing
    // the test clock by a long duration.
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  _noError(tester);
  fail('Timed out waiting for $description.');
}

Future<void> _start(WidgetTester tester, [String label = _startLabel]) async {
  expect(_ready(tester, label), isTrue);
  await tester.tap(find.text(label));
  await tester.pump();
  expect(_ready(tester, label), isFalse);
}

Finder _bookmark(IconData icon) =>
    find.widgetWithIcon(IconButton, icon).hitTestable();

void _expectIdle(WidgetTester tester, [String label = _startLabel]) {
  expect(_ready(tester, label), isTrue);
  expect(_gather(tester), isNull);
  expect(_wave(tester).textures, isNull);
  expect(_wave(tester).elapsed, isNull);
  expect(find.text('Skip effect'), findsNothing);
  _noError(tester);
}

Future<void> _waitWave(WidgetTester tester) => _until(tester, () {
  final wave = _wave(tester);
  return _status(_sweeping) &&
      wave.elapsed != null &&
      wave.elapsed! >= const Duration(milliseconds: 120);
}, 'a live optical wave with nonzero elapsed time');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'combined radial Gather and Sweep render actual pixels and preserve pages',
    (tester) async {
      await tester.runAsync<void>(DropletGatherSurface.precache);
      await tester.runAsync<void>(DropletSweepSurface.precache);
      final host = _Harness();
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(host.tree(from: .center, ratio: 1.5));
        await tester.pumpAndSettle();
        _expectIdle(tester);
        expect(_bookmark(Icons.bookmark_border), findsOneWidget);
        await tester.tap(_bookmark(Icons.bookmark_border));
        await tester.pumpAndSettle();
        expect(_bookmark(Icons.bookmark), findsOneWidget);
        final coast = tester.element(find.text('Northern coast'));
        final desert = tester.element(find.text('Desert dusk'));
        final before = await host.capture(tester);

        await _start(tester);
        await _until(
          tester,
          () =>
              _status(_waiting) && (_gather(tester)?.frame?.gather ?? 0) > .35,
          'nonzero Gather while preparing the next page',
        );
        expect(_bookmark(Icons.bookmark), findsNothing);
        expect(_bookmark(Icons.bookmark_border), findsNothing);
        final gather = _gather(tester)!;
        expect(gather.source.image.width, 480);
        expect(gather.source.image.height, 270);
        expect(gather.source.isValid, isTrue);
        final gatheredSource = await _snapshot(tester, gather.source.image);
        // Allow edge resampling and font antialiasing differences at 1.5x;
        // a blank/stale/wrong-page capture changes most of the interior.
        expect(gatheredSource.changed(before), lessThan(2500));
        final leaned = await host.capture(tester);
        expect(leaned.changed(before), greaterThan(100));

        await _waitWave(tester);
        final wave = _wave(tester);
        final lease = wave.textures!;
        expect(wave.field.from, PageWaveFrom.center);
        expect(lease.disposed, isFalse);
        expect(lease.oldPage, isNotNull);
        expect(lease.newPage.sharp.width, 480);
        expect(lease.newPage.sharp.height, 270);
        expect(lease.oldPage!.sharp.isCloneOf(lease.newPage.sharp), isFalse);
        expect(lease.trackedPixels, lessThanOrEqualTo(3000000));
        expect(wave.field.at(wave.elapsed!).energy, greaterThan(0));
        expect(_gather(tester), isNull);
        final during = await host.capture(tester);
        final capturedOld = await _snapshot(tester, lease.oldPage!.sharp);
        final capturedNew = await _snapshot(tester, lease.newPage.sharp);
        await _until(
          tester,
          () => _status(_complete) && _ready(tester),
          'successful optical Sweep completion',
        );
        _expectIdle(tester);
        expect(lease.disposed, isTrue);
        final after = await host.capture(tester);
        expect(after.changed(before), greaterThan(1000));
        expect(capturedOld.changed(before), lessThan(2500));
        expect(capturedNew.changed(after), lessThan(2500));
        expect(capturedOld.changed(capturedNew), greaterThan(1000));
        final distinct = during.changed(before, differentFromBoth: after);
        debugPrint('OPTICAL_PAGE radial intermediate novel pixels=$distinct');
        expect(
          distinct,
          greaterThan(100),
          reason: 'Wave must render pixels unlike either static page.',
        );
        expect(tester.element(find.text('Northern coast')), same(coast));
        expect(tester.element(find.text('Desert dusk')), same(desert));
        expect(_bookmark(Icons.bookmark_border), findsOneWidget);
        expect(_bookmark(Icons.bookmark), findsNothing);

        // Return without optical motion, then confirm independent per-page
        // bookmark state and the very same foreground elements.
        await tester.pumpWidget(
          host.tree(from: .center, ratio: 1.5, reduced: true),
        );
        await tester.pump();
        await tester.tap(find.text(_startLabel));
        await tester.pump();
        expect(_status('Motion reduced · page changed directly'), isTrue);
        _expectIdle(tester);
        expect(_bookmark(Icons.bookmark), findsOneWidget);
        expect(tester.element(find.text('Northern coast')), same(coast));
        expect(tester.element(find.text('Desert dusk')), same(desert));
        expect((await host.capture(tester)).changed(before), lessThan(100));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'Gather-only hero renders a ripple, completes and can be skipped',
    (tester) async {
      await tester.runAsync<void>(DropletGatherSurface.precache);
      final host = _Harness();
      try {
        await tester.pumpWidget(host.tree(sweep: false));
        await tester.pumpAndSettle();
        final before = await host.capture(tester);
        await _start(tester, _gatherLabel);
        await _until(
          tester,
          () =>
              _status('Gathering · releasing ripple') &&
              (_gather(tester)?.frame?.ring ?? 0) > .15,
          'actual Gather ripple frame',
        );
        expect(_wave(tester).textures, isNull);
        final ripple = await host.capture(tester);
        expect(ripple.changed(before), greaterThan(100));
        await _until(
          tester,
          () => _status('Gather complete') && _ready(tester, _gatherLabel),
          'Gather-only completion',
        );
        _expectIdle(tester, _gatherLabel);
        expect((await host.capture(tester)).changed(before), lessThan(100));

        await _start(tester, _gatherLabel);
        await _until(tester, () => _gather(tester) != null, 'Gather source');
        await tester.tap(find.text('Skip effect'));
        await tester.pump();
        await _until(
          tester,
          () => _ready(tester, _gatherLabel),
          'Gather cleanup',
        );
        expect(_status('Effect skipped'), isTrue);
        _expectIdle(tester, _gatherLabel);
        expect((await host.capture(tester)).changed(before), lessThan(100));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'directional Sweep can be interrupted and pending capture cancelled',
    (tester) async {
      await tester.runAsync<void>(DropletSweepSurface.precache);
      final host = _Harness();
      try {
        await tester.pumpWidget(host.tree(gather: false));
        await tester.pumpAndSettle();
        final before = await host.capture(tester);
        await _start(tester);
        await _waitWave(tester);
        final wave = _wave(tester);
        expect(wave.field.from, PageWaveFrom.right);
        expect(wave.field.at(wave.elapsed!).energy, greaterThan(0));
        final lease = wave.textures!;
        final during = await host.capture(tester);
        await tester.tap(find.text('Skip effect'));
        await tester.pump();
        await _until(tester, () => _ready(tester), 'skipped Sweep cleanup');
        _expectIdle(tester);
        expect(_status('Effect skipped'), isTrue);
        expect(lease.disposed, isTrue);
        final after = await host.capture(tester);
        expect(
          during.changed(before, differentFromBoth: after),
          greaterThan(100),
        );
        expect(after.changed(before), greaterThan(1000));

        // Start a new explicit capture then turn on reduced motion before
        // preparation can publish a later wave. The next frame must commit
        // the target directly, even if an engine capture is already pending.
        await _start(tester);
        expect(_status('Preparing local snapshots'), isTrue);
        await tester.pumpWidget(host.tree(gather: false, reduced: true));
        await _until(
          tester,
          () => _ready(tester),
          'cancelled preparation to settle',
        );
        expect(_status('Motion reduced · page changed directly'), isTrue);
        _expectIdle(tester);
        await tester.pump(const Duration(milliseconds: 800));
        _expectIdle(tester);
        expect((await host.capture(tester)).changed(before), lessThan(100));
        // Reduced-motion trigger never acquires a source lease or enters a
        // busy phase, and changes the page exactly once.
        await tester.tap(find.text(_startLabel));
        await tester.pump();
        _expectIdle(tester);
        expect((await host.capture(tester)).changed(after), lessThan(100));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
