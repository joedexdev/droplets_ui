import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_slide_membrane.dart';
import 'package:material_ui/material_ui.dart';

import 'support/rebuild_counts.dart';

const _thumb = ValueKey('slide-confirm-thumb');
const _size = Size(320, 56);

SlideMembraneMotion _motion({
  bool rtl = false,
  bool reduced = false,
  double head = .7,
  double tail = .2,
  double swell = 1,
  double velocity = 0,
  double press = 1,
  double collapse = 0,
  double thumb = 48,
}) => SlideMembraneMotion(
  progress: head,
  tail: tail,
  press: press,
  membrane: swell,
  collapse: collapse,
  velocity: velocity,
  thumb: thumb,
  inset: 4,
  rtl: rtl,
  locked: collapse > 0,
  reduced: reduced,
);

Widget _host(
  Future<void> Function()? confirm, {
  bool reduced = false,
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Directionality(
        textDirection: direction,
        child: SizedBox(
          width: 320,
          child: DropletSlideToConfirm(
            onConfirm: confirm,
            shimmer: false,
            motion: reduced ? DropletMotion.none : DropletMotion.elastic,
            material: const DropletMaterial.solid(Colors.white),
            child: const Text('Confirm payment'),
          ),
        ),
      ),
    ),
  ),
);

SlideMembraneVisual _visual(WidgetTester tester) =>
    tester.widget<SlideMembraneVisual>(find.byType(SlideMembraneVisual));

void main() {
  test('continuous narrowing bridge and independent track bell', () {
    final g = SlideMembraneGeometry(_size, _motion());
    final flat = SlideMembraneGeometry(_size, _motion(swell: 0));
    final start = 28 + .2 * 264;
    final head = 28 + .7 * 264;
    final mid = (start + head) / 2;
    expect(g.tail, closeTo(.2 * 264, 1e-9));
    expect(g.head, closeTo(.7 * 264, 1e-9));
    expect(g.fillPath.contains(Offset(mid, 28)), isTrue);
    expect(
      g.fillPath.contains(Offset(mid, 6)),
      isFalse,
      reason: 'The bridge narrows between the tail and head.',
    );
    expect(g.fillPath.contains(Offset(start, 6)), isTrue);
    expect(g.fillPath.contains(Offset(head, 6)), isTrue);
    expect(g.trackPath.contains(Offset(head, -1)), isTrue);
    expect(flat.trackPath.contains(Offset(head, -1)), isFalse);
    expect(g.amplitude, closeTo(.043 * 56, 1e-9));
    expect(g.lens.width, closeTo(48 * 1.12, 1e-9));
    final fast = SlideMembraneGeometry(_size, _motion(velocity: 8));
    expect(fast.lens.width, greaterThan(g.lens.width));
    expect(fast.lens.height, lessThan(g.lens.height));
  });

  test('RTL geometry mirrors paths without reversing instruction', () {
    final ltr = SlideMembraneGeometry(_size, _motion());
    final rtl = SlideMembraneGeometry(_size, _motion(rtl: true));
    expect(rtl.lens.center.dx, closeTo(320 - ltr.lens.center.dx, 1e-9));
    for (var y = -4; y <= 60; y += 3) {
      for (var x = 3; x <= 317; x += 7) {
        final p = Offset(x.toDouble(), y.toDouble());
        final q = Offset(320 - p.dx, p.dy);
        expect(rtl.fillPath.contains(q), ltr.fillPath.contains(p));
        expect(rtl.trackPath.contains(q), ltr.trackPath.contains(p));
      }
    }
    expect(rtl.motion.labelShift.dx, -ltr.motion.labelShift.dx);
  });

  test('reduced motion retains a static shape and collapse is visual only', () {
    final g = SlideMembraneGeometry(
      _size,
      _motion(reduced: true, head: 1, tail: 1, collapse: 1),
    );
    expect(g.amplitude, 0);
    expect(g.lens.size, const Size.square(48));
    expect(g.trackPath.getBounds().width, closeTo(56, 1e-8));
  });

  test('fractional compact collapse preserves a circular fill outline', () {
    // Source12 desktop browser failure: the two independently rounded
    // edge endpoints were 56.372801491387044 and 56.37280149138704.
    const size = Size(256, 96);
    const collapse = .052330009321169026;
    for (final rtl in [false, true]) {
      final g = SlideMembraneGeometry(
        size,
        _motion(
          rtl: rtl,
          head: 0,
          tail: 0,
          swell: 0,
          collapse: collapse,
          thumb: 88,
        ),
      );
      final center = 4 + g.off + 44;
      final physicalCenter = rtl ? size.width - center : center;
      final path = g.fillPath;
      expect(path.contains(Offset(physicalCenter, 48)), isTrue);
      expect(path.getBounds().width, closeTo(88, .001));
      expect(path.getBounds().height, closeTo(88, .001));
      expect(path.getBounds().center.dx, closeTo(physicalCenter, .001));
      expect(path.contains(Offset(physicalCenter, 2)), isFalse);
    }
  });

  for (final direction in TextDirection.values) {
    testWidgets('trail springs without changing release safety ($direction)', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        _host(() async {
          calls++;
        }, direction: direction),
      );
      await tester.pumpAndSettle();
      final start = tester.getCenter(find.byKey(_thumb));
      final sign = direction == TextDirection.rtl ? -1.0 : 1.0;
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(Offset(sign * 25, 0));
      await gesture.moveTo(start + Offset(sign * 264 * .7, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final moving = _visual(tester).motion;
      expect(moving.progress, greaterThan(0));
      expect(moving.tail, lessThan(moving.progress));
      expect(moving.membrane, greaterThan(0));
      expect(moving.press, greaterThan(0));
      expect(calls, 0);
      // A second pointer on passive paint must still cancel the gesture.
      final second = await tester.startGesture(
        tester.getTopRight(find.byType(DropletSlideToConfirm)) +
            const Offset(-3, 3),
        pointer: 71,
      );
      await second.up();
      await gesture.moveTo(start + Offset(sign * 264, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(_visual(tester).motion.progress, 0);
      expect(_visual(tester).motion.tail, 0);
      expect(_visual(tester).motion.press, 0);
      expect(tester.getCenter(find.byKey(_thumb)), start);
    });
  }

  testWidgets(
    'reduced motion snaps geometry and never changes gesture threshold',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _host(() async {
          calls++;
        }, reduced: true),
      );
      final start = tester.getCenter(find.byKey(_thumb));
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(25, 0));
      await gesture.moveTo(start + const Offset(132, 0));
      await tester.pump();
      final motion = _visual(tester).motion;
      expect(motion.progress, closeTo(.5, 1e-9));
      expect(motion.tail, motion.progress);
      expect(motion.membrane, 0);
      expect(calls, 0);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(_visual(tester).motion.progress, 0);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'default thumb rests as hybrid face and dark icon matches source ($brightness)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: DropletBrightness(
              brightness: brightness,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 256,
                    child: DropletSlideToConfirm(
                      height: 96,
                      onConfirm: () async {},
                      child: const Text('Send'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        final surfaces = tester
            .widgetList<DropletSurface>(find.byType(DropletSurface))
            .where((s) => s.source != null && s.material?.optics.face != null)
            .toList();
        expect(surfaces, hasLength(1));
        final mat = surfaces.single.material!;
        expect(mat.tint.a, 0);
        expect(mat.blurSigma, 10);
        final face = mat.optics.face!;
        final expected = DropletFaceProfile.hybridFor(brightness);
        expect(face.share, closeTo(0.9999, 1e-6));
        expect(face.gamma, expected.gamma);
        expect(face.lift, expected.lift);
        expect(face.gain, expected.gain);
        expect(face.kitLight, expected.kitLight);
        expect(mat.optics.dispersion, closeTo(0.12, 1e-6));
        expect(mat.optics.refraction, greaterThan(0.5));
        // Dark-mode resting icon is white over hybridDark; light-mode is dark.
        final iconTheme = tester.widget<IconTheme>(
          find
              .descendant(
                of: find.byKey(_thumb),
                matching: find.byType(IconTheme),
              )
              .first,
        );
        expect(
          iconTheme.data.color,
          brightness == Brightness.dark
              ? const Color(0xFFFFFFFF)
              : const Color(0xFF17181C),
        );
      },
    );
  }

  testWidgets(
    'press transitions face.share continuously with constant blurSigma=10',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 256,
                child: DropletSlideToConfirm(
                  height: 96,
                  shimmer: false,
                  onConfirm: () async {},
                  child: const Text('Send'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final start = tester.getCenter(find.byKey(_thumb));
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(25, 0));
      final shares = <double>[];
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final surface = tester
            .widgetList<DropletSurface>(find.byType(DropletSurface))
            .where((s) => s.source != null)
            .single;
        final face = surface.material!.optics.face;
        if (face != null) {
          expect(
            surface.material!.blurSigma,
            10,
            reason: 'blurSigma stays fixed while face blends out',
          );
          shares.add(face.share);
        } else {
          expect(surface.material!.blurSigma, 0);
          shares.add(0);
        }
      }
      expect(shares.any((s) => s > 0.05 && s < 0.95), isTrue);
      expect(shares.last, lessThan(shares.first));
      await gesture.cancel();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'high contrast and reduced motion keep flat thumb and dark icon',
    (tester) async {
      for (final highContrast in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: Brightness.dark),
            home: DropletBrightness(
              brightness: Brightness.dark,
              child: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: !highContrast,
                  highContrast: highContrast,
                ),
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 256,
                      child: DropletSlideToConfirm(
                        height: 96,
                        onConfirm: () async {},
                        child: const Text('Send'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final optical = tester
            .widgetList<DropletSurface>(find.byType(DropletSurface))
            .where((s) => s.source != null);
        expect(optical, isEmpty);
        final iconTheme = tester.widget<IconTheme>(
          find
              .descendant(
                of: find.byKey(_thumb),
                matching: find.byType(IconTheme),
              )
              .first,
        );
        expect(iconTheme.data.color, const Color(0xFF17181C));
      }
    },
  );

  testWidgets(
    'partial whitening keeps frostMix at 0 and maps frost to tint cover only',
    (tester) async {
      final motion = SlideMembraneMotion(
        progress: 1,
        tail: 1,
        press: 0,
        membrane: 0,
        collapse: 0.5,
        velocity: 0,
        thumb: 88,
        inset: 4,
        rtl: false,
        locked: true,
        reduced: false,
        white: 0.5,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 256,
                height: 96,
                child: SlideMembraneVisual(
                  motion: motion,
                  track: const Color(0x0F000000),
                  fill: const Color(0xFF171717),
                  ink: const Color(0xFFFFFFFF),
                  surface: const Color(0xFFECECEE),
                  material: null,
                  captureToken: 0,
                  captureLabel: true,
                  success: false,
                  child: const Text('Sending'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      final surface = tester
          .widgetList<DropletSurface>(find.byType(DropletSurface))
          .where((s) => s.source != null)
          .single;
      final mat = surface.material!;
      expect(mat.blurSigma, 10);
      expect(mat.optics.face, isNotNull);
      expect(mat.optics.face!.share, closeTo(0.5, 1e-6));
      // engine.ts:2186: refraction.frost is color cover (uTint), not uFrostBlur.
      expect(mat.tint.a, closeTo(0.5, 1e-6));
      expect(mat.optics.frostMix, 0);
      expect(mat.optics.dispersion, closeTo(0.06, 1e-6));
    },
  );

  testWidgets(
    'continuous 2000ms shimmer wraps independently of hint and avoids control rebuilds',
    (tester) async {
      final controller = DropletActionController();
      addTearDown(controller.dispose);
      Future<void> build({
        bool shimmer = true,
        bool hint = false,
        bool ticker = true,
        bool reduced = false,
        Future<void> Function()? onConfirm,
      }) => tester.pumpWidget(
        MaterialApp(
          home: TickerMode(
            enabled: ticker,
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 256,
                    child: DropletSlideToConfirm(
                      height: 96,
                      controller: controller,
                      shimmer: shimmer,
                      hint: hint,
                      onConfirm: onConfirm,
                      child: const Text('Send'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      double readPhase() {
        final vlb = tester.widget<ValueListenableBuilder<double>>(
          find.descendant(
            of: find.byType(SlideMembraneVisual),
            matching: find.byType(ValueListenableBuilder<double>),
          ),
        );
        return vlb.valueListenable.value;
      }

      await build(onConfirm: () async {});
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isTrue);
      // Sample phase at 500 ms, 1000 ms, and 2500 ms (wrapping modulo 2000 ms).
      await tester.pump(const Duration(milliseconds: 500));
      final p500 = readPhase();
      expect(p500, closeTo(0.25, 0.05));
      await tester.pump(const Duration(milliseconds: 500));
      final p1000 = readPhase();
      expect(p1000, closeTo(0.50, 0.05));

      final counts = await countRebuilds(() async {
        for (var i = 0; i < 15; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      });
      final p2500 = readPhase();
      expect(p2500, closeTo(0.25, 0.05));
      expect(counts['DropletSlideToConfirm'] ?? 0, 0);
      expect(counts['SlideMembraneVisual'] ?? 0, 0);
      expect(counts['Text'] ?? 0, 0);
      expect(counts['DropletSurface'] ?? 0, 0);

      // Unlike hint, tapping the thumb must NOT stop continuous shimmer.
      await tester.tapAt(tester.getCenter(find.byKey(_thumb)));
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      // Disabled, reduced, TickerMode off, and shimmer:false stop cleanly.
      await build(onConfirm: () async {}, ticker: false);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);

      await build(onConfirm: () async {}, reduced: true);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);

      await build(onConfirm: null);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);

      await build(onConfirm: () async {}, shimmer: false);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);

      // TickerMode re-enable restarts continuous shimmer cleanly.
      await build(onConfirm: () async {}, ticker: true);
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));

      // Failed phase suppresses shimmer (upstream glass-slide-to-confirm.tsx:266).
      await build(
        onConfirm: () async => throw StateError('fail'),
        shimmer: true,
      );
      await tester.pump();
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await controller.run(
        operation: () async => throw StateError('fail'),
        onError: (_, _) {},
      );
      await tester.pumpAndSettle();
      expect(controller.value.phase, DropletActionPhase.failed);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'hint timer stops when hidden or disabled and resumes when re-enabled',
    (tester) async {
      final controller = DropletActionController();
      addTearDown(controller.dispose);
      var ticks = 0;
      Widget app({bool hint = true, bool enabled = true}) => MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: false),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 320,
                child: DropletSlideToConfirm(
                  controller: controller,
                  shimmer: false,
                  hint: hint,
                  onConfirm: enabled ? () async {} : null,
                  material: const DropletMaterial.solid(Colors.white),
                  child: const Text('Send'),
                ),
              ),
            ),
          ),
        ),
      );
      try {
        await runZoned(
          () async {
            await tester.pumpWidget(app());
            await tester.pump();
            await tester.pumpWidget(app(hint: false));
            ticks = 0;
            await tester.pump(const Duration(seconds: 5));
            expect(ticks, 0);

            await tester.pumpWidget(app());
            await tester.pump(const Duration(seconds: 4));
            expect(ticks, 0);
            await tester.pump(const Duration(milliseconds: 200));
            expect(ticks, 1);

            await tester.pumpWidget(app(enabled: false));
            ticks = 0;
            await tester.pump(const Duration(seconds: 5));
            expect(ticks, 0);
            await tester.pumpWidget(const SizedBox.shrink());
          },
          zoneSpecification: ZoneSpecification(
            createPeriodicTimer: (_, parent, zone, duration, callback) =>
                parent.createPeriodicTimer(zone, duration, (timer) {
                  if (duration == const Duration(milliseconds: 4200)) ticks++;
                  callback(timer);
                }),
          ),
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  test('shimmer band geometry matches source spread=2px * text.length and ±75% reach', () {
    // Upstream SHIMMER = { seconds: 2, spread: 2, reach: 75 }, bandOf(text.length).
    expect(kSlideShimmerSpread, 2.0);
    expect(kSlideShimmerReach, 0.75);
    expect(shimmerBandHalfWidth(16, 120), 32.0);
    // Matches JS UTF-16 String.length: 'Send 🚀'.length === 7 -> half-band 14px.
    expect('Send 🚀'.length, 7);
    expect(shimmerBandHalfWidth('Send 🚀'.length, 120), 14.0);
    expect(shimmerBandHalfWidth(0, 120), isNull);
    expect(shimmerBandHalfWidth(-2, 120), isNull);
    expect(shimmerBandHalfWidth(null, 120), closeTo(28.8, 1e-9));
    expect(shimmerBandHalfWidth(10, 0), isNull);

    // Full-opacity source lit ink colors (glass-slide-to-confirm.tsx:1175).
    expect(shimmerLitColor(Brightness.light), const Color(0xFF000000));
    expect(shimmerLitColor(Brightness.dark), const Color(0xFFFFFFFF));

    // ±75% of label width around center (0.5 * W) -> [-0.25*W, +1.25*W].
    expect(shimmerBandCenter(200, 0.0), closeTo(-50.0, 1e-9));
    expect(shimmerBandCenter(200, 0.25), closeTo(25.0, 1e-9));
    expect(shimmerBandCenter(200, 0.5), closeTo(100.0, 1e-9));
    expect(shimmerBandCenter(200, 0.75), closeTo(175.0, 1e-9));
    expect(shimmerBandCenter(200, 1.0), closeTo(250.0, 1e-9));

    // RTL mirrors symmetrically around label center.
    expect(shimmerBandCenter(200, 0.0, rtl: true), closeTo(250.0, 1e-9));
    expect(shimmerBandCenter(200, 0.25, rtl: true), closeTo(175.0, 1e-9));
    expect(shimmerBandCenter(200, 0.5, rtl: true), closeTo(100.0, 1e-9));
    expect(shimmerBandCenter(200, 1.0, rtl: true), closeTo(-50.0, 1e-9));
  });

  testWidgets(
    'DropletSlideToConfirm passes UTF-16 length and uses source dim colors when shimmering',
    (tester) async {
      for (final brightness in Brightness.values) {
        for (final shimmer in [true, false]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: DropletBrightness(
                brightness: brightness,
                child: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 256,
                      child: DropletSlideToConfirm(
                        height: 96,
                        shimmer: shimmer,
                        onConfirm: () async {},
                        child: const Text('Send 🚀'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(_visual(tester).shimmerLetters, 7);
          final labelStyle = DefaultTextStyle.of(
            tester.element(find.text('Send 🚀')),
          ).style;
          final expected = shimmer
              ? (brightness == Brightness.dark
                    ? const Color(0xFF737373)
                    : const Color(0xFFA3A3A3))
              : (brightness == Brightness.dark
                    ? const Color(0xFFD4D4D4)
                    : const Color(0xFF525252));
          expect(labelStyle.color, expected);
        }
      }
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'held lens optical source applies shimmer band only when press > 0.05 ($brightness)',
      (tester) async {
        final shimmer = ValueNotifier<double>(0.5);
        addTearDown(shimmer.dispose);
        final baseColor = brightness == Brightness.dark
            ? const Color(0xFF737373)
            : const Color(0xFFA3A3A3);

        Widget host(double press) => MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: DropletBrightness(
            brightness: brightness,
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 320,
                  height: 56,
                  child: SlideMembraneVisual(
                    motion: SlideMembraneMotion(
                      progress: 0,
                      tail: 0,
                      press: press,
                      membrane: 0,
                      collapse: 0,
                      velocity: 0,
                      thumb: 48,
                      inset: 4,
                      rtl: false,
                      locked: false,
                      reduced: false,
                    ),
                    track: const Color(0x0F000000),
                    fill: const Color(0xFF171717),
                    ink: const Color(0xFFFFFFFF),
                    surface: const Color(0xFFECECEE),
                    material: null,
                    captureToken: 0,
                    captureLabel: true,
                    success: false,
                    shimmerListenable: shimmer,
                    shimmerLetters: 10,
                    child: Text(
                      'MMMMMMMMMM',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: baseColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        DropletSurface opticalSurface() => tester
            .widgetList<DropletSurface>(find.byType(DropletSurface))
            .where((s) => s.source != null)
            .single;

        // Resting thumb (press == 0) and press == 0.05 boundary: shimmer must
        // NOT regenerate _sourceImage (upstream glinting requires press.x > 0.05).
        await tester.pumpWidget(host(0));
        await tester.pump();
        await tester.pump();
        final restImage = opticalSurface().source!.image;
        shimmer.value = 0.0;
        await tester.pump();
        expect(identical(opticalSurface().source!.image, restImage), isTrue);

        await tester.pumpWidget(host(0.05));
        await tester.pump();
        final boundaryImage = opticalSurface().source!.image;
        shimmer.value = 0.5;
        await tester.pump();
        expect(
          identical(opticalSurface().source!.image, boundaryImage),
          isTrue,
        );

        // Held clear lens (press == 1.0 > 0.05): shimmer band must update the
        // optical source bitmap with source polarity (dark band in light mode,
        // bright band in dark mode).
        shimmer.value = 0.0;
        await tester.pumpWidget(host(1.0));
        await tester.pump();
        final offSource = opticalSurface().source!;
        final offBytes = await tester.runAsync(
          () => offSource.image.toByteData(format: ui.ImageByteFormat.rawRgba),
        );
        expect(offBytes, isNotNull);

        final counts = await countRebuilds(() async {
          shimmer.value = 0.5;
          await tester.pump();
        });
        expect(counts['SlideMembraneVisual'] ?? 0, 0);
        expect(counts['Text'] ?? 0, 0);

        final centerSource = opticalSurface().source!;
        expect(identical(centerSource.image, offSource.image), isFalse);
        final centerBytes = await tester.runAsync(
          () =>
              centerSource.image.toByteData(format: ui.ImageByteFormat.rawRgba),
        );
        expect(centerBytes, isNotNull);

        final w = centerSource.image.width;
        final h = centerSource.image.height;
        int sumLuma(ByteData data, int x0, int x1, int y0, int y1) {
          var total = 0;
          for (var y = y0; y < y1; y++) {
            for (var x = x0; x < x1; x++) {
              final i = (y * w + x) * 4;
              total +=
                  data.getUint8(i) +
                  data.getUint8(i + 1) +
                  data.getUint8(i + 2);
            }
          }
          return total;
        }

        final midX0 = (w * 0.40).round();
        final midX1 = (w * 0.60).round();
        final midY0 = (h * 0.42).round();
        final midY1 = (h * 0.58).round();
        final offCenter = sumLuma(offBytes!, midX0, midX1, midY0, midY1);
        final onCenter = sumLuma(centerBytes!, midX0, midX1, midY0, midY1);
        if (brightness == Brightness.dark) {
          expect(
            onCenter,
            greaterThan(offCenter),
            reason: 'Dark mode white shimmer band at t=0.5 must brighten label glyphs.',
          );
        } else {
          expect(
            onCenter,
            lessThan(offCenter),
            reason: 'Light mode black shimmer band at t=0.5 must darken label glyphs.',
          );
        }

        // Bed/matte pixels outside the label box must stay completely identical.
        expect(
          sumLuma(centerBytes, 4, 24, 4, 24),
          sumLuma(offBytes, 4, 24, 4, 24),
        );
      },
    );
  }
}
