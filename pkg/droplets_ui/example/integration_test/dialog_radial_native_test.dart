import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_alert_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_inline_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_stack_demo.dart';
import 'package:material_ui/material_ui.dart';

import 'native_test_helpers.dart';

const _size = Size(576, 416);
const _bodySize = Size(320, 220);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(38)),
);
final _material = DropletDialog.referenceMaterial(Brightness.light);
const _asset = 'packages/droplets_ui/shaders/surface_radial_frost.frag';

class _Source extends CustomPainter {
  const _Source();

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFF080A16),
      Color(0xFFFDF9E3),
      Color(0xFFDC253E),
      Color(0xFF153BBD),
      Color(0xFF36E369),
      Color(0xFFEFB629),
    ];
    final paint = Paint();
    for (var row = 0; row * 21 < size.height; row++) {
      for (var col = 0; col * 15 < size.width; col++) {
        canvas.drawRect(
          Rect.fromLTWH(col * 15.0, row * 21.0, 15, 21),
          paint..color = colors[(col + row * 5 + col ~/ 3) % colors.length],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Source oldDelegate) => false;
}

class _Pixels {
  const _Pixels(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width, height;

  static Future<_Pixels> read(ui.Image image) async =>
      _Pixels(await readRgba(image), image.width, image.height);

  int delta(_Pixels other, int x, int y) {
    final i = (y * width + x) * 4;
    return math.max(
      (bytes[i] - other.bytes[i]).abs(),
      math.max(
        (bytes[i + 1] - other.bytes[i + 1]).abs(),
        (bytes[i + 2] - other.bytes[i + 2]).abs(),
      ),
    );
  }
}

class _Sample {
  const _Sample({
    required this.name,
    required this.rect,
    required this.scale,
    required this.opacity,
    required this.dim,
    required this.pixels,
  });
  final String name;
  final Rect rect;
  final double scale, opacity;
  final Color dim;
  final _Pixels pixels;
}

Finder _radialSurface() => find.byWidgetPredicate(
  (w) =>
      w is DropletSurface &&
      w.material?.optics.bendMode == DropletBendMode.radial,
);

Finder _scenePaint(Finder surface) => find.descendant(
  of: surface,
  matching: find.byElementPredicate((element) {
    if (element.widget.runtimeType.toString() != '_ScenePaint') return false;
    var radial = false;
    element.visitAncestorElements((ancestor) {
      final widget = ancestor.widget;
      if (widget is! DropletSurface) return true;
      radial = widget.material?.optics.bendMode == DropletBendMode.radial;
      return false;
    });
    return radial;
  }),
);

Finder _explicitPaint(Finder surface) => find.descendant(
  of: surface,
  matching: find.byWidgetPredicate(
    (w) =>
        w is CustomPaint &&
        w.painter.runtimeType.toString() == '_ExplicitPainter',
  ),
);

DropletSceneFrame? _frame(WidgetTester tester, Finder finder) =>
    DropletSceneFrame.maybeOf(tester.element(finder))?.value;

bool _ready(WidgetTester tester, Finder surface) =>
    surface.evaluate().length == 1 &&
    _scenePaint(surface).evaluate().length == 1 &&
    _frame(tester, surface) != null;

Rect _expectMapped(
  WidgetTester tester,
  Finder surface,
  DropletSceneFrame frame,
) {
  expect(
    _ready(tester, surface),
    isTrue,
    reason: 'real scene renderer required',
  );
  final widget = tester.widget<DropletSurface>(surface);
  expect(widget.source, isNull);
  expect(
    DropletShaderPrograms.assetFor(widget.material!, explicit: true),
    _asset,
  );
  expect(_explicitPaint(surface), findsNothing);
  // Scope fallback checks to the radial pane itself, not nested controls.
  expect(
    find.descendant(of: surface, matching: find.byType(BackdropFilter)),
    findsNothing,
  );
  expect(_frame(tester, surface), same(frame));
  final render = tester.renderObject<RenderBox>(_scenePaint(surface));
  expect(render.runtimeType.toString(), '_RenderScenePaint');
  final transform = render.getTransformTo(frame.boundary);
  expect(transform.storage[0], greaterThan(0));
  expect(transform.storage[5], greaterThan(0));
  expect(transform.storage[1].abs(), lessThan(.000001));
  expect(transform.storage[4].abs(), lessThan(.000001));
  final rect = MatrixUtils.transformRect(transform, Offset.zero & render.size);
  expect(rect.isFinite, isTrue);
  expect(rect.left, greaterThanOrEqualTo(-.01));
  expect(rect.top, greaterThanOrEqualTo(-.01));
  expect(rect.right, lessThanOrEqualTo(frame.logicalSize.width + .01));
  expect(rect.bottom, lessThanOrEqualTo(frame.logicalSize.height + .01));
  return rect;
}

Future<void> _until(
  WidgetTester tester,
  bool Function() ready,
  String reason,
) async {
  final watch = Stopwatch()..start();
  while (!ready()) {
    expect(tester.takeException(), isNull);
    if (watch.elapsed > const Duration(seconds: 15)) fail(reason);
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<_Pixels> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        return await _Pixels.read(image);
      } finally {
        image.dispose();
      }
    }))!;

Widget _host(Widget child) => MaterialApp(
  theme: ThemeData.light().copyWith(splashFactory: InkRipple.splashFactory),
  home: Scaffold(body: Center(child: child)),
);

Widget _pane({DropletImageSource? source, DropletMaterial? material}) =>
    DropletDialog(
      material: material,
      source: source,
      constraints: const BoxConstraints.tightFor(width: 320),
      shape: _shape,
      insetPadding: EdgeInsets.zero,
      child: SizedBox.fromSize(size: _bodySize),
    );

void _viewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 600);
  // Synthetic viewport and route centre must use the same safe area.
  tester.view.padding = FakeViewPadding.zero;
  tester.view.viewPadding = FakeViewPadding.zero;
  tester.view.viewInsets = FakeViewPadding.zero;
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
  addTearDown(tester.view.resetViewInsets);
  tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

// Measure the displayed route's own opacity and source mapping before
// readback. The test's frame policy prevents extra animation frames from
// changing the layer tree while the native image readback is pending.
Future<_Sample> _sample(
  WidgetTester tester,
  GlobalKey stage,
  DropletSceneFrame frame,
  String name,
) async {
  final surface = _radialSurface();
  final rect = _expectMapped(tester, surface, frame);
  final routeOpacity = find.ancestor(
    of: surface,
    matching: find.byWidgetPredicate(
      (w) => w is Opacity && w.child is Transform,
    ),
  );
  expect(routeOpacity, findsOneWidget);
  final opacity = tester.widget<Opacity>(routeOpacity).opacity;
  final dim = find.byWidgetPredicate(
    (w) => w is ModalBarrier && w.color != null && w.color!.a > 0,
  );
  expect(dim, findsOneWidget);
  final scale = rect.width / _bodySize.width;
  expect(rect.height / _bodySize.height, closeTo(scale, .00001));
  expect(rect.center.dx, closeTo(_size.width / 2, .01));
  expect(rect.center.dy, closeTo(_size.height / 2, .01));
  final progress = ModalRoute.of(tester.element(find.byType(DropletDialog)))!
      .animation!
      .value;
  debugPrint(
    'DIALOG_RADIAL $name p=$progress scale=$scale opacity=$opacity rect=$rect',
  );
  return _Sample(
    name: name,
    rect: rect,
    scale: scale,
    opacity: opacity,
    dim: tester.widget<ModalBarrier>(dim).color!,
    pixels: await _capture(tester, stage),
  );
}

({int count, int witnesses, int closer, double mean}) _compare(
  _Sample sample,
  _Pixels correct,
  _Pixels wrong,
) {
  final inside = RRect.fromRectAndRadius(
    sample.rect.deflate(3),
    Radius.circular(38 * sample.scale - 3),
  );
  final deep = RRect.fromRectAndRadius(
    sample.rect.deflate(19),
    Radius.circular(38 * sample.scale - 19),
  );
  var count = 0, sum = 0, witnesses = 0, closer = 0;
  for (var y = 0; y < correct.height; y++) {
    for (var x = 0; x < correct.width; x++) {
      final p = Offset(x + .5, y + .5);
      if (!inside.contains(p) || deep.contains(p)) continue;
      final error = sample.pixels.delta(correct, x, y);
      sum += error;
      count++;
      if (correct.delta(wrong, x, y) > 3) {
        witnesses++;
        if (error < sample.pixels.delta(wrong, x, y)) closer++;
      }
    }
  }
  expect(count, greaterThan(1000));
  return (
    count: count,
    witnesses: witnesses,
    closer: closer,
    mean: sum / count,
  );
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'native dialog radial sampling tracks actual enter and exit frames',
    (tester) async {
      _viewport(tester);
      final policy = binding.framePolicy;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      final scene = DropletSceneController();
      final stage = GlobalKey();
      final probe = GlobalKey();
      final nav = GlobalKey<NavigatorState>();
      final results = <String?>[];
      ui.Image? retained;
      final samples = <_Sample>[];

      try {
        await tester.runAsync(
          () => DropletSurface.precache(_material, explicitSource: true),
        );
        await tester.pumpWidget(
          _host(
            RepaintBoundary(
              key: stage,
              child: SizedBox.fromSize(
                size: _size,
                child: DropletScene(
                  controller: scene,
                  pixelRatio: 1,
                  background: const CustomPaint(
                    painter: _Source(),
                    child: SizedBox.expand(),
                  ),
                  child: Navigator(
                    key: nav,
                    pages: [
                      MaterialPage<void>(
                        child: Material(
                          type: MaterialType.transparency,
                          child: Builder(
                            key: probe,
                            builder: (context) => Align(
                              alignment: Alignment.bottomLeft,
                              child: TextButton(
                                onPressed: () async {
                                  results.add(
                                    await showDropletDialog<String>(
                                      context: context,
                                      useRootNavigator: false,
                                      builder: (_) => _pane(),
                                    ),
                                  );
                                },
                                child: const Text('Open'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    onDidRemovePage: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await _until(
          tester,
          () => scene.captureCount == 1,
          'scene capture missing',
        );
        await tester.pump();
        final frame = DropletSceneFrame.maybeOf(probe.currentContext!)!.value!;
        final geometry = frame.geometryChanges!;
        var geometryNotifications = 0;
        void observeGeometry() => geometryNotifications++;
        geometry.addListener(observeGeometry);
        retained = frame.image.clone();
        expect((retained.width, retained.height), (576, 416));
        expect(_material.optics.bendMode, DropletBendMode.radial);
        expect(_material.blurSigma, 10.25);
        expect(_material.optics.frostMix, .89);
        expect(_material.optics.frostEdge, 1.15);

        // Preserve the short rise and exit for pixel sampling on slow GPUs.
        final previousDilation = timeDilation;
        addTearDown(() => timeDilation = previousDilation);
        timeDilation = 5;
        await tester.tap(find.text('Open'));
        await tester.pump();
        final surface = _radialSurface();
        RenderBox? retainedRender;
        var maximumScale = 0.0;
        bool entered = false;
        // Native pumps need not advance a virtual clock by the requested
        // interval. Inspect the actual route progress and sample real frames.
        final watch = Stopwatch()..start();
        while (watch.elapsed < const Duration(seconds: 5)) {
          if (_ready(tester, surface)) {
            final render = tester.renderObject<RenderBox>(_scenePaint(surface));
            retainedRender ??= render;
            expect(render, same(retainedRender));
            final animation = ModalRoute.of(
              tester.element(find.byType(DropletDialog)),
            )!.animation!;
            final rect = _expectMapped(tester, surface, frame);
            final scale = rect.width / _bodySize.width;
            maximumScale = math.max(maximumScale, scale);
            if (!entered &&
                animation.value > .045 &&
                animation.value < .28 &&
                scale < .99) {
              samples.add(await _sample(tester, stage, frame, 'enter'));
              entered = true;
            }
            if (animation.isCompleted) break;
          }
          await tester.pump(const Duration(milliseconds: 8));
        }
        expect(
          entered,
          isTrue,
          reason: 'must capture an actual rising route frame',
        );
        expect(
          maximumScale,
          greaterThan(1.002),
          reason: 'real enter spring overshoots',
        );
        await tester.pumpAndSettle();
        final settled = await _sample(tester, stage, frame, 'settled');
        samples.add(settled);
        expect(settled.scale, closeTo(1, .00001));
        expect(settled.opacity, 1);
        expect(
          tester.renderObject<RenderBox>(_scenePaint(surface)),
          same(retainedRender),
        );
        expect(geometryNotifications, greaterThan(1));
        expect(scene.captureCount, 1);

        final beforeExit = geometryNotifications;
        nav.currentState!.pop<String>('saved');
        await tester.pump();
        final exitWatch = Stopwatch()..start();
        var exited = false;
        while (exitWatch.elapsed < const Duration(seconds: 2) &&
            _ready(tester, surface)) {
          final animation = ModalRoute.of(
            tester.element(find.byType(DropletDialog)),
          )!.animation!;
          final rect = _expectMapped(tester, surface, frame);
          // Capture while the reversing pane still has enough opacity to
          // distinguish a stale source sample after 8-bit compositing.
          if (animation.status == AnimationStatus.reverse &&
              animation.value > .72 &&
              animation.value < .94 &&
              rect.width < _bodySize.width - 2) {
            samples.add(await _sample(tester, stage, frame, 'exit'));
            exited = true;
            break;
          }
          await tester.pump(const Duration(milliseconds: 5));
        }
        expect(
          exited,
          isTrue,
          reason: 'must capture an actual reversing route frame',
        );
        expect(samples.last.scale, inExclusiveRange(.97, 1));
        expect(samples.last.opacity, inExclusiveRange(0, 1));
        await tester.pumpAndSettle();
        expect(results, ['saved']);
        expect(surface, findsNothing);
        expect(geometryNotifications, greaterThan(beforeExit));
        expect(scene.captureCount, 1);

        // Check the external controller still reaches the same scene-owned
        // signal, and that publication of a fresh image does not replace it.
        // These explicit invalidations occur only after the route is removed;
        // none may mask a retained mapping defect in its captured frames.
        final beforeExternal = geometryNotifications;
        scene.invalidateGeometry();
        expect(geometryNotifications, beforeExternal + 1);
        expect(scene.captureCount, 1);
        scene.invalidate();
        await _until(
          tester,
          () => scene.captureCount == 2,
          'fresh scene frame missing',
        );
        final refreshed = DropletSceneFrame.maybeOf(probe.currentContext!)!
            .value!;
        expect(refreshed, isNot(same(frame)));
        expect(refreshed.geometryChanges, same(geometry));
        final beforeRefreshSignal = geometryNotifications;
        scene.invalidateGeometry();
        expect(geometryNotifications, beforeRefreshSignal + 1);
        expect(scene.captureCount, 2);
        geometry.removeListener(observeGeometry);

        // Independent native explicit shader render using the exact retained
        // source and the measured world rect for each actual route frame. No
        // manual scene geometry invalidation is allowed in the route test.
        Future<_Pixels> oracle(
          _Sample sample,
          Rect sourceRect,
          DropletMaterial material,
        ) async {
          await tester.pumpWidget(
            _host(
              RepaintBoundary(
                key: stage,
                child: SizedBox.fromSize(
                  size: _size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RawImage(
                        image: retained,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                      ),
                      ColoredBox(color: sample.dim),
                      Opacity(
                        opacity: sample.opacity,
                        child: Transform.scale(
                          scale: sample.scale,
                          child: _pane(
                            source: DropletImageSource(
                              retained!,
                              rect: sourceRect,
                            ),
                            material: material,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await _until(
            tester,
            () => _explicitPaint(surface).evaluate().length == 1,
            'explicit radial shader missing',
          );
          await tester.pump();
          return _capture(tester, stage);
        }

        final zero = _material.copyWith(
          optics: _material.optics.copyWith(refraction: 0),
        );
        for (final sample in samples) {
          final expected = await oracle(sample, sample.rect, _material);
          final noBend = await oracle(sample, sample.rect, zero);
          final optical = _compare(sample, expected, noBend);
          debugPrint('DIALOG_RADIAL ${sample.name} warp oracle=$optical');
          if (sample.name == 'settled' && optical.mean >= 2.5) {
            // Diagnose a retained early-region failure separately from a
            // mismatched explicit oracle, without relaxing the pixel gate.
            final stale = await oracle(sample, samples.first.rect, _material);
            final staleComparison = _compare(sample, stale, expected);
            debugPrint(
              'DIALOG_RADIAL settled earlier-region oracle=$staleComparison',
            );
          }
          expect(optical.mean, lessThan(2.5));
          expect(
            optical.witnesses,
            greaterThan(30),
            reason: 'actual refraction must be distinguishable from zero',
          );
          expect(optical.closer, greaterThan(optical.witnesses * .65));

          // At intermediate scales compare also against the incorrect settled
          // texture rectangle. Detect retained stale mapping, not just shader selection.
          if ((sample.rect.width - settled.rect.width).abs() > 2) {
            final stale = await oracle(sample, settled.rect, _material);
            final mapping = _compare(sample, expected, stale);
            debugPrint('DIALOG_RADIAL ${sample.name} mapping oracle=$mapping');
            expect(mapping.witnesses, greaterThan(30));
            expect(
              mapping.closer,
              greaterThan(mapping.witnesses * .65),
              reason: 'sample the page at the displayed route size',
            );
          }
        }
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        retained?.dispose();
        scene.dispose();
        binding.framePolicy = policy;
      }
    },
  );

  testWidgets(
    'pinned dialog variants use real radial scenes and retain typed state',
    (tester) async {
      _viewport(tester);
      await tester.runAsync(
        () => DropletSurface.precache(_material, explicitSource: true),
      );
      final surface = _radialSurface();
      Future<void> mount(Widget demo) async {
        // Standard dialogs now use the app navigator. Supply the patterned
        // source above its overlay. Inline Share owns its own album scene.
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.light().copyWith(
              splashFactory: InkRipple.splashFactory,
            ),
            builder: (context, navigator) => DropletScene(
              pixelRatio: 1,
              background: const CustomPaint(
                painter: _Source(),
                child: SizedBox.expand(),
              ),
              child: navigator!,
            ),
            home: Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(child: demo),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> open(Finder trigger) async {
        await tester.tap(trigger);
        await _until(
          tester,
          () => _ready(tester, surface),
          'pinned pane scene shader missing',
        );
        await tester.pumpAndSettle();
        final frame = _frame(tester, surface)!;
        // The native input can own its own optical descendants; check the
        // radial pane's real scene paint and mapping without rejecting those.
        final render = tester.renderObject<RenderBox>(_scenePaint(surface));
        expect(render.runtimeType.toString(), '_RenderScenePaint');
        expect(
          tester.widget<DropletSurface>(surface).material!.blurSigma,
          10.25,
        );
        final rect = MatrixUtils.transformRect(
          render.getTransformTo(frame.boundary),
          Offset.zero & render.size,
        );
        expect((Offset.zero & frame.logicalSize).contains(rect.center), isTrue);
      }

      try {
        await mount(const DialogBasicDemo());
        await open(find.text('Spring launch'));
        final editor = tester.widget<EditableText>(find.byType(EditableText));
        expect(editor.focusNode.hasFocus, isTrue);
        expect(
          editor.controller.selection,
          const TextSelection(baseOffset: 0, extentOffset: 13),
        );
        await tester.enterText(find.byType(EditableText), 'Winter launch');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text('Winter launch'), findsOneWidget);
        expect(surface, findsNothing);
        await open(find.text('Winter launch'));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Winter launch'), findsOneWidget);
        expect(surface, findsNothing);

        await mount(const DialogAlertDemo());
        await open(find.text('Empty Trash'));
        await tester.tapAt(
          tester.getTopLeft(find.byType(DropletScene).first) +
              const Offset(8, 8),
        );
        await tester.pumpAndSettle();
        expect(find.text('Empty the trash?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Put them back'), findsNothing);
        await open(find.text('Empty Trash'));
        await tester.tap(find.text('Empty Trash').hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Put them back'), findsOneWidget);

        await mount(const DialogStackDemo());
        await open(find.text('Close Draft'));
        expect(
          tester.getCenter(find.text('Save')).dy,
          lessThan(tester.getCenter(find.text('Don’t Save')).dy),
        );
        expect(
          tester.getCenter(find.text('Don’t Save')).dy,
          lessThan(tester.getCenter(find.text('Cancel')).dy),
        );
        await tester.tap(find.text('Don’t Save'));
        await tester.pumpAndSettle();
        expect(find.text('Closed without saving'), findsOneWidget);

        var outsideTaps = 0;
        await mount(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => outsideTaps++,
                child: const Text('Outside album'),
              ),
              const DialogInlineDemo(),
            ],
          ),
        );
        await open(find.text('Share album'));
        final frame = _frame(tester, surface)!;
        final source = await tester.runAsync(() => _Pixels.read(frame.image));
        final colors = <int>{};
        for (var y = 0; y < source!.height; y += 12) {
          for (var x = 0; x < source.width; x += 12) {
            final i = (y * source.width + x) * 4;
            colors.add(
              (source.bytes[i] << 16) |
                  (source.bytes[i + 1] << 8) |
                  source.bytes[i + 2],
            );
          }
        }
        expect(
          colors.length,
          greaterThan(8),
          reason: 'actual captured album tiles',
        );
        expect(frame.logicalSize, _size);
        await tester.tap(find.text('Outside album'));
        await tester.pumpAndSettle();
        expect(outsideTaps, 1);
        expect(find.text('Share This Album'), findsOneWidget);
        await tester.tap(find.text('Not Now'));
        await tester.pumpAndSettle();
        expect(find.text('Share album'), findsOneWidget);
        expect(surface, findsNothing);
        await open(find.text('Share album'));
        await tester.tap(find.text('Copy Link'));
        await _until(
          tester,
          () => find.text('Link copied').evaluate().isNotEmpty,
          'copy did not return local result',
        );
        await tester.pumpAndSettle();
        expect(surface, findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
