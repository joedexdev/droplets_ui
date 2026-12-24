import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

void main() {
  test('optical duration and fallback direction use the pinned wave field', () {
    for (final direction in PageWaveFrom.values) {
      final field = PageWaveField(
        width: 200,
        height: 100,
        origin: (x: 100, y: 50),
        from: direction,
      );
      final transition = LiquidSweepTransition.optical(
        animation: const AlwaysStoppedAnimation(.5),
        field: field,
        textures: null,
        child: const SizedBox.expand(),
      );
      expect(transition.from.name, direction.name);
      expect(
        LiquidSweepTransition.opticalDuration(field),
        Duration(milliseconds: direction == .center ? 3930 : 3120),
      );
    }
  });

  testWidgets(
    'missing explicit lease keeps the native fallback input contract',
    (tester) async {
      final animation = AnimationController(vsync: tester)..value = .5;
      final key = GlobalKey();
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      var incoming = 0, outgoing = 0;
      final field = PageWaveField(
        width: 200,
        height: 100,
        origin: (x: 0, y: 50),
        from: .left,
      );
      Widget host({bool reduced = false}) => Directionality(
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
                    onTap: () => outgoing++,
                  ),
                  LiquidSweepTransition.optical(
                    animation: animation,
                    field: field,
                    textures: null,
                    child: Focus(
                      focusNode: focus,
                      child: Semantics(
                        label: 'Incoming',
                        child: GestureDetector(
                          key: key,
                          behavior: HitTestBehavior.opaque,
                          onTap: () => incoming++,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      Path clip() => tester
          .widget<ClipPath>(find.byType(ClipPath))
          .clipper!
          .getClip(const Size(200, 100));
      try {
        await tester.pumpWidget(host());
        final element = key.currentContext;
        expect(find.byType(LiquidSweepSurface), findsNothing);
        expect(clip().getBounds(), const Rect.fromLTWH(0, 0, 100, 100));
        expect(find.semantics.byLabel('Incoming').evaluate(), isEmpty);
        expect(focus.canRequestFocus, isFalse);
        await tester.tapAt(tester.getCenter(find.byKey(key)));
        expect((incoming, outgoing), (0, 1));
        animation.value = .25;
        await tester.pump();
        expect(clip().getBounds().width, 50);
        await tester.pumpWidget(host(reduced: true));
        expect(clip().getBounds().width, 200);
        expect(animation.value, .25);
        expect(focus.canRequestFocus, isTrue);
        expect(find.semantics.byLabel('Incoming').evaluate(), hasLength(1));
        await tester.tapAt(tester.getCenter(find.byKey(key)));
        expect((incoming, outgoing), (1, 1));
        await tester.pumpWidget(host());
        animation.value = 1;
        await tester.pump();
        expect(key.currentContext, same(element));
        expect(find.semantics.byLabel('Incoming').evaluate(), hasLength(1));
        animation.value = .25;
        await tester.pump();
        expect(find.semantics.byLabel('Incoming').evaluate(), isEmpty);
        expect(focus.canRequestFocus, isFalse);
        await tester.tapAt(tester.getCenter(find.byKey(key)));
        expect((incoming, outgoing), (1, 2));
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
}
