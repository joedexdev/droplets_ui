import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/action_button_basic_demo.dart';
import 'package:material_ui/material_ui.dart';

final _action = find.byType(DropletActionButton);
final _stage = find.byType(DropletPageOpticsHost);
final _waveSurface = find.byType(DropletSweepSurface);
final _reset = find.text('Start over');

DropletSweepSurface _wave(WidgetTester tester) =>
    tester.widget<DropletSweepSurface>(_waveSurface);

DropletGatherSurface? _gather(WidgetTester tester) {
  final finder = find.byType(DropletGatherSurface);
  return finder.evaluate().isEmpty
      ? null
      : tester.widget<DropletGatherSurface>(finder);
}

bool _painter(String name) => find
    .byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter.runtimeType.toString() == name,
    )
    .evaluate()
    .isNotEmpty;

bool _label(String text) => find.text(text).evaluate().isNotEmpty;

bool _enabled(WidgetTester tester) =>
    tester
        .widget<DropletActionTarget>(
          find.descendant(
            of: _action,
            matching: find.byType(DropletActionTarget),
          ),
        )
        .onPressed !=
    null;

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String reason,
) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 1200; i++) {
    expect(tester.takeException(), isNull);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 30)) break;
    await tester.pump(const Duration(milliseconds: 16));
    // Real capture and preblur work completes on the engine's clock.
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail('Missing actual Action page state: $reason');
}

class _Pixels {
  const _Pixels(this.width, this.height, this.data);
  final int width, height;
  final Uint8List data;

  static Future<_Pixels> read(ui.Image image) async {
    final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return _Pixels(
      image.width,
      image.height,
      Uint8List.fromList(
        raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
      ),
    );
  }

  int delta(_Pixels other, int x, int y) {
    final i = (y * width + x) * 4;
    var sum = 0;
    for (var c = 0; c < 3; c++) {
      sum += (data[i + c] - other.data[i + c]).abs();
    }
    return sum;
  }

  int changed(_Pixels other, {Rect? excluding, Rect? within}) {
    expect((width, height), (other.width, other.height));
    var result = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final point = Offset(x + .5, y + .5);
        if ((excluding?.contains(point) ?? false) ||
            !(within?.contains(point) ?? true)) {
          continue;
        }
        if (delta(other, x, y) > 15) result++;
      }
    }
    return result;
  }

  int nonNeutral(Rect rect) {
    final neutral = (data[0], data[1], data[2]);
    var count = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!rect.contains(Offset(x + .5, y + .5))) continue;
        final i = (y * width + x) * 4;
        if ((data[i] - neutral.$1).abs() +
                (data[i + 1] - neutral.$2).abs() +
                (data[i + 2] - neutral.$3).abs() >
            15) {
          count++;
        }
      }
    }
    return count;
  }
}

class _Host {
  final boundary = GlobalKey();

  Widget tree({bool reduced = false, double width = 420}) => MaterialApp(
    theme: ThemeData.light(),
    home: Scaffold(
      body: MediaQuery(
        data: MediaQueryData(
          size: const Size(600, 500),
          devicePixelRatio: 1,
          disableAnimations: reduced,
        ),
        child: Center(
          child: RepaintBoundary(
            key: boundary,
            child: SizedBox(
              width: width,
              height: 300,
              child: const DropletPageOpticsHost(
                child: ColoredBox(
                  color: Colors.white,
                  child: Center(child: ActionButtonBasicDemo()),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<_Pixels> capture(WidgetTester tester) => tester
      .runAsync<_Pixels>(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 1);
        try {
          return await _Pixels.read(image);
        } finally {
          image.dispose();
        }
      })
      .then((value) => value!);
}

Future<_Pixels> _snapshot(WidgetTester tester, ui.Image image) async {
  final retained = image.clone();
  try {
    return (await tester.runAsync(() => _Pixels.read(retained)))!;
  } finally {
    retained.dispose();
  }
}

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(600, 500);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _precache(WidgetTester tester) async {
  await tester.runAsync<void>(DropletGatherSurface.precache);
  await tester.runAsync<void>(DropletSweepSurface.precache);
}

void _noOptics(WidgetTester tester) {
  expect(_gather(tester), isNull);
  expect(_waveSurface, findsNothing);
  expect(find.byType(DropletAnimatedSweep), findsNothing);
  expect(tester.takeException(), isNull);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'actual Deploy action gathers and sweeps its same rendered page',
    (tester) async {
      _viewport(tester);
      final policy = binding.framePolicy;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      final host = _Host();
      try {
        await _precache(tester);
        await tester.pumpWidget(host.tree());
        await tester.pumpAndSettle();
        _noOptics(tester);
        final identity = tester.element(_action);
        final stage = tester.getRect(_stage);
        final control = tester.getRect(_action).shift(-stage.topLeft);
        final reset = tester.getRect(_reset).shift(-stage.topLeft);
        final idle = await host.capture(tester);
        final start = binding.clock.now();
        await tester.tap(find.text('Deploy to production'));
        await tester.pump();
        expect(_label('Deploying'), isTrue);
        expect(_enabled(tester), isFalse);
        await _until(
          tester,
          () =>
              (_gather(tester)?.frame?.gather ?? 0) > .7 &&
              _painter('_GatherPainter'),
          'actual Gather shader with nonzero pull',
        );
        expect(_label('Deploying'), isTrue);
        final gather = _gather(tester)!;
        // The host excludes the live action from both textures. It uses a
        // moving clip, so a fixed keep rectangle would be a regression.
        expect(gather.field.keep, isNull);
        expect(gather.field.origin, (
          x: control.center.dx,
          y: control.center.dy,
        ));

        expect(gather.source.isValid, isTrue);
        final source = await _snapshot(tester, gather.source.image);
        final leaned = await host.capture(tester);
        expect((source.width, source.height), (idle.width, idle.height));
        // The capture contains the actual visible reset label, but no action
        // pixels. There is no invented grid, hidden second page or texture
        // of the live kept button.
        expect(source.nonNeutral(reset), greaterThan(30));
        expect(source.nonNeutral(control.deflate(8)), 0);
        final exclusion = control.inflate(8);
        expect(source.changed(idle, excluding: exclusion), lessThan(30));
        final moved = leaned.changed(
          source,
          excluding: exclusion,
          within: reset.inflate(20),
        );
        debugPrint('ACTION_PAGE_GATHER moved reset pixels=$moved');
        expect(moved, greaterThan(30));
        expect(tester.element(_action), same(identity));

        // The work alone cannot produce success. Witness the separate strike
        // above the 1.35 hold, with haze and the native button still pending.
        await _until(
          tester,
          () => (_gather(tester)?.frame?.gather ?? 0) > 1.35,
          'post-hold strike',
        );
        expect(_label('Deploying'), isTrue);
        expect(_gather(tester)!.frame!.haze, greaterThan(0));
        expect(
          binding.clock.now().difference(start).inMilliseconds,
          greaterThanOrEqualTo(1500),
        );
        expect(_gather(tester)!.source.image, same(gather.source.image));

        await _until(
          tester,
          () => _label('Deployed') && _waveSurface.evaluate().isNotEmpty,
          'success at radial turn',
        );
        expect(
          binding.clock.now().difference(start).inMilliseconds,
          greaterThanOrEqualTo(1675),
        );
        final armed = _wave(tester);
        expect(armed.elapsed, isNotNull);
        expect(armed.elapsed!.inMilliseconds, lessThan(160));
        expect(armed.field.from, PageWaveFrom.center);
        expect(armed.field.origin, gather.field.origin);
        expect(armed.field.under, isNull);
        expect(armed.usesReferencePalette, isTrue);
        expect(armed.palette, const [
          Color(0xFF0B3FB8),
          Color(0xFF0A6CFF),
          Color(0xFF5AA9FF),
          Color(0xFFD6E9FF),
        ]);
        final lease = armed.textures!;
        expect(lease.oldPage, isNotNull);
        final oldSource = await _snapshot(tester, lease.oldPage!.sharp);
        expect(oldSource.changed(source), 0);
        expect(lease.trackedPixels, lessThanOrEqualTo(3000000));
        final waveSource = await _snapshot(tester, lease.newPage.sharp);
        expect(waveSource.changed(source), 0);
        expect(tester.element(_action), same(identity));

        await _until(tester, () {
          final wave = _wave(tester);
          return wave.elapsed != null &&
              wave.elapsed! >= const Duration(milliseconds: 240) &&
              wave.field.at(wave.elapsed!).energy > 0 &&
              _painter('_SweepPainter');
        }, 'real same-page radial wave after Gather release');
        expect(_gather(tester), isNull);
        expect(_wave(tester).textures, same(lease));
        final swept = await host.capture(tester);
        final changed = swept.changed(source, excluding: exclusion);
        debugPrint('ACTION_PAGE_SWEEP changed page pixels=$changed');
        expect(changed, greaterThan(100));
        expect(_label('Deployed'), isTrue);
        await _until(
          tester,
          () => _waveSurface.evaluate().isEmpty,
          'wave completed',
        );
        expect(lease.disposed, isTrue);
        _noOptics(tester);
        expect(_label('Deployed'), isTrue);

        await tester.tap(_reset);
        await tester.pumpAndSettle();
        expect(_label('Deploy to production'), isTrue);
        expect(_enabled(tester), isTrue);
        expect(tester.element(_action), same(identity));
        final restored = await host.capture(tester);
        expect(restored.changed(idle, excluding: exclusion), lessThan(30));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        binding.framePolicy = policy;
      }
    },
  );

  testWidgets(
    'reset, resize, reduced motion and disposal retire optical leases',
    (tester) async {
      _viewport(tester);
      final policy = binding.framePolicy;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      final host = _Host();
      try {
        await _precache(tester);
        await tester.pumpWidget(host.tree());
        await tester.pumpAndSettle();
        final identity = tester.element(_action);

        await tester.tap(find.text('Deploy to production'));
        await tester.pump();
        await _until(
          tester,
          () =>
              (_gather(tester)?.frame?.gather ?? 0) > .1 &&
              _painter('_GatherPainter'),
          'cancellable Gather',
        );
        expect(_label('Deploying'), isTrue);
        await tester.tap(_reset);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        _noOptics(tester);
        await _until(
          tester,
          () => _label('Deploy to production') && _enabled(tester),
          'discarded pending result settled',
        );

        await tester.tap(find.text('Deploy to production'));
        await tester.pump();
        await _until(
          tester,
          () =>
              _label('Deployed') &&
              _waveSurface.evaluate().isNotEmpty &&
              _wave(tester).textures != null,
          'replay reaches real Sweep',
        );
        final lease = _wave(tester).textures!;
        await tester.tap(_reset);
        await tester.pumpAndSettle();
        expect(lease.disposed, isTrue);
        _noOptics(tester);
        expect(_label('Deploy to production'), isTrue);
        expect(tester.element(_action), same(identity));

        await tester.tap(find.text('Deploy to production'));
        await tester.pump();
        await _until(
          tester,
          () => _gather(tester) != null,
          'resizeable Gather',
        );
        await tester.pumpWidget(host.tree(width: 300));
        await tester.pump();
        _noOptics(tester);
        await _until(tester, () => _label('Deployed'), 'resize preserves work');
        _noOptics(tester);
        expect(tester.element(_action), same(identity));
        await tester.tap(_reset);
        await tester.pumpAndSettle();

        await tester.pumpWidget(host.tree(width: 300, reduced: true));
        await tester.tap(find.text('Deploy to production'));
        await tester.pump();
        expect(_label('Deploying'), isTrue);
        _noOptics(tester);
        await _until(tester, () => _label('Deployed'), 'reduced-motion work');
        _noOptics(tester);
        await tester.tap(_reset);
        await tester.pumpAndSettle();
        expect(_label('Deploy to production'), isTrue);

        await tester.pumpWidget(host.tree(width: 300));
        await tester.tap(find.text('Deploy to production'));
        await tester.pump();
        await _until(
          tester,
          () => _gather(tester) != null,
          'unmountable Gather',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        // Let submitted engine work and the original request settle. No stale
        // publication, retained ticker or setState-after-dispose is permitted.
        await tester.pump(const Duration(milliseconds: 1600));
        await tester.runAsync<void>(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        binding.framePolicy = policy;
      }
    },
  );
}
