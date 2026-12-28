import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const _size = Size(240, 180);
final _field = PageGatherField(
  viewportWidth: _size.width,
  viewportHeight: _size.height,
  origin: (x: 120, y: 90),
  span: 120,
);

Future<ui.Image> _image(Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(color, BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(240, 180);
  } finally {
    picture.dispose();
  }
}

DropletGatherTransitionSource _source(
  ui.Image image, {
  double logicalWidth = 240,
  Rect? region,
}) => DropletGatherTransitionSource(
  image: DropletImageSource(image, rect: region),
  metadata: PageOpticalSource(
    identity: Object(),
    logicalWidth: logicalWidth,
    logicalHeight: 180,
    pixelWidth: 240,
    pixelHeight: 180,
  ),
);

void main() {
  testWidgets('Gather samples pinned timeline and reverses without remount', (
    tester,
  ) async {
    final image = (await tester.runAsync(
      () => _image(const Color(0xFF123456)),
    ))!;
    final second = (await tester.runAsync(
      () => _image(const Color(0xFF654321)),
    ))!;
    final source = _source(image);
    final replacement = _source(second);
    final animation = AnimationController(
      vsync: tester,
      duration: DropletAnimatedGather.referenceDuration,
    );
    final focus = FocusNode();
    final childKey = GlobalKey();
    final semantics = tester.ensureSemantics();
    var taps = 0;
    var firstReleased = false;
    Widget host(
      DropletGatherTransitionSource? source, {
      bool reduced = false,
      bool enabled = true,
      bool constrained = false,
    }) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: DropletTheme(
          data: const DropletThemeData(),
          child: Center(
            child: SizedBox(
              width: constrained ? 200 : _size.width,
              height: _size.height,
              child: DropletAnimatedGather(
                animation: animation,
                field: _field,
                source: source,
                enabled: enabled,
                child: Focus(
                  focusNode: focus,
                  child: Semantics(
                    label: 'Live page',
                    button: true,
                    child: GestureDetector(
                      key: childKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: () => taps++,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final gather = find.byType(DropletGatherSurface);
    PageGatherFrame? frame() =>
        tester.widget<DropletGatherSurface>(gather).frame;
    Future<void> seek(int ms) async {
      animation.value = ms / 1460;
      await tester.pump();
    }

    void checkFrame(int ms) {
      final expected = PageGatherFrame.at(
        Duration(milliseconds: ms),
        _field.reach,
      )!;
      final actual = frame()!;
      expect(actual.gather, expected.gather);
      expect(actual.haze, expected.haze);
      expect(actual.front, expected.front);
      expect(actual.ring, expected.ring);
    }

    try {
      await tester.pumpWidget(host(source));
      expect(frame(), isNull);
      final element = childKey.currentContext;
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      image.dispose();
      firstReleased = true;
      for (final ms in [180, 360, 580, 900, 580, 360, 180]) {
        await seek(ms);
        checkFrame(ms);
        expect(childKey.currentContext, same(element));
      }
      expect(find.bySemanticsLabel('Live page'), findsOneWidget);
      await tester.tap(find.byKey(childKey));
      expect(taps, 1);
      expect(focus.hasFocus, isTrue);
      await seek(1460);
      expect(frame(), isNull);
      await seek(0);
      expect(frame(), isNull);
      // Actual AnimationController forward/reverse notifications use the
      // same public mapping; no independent transition ticker.
      animation.forward();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 360));
      expect(frame()!.gather, closeTo(1, .0001));
      animation.reverse();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(frame()!.gather, closeTo(.25, .0001));
      animation.stop();
      await tester.pumpWidget(host(source, reduced: true));
      expect(frame(), isNull);
      await tester.pumpWidget(host(source, enabled: false));
      expect(frame(), isNull);
      await tester.pumpWidget(host(replacement));
      checkFrame(180);
      expect(
        tester.widget<DropletGatherSurface>(gather).source.image.width,
        240,
      );
      await tester.pumpWidget(host(_source(second, logicalWidth: 241)));
      expect(gather, findsNothing);
      await tester.pumpWidget(
        host(_source(second, region: const Rect.fromLTWH(-1, 0, 240, 180))),
      );
      expect(gather, findsNothing);
      await tester.pumpWidget(host(replacement, constrained: true));
      expect(gather, findsNothing);
      await tester.pumpWidget(host(null));
      expect(gather, findsNothing);
      expect(childKey.currentContext, same(element));
      expect(focus.hasFocus, isTrue);
      await tester.tap(find.byKey(childKey));
      expect(taps, 2);
      expect(tester.takeException(), isNull);
      // Unmount must not dispose the caller's animation or replacement.
      await tester.pumpWidget(const SizedBox.shrink());
      animation.value = .5;
      expect(animation.value, .5);
      expect(second.width, 240);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      animation.dispose();
      focus.dispose();
      semantics.dispose();
      if (!firstReleased) image.dispose();
      second.dispose();
    }
  });
}
