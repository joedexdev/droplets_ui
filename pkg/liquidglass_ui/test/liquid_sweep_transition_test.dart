import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(
  Animation<double> animation,
  Widget child, {
  LiquidSweepFrom from = .left,
  AlignmentGeometry origin = Alignment.center,
  bool reduced = false,
  VoidCallback? onBackgroundTap,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Center(
      child: SizedBox(
        width: 200,
        height: 100,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onBackgroundTap,
              child: const ColoredBox(color: Color(0xFF000000)),
            ),
            LiquidSweepTransition(
              animation: animation,
              from: from,
              origin: origin,
              child: child,
            ),
          ],
        ),
      ),
    ),
  ),
);

Path _clip(WidgetTester tester) {
  final clip = tester.widget<ClipPath>(
    find.descendant(
      of: find.byType(LiquidSweepTransition),
      matching: find.byType(ClipPath),
    ),
  );
  return clip.clipper!.getClip(const Size(200, 100));
}

void main() {
  testWidgets('all directional and radial sweeps reveal actual bounded paths', (
    tester,
  ) async {
    const child = ColoredBox(color: Color(0xFFFFFFFF));
    for (final (direction, expected) in [
      (LiquidSweepFrom.top, const Rect.fromLTWH(0, 0, 200, 50)),
      (LiquidSweepFrom.bottom, const Rect.fromLTWH(0, 50, 200, 50)),
      (LiquidSweepFrom.left, const Rect.fromLTWH(0, 0, 100, 100)),
      (LiquidSweepFrom.right, const Rect.fromLTWH(100, 0, 100, 100)),
    ]) {
      await tester.pumpWidget(
        _host(const AlwaysStoppedAnimation(.5), child, from: direction),
      );
      expect(_clip(tester).getBounds(), expected);
    }
    await tester.pumpWidget(
      _host(
        const AlwaysStoppedAnimation(.5),
        child,
        from: .center,
        origin: Alignment.topLeft,
      ),
    );
    final radial = _clip(tester);
    expect(radial.contains(const Offset(10, 10)), isTrue);
    expect(radial.contains(const Offset(180, 90)), isFalse);
    await tester.pumpWidget(_host(const AlwaysStoppedAnimation(0.0), child));
    expect(_clip(tester).contains(const Offset(10, 10)), isFalse);
    await tester.pumpWidget(_host(const AlwaysStoppedAnimation(1.0), child));
    expect(_clip(tester).getBounds(), const Rect.fromLTWH(0, 0, 200, 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'interruption preserves child, partial reveal never captures input',
    (tester) async {
      final animation = AnimationController(vsync: tester);
      final key = GlobalKey();
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      var incoming = 0, outgoing = 0;
      final child = Focus(
        focusNode: focus,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          onTap: () => incoming++,
          child: Semantics(
            label: 'Incoming action',
            child: const ColoredBox(color: Color(0xFFFFFFFF)),
          ),
        ),
      );
      try {
        await tester.pumpWidget(
          _host(animation, child, onBackgroundTap: () => outgoing++),
        );
        final element = key.currentContext;
        final location = tester.getCenter(find.byKey(key));
        animation.value = .6;
        await tester.pump();
        await tester.tapAt(location);
        expect(incoming, 0);
        expect(outgoing, 1);
        expect(focus.canRequestFocus, isFalse);
        expect(find.bySemanticsLabel('Incoming action'), findsNothing);
        animation.value = .2;
        await tester.pump();
        expect(_clip(tester).getBounds().width, closeTo(40, .001));
        expect(key.currentContext, same(element));
        animation.value = 1;
        await tester.pump();
        await tester.tapAt(location);
        expect(incoming, 1);
        expect(focus.canRequestFocus, isTrue);
        expect(find.bySemanticsLabel('Incoming action'), findsOneWidget);
        expect(key.currentContext, same(element));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        animation.dispose();
        focus.dispose();
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'reduced motion reveals immediately, without disabling caller animation',
    (tester) async {
      final animation = AnimationController(vsync: tester)..value = .25;
      var taps = 0;
      try {
        await tester.pumpWidget(
          _host(
            animation,
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
            ),
            reduced: true,
          ),
        );
        expect(_clip(tester).getBounds(), const Rect.fromLTWH(0, 0, 200, 100));
        expect(animation.value, .25);
        await tester.tapAt(
          tester.getCenter(find.byType(LiquidSweepTransition)),
        );
        expect(taps, 1);
        animation.value = 0;
        await tester.pump();
        expect(_clip(tester).contains(const Offset(10, 10)), isFalse);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        animation.dispose();
      }
    },
  );

  testWidgets(
    'sweep composes with PageRouteBuilder and reverses without input leak',
    (tester) async {
      var rootTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () {
                  rootTaps++;
                  Navigator.of(context).push<void>(
                    PageRouteBuilder<void>(
                      pageBuilder: (context, _, _) => Center(
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Back'),
                        ),
                      ),
                      transitionsBuilder:
                          (context, animation, secondaryAnimation, child) =>
                              LiquidSweepTransition(
                                animation: animation,
                                child: child,
                              ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(rootTaps, 1);
      expect(find.text('Back'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Back'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
      expect(rootTaps, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
