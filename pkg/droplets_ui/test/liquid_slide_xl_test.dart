import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_slide_membrane.dart';
import 'package:material_ui/material_ui.dart';

const _thumb = ValueKey('slide-confirm-thumb');
const _successColor = Color(0xFF171717);

Widget _host({
  required Future<void> Function() confirm,
  double height = 56,
  bool fill = true,
  bool mirror = false,
  bool endpoint = false,
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Directionality(
        textDirection: direction,
        child: SizedBox(
          width: 256,
          child: DropletSlideToConfirm(
            height: height,
            fill: fill,
            mirror: mirror,
            fillColor: _successColor,
            onConfirm: confirm,
            confirmOnReachEnd: endpoint,
            resetAfter: const Duration(milliseconds: 2600),
            contentBuilder: (context, state, child) {
              if (state.isRunning) return const Text('Sending');
              if (state.isCompleted) return const Text('Sent');
              return child;
            },
            motion: DropletMotion.none,
            child: const Text('Send'),
          ),
        ),
      ),
    ),
  ),
);

SlideMembraneVisual _visual(WidgetTester tester) =>
    tester.widget<SlideMembraneVisual>(find.byType(SlideMembraneVisual));

void main() {
  testWidgets('default geometry and options remain unchanged', (tester) async {
    await tester.pumpWidget(_host(confirm: () async {}));
    expect(
      tester.getSize(find.byType(DropletSlideToConfirm)),
      const Size(256, 56),
    );
    expect(tester.getSize(find.byKey(_thumb)), const Size.square(48));
    final widget = tester.widget<DropletSlideToConfirm>(
      find.byType(DropletSlideToConfirm),
    );
    expect(widget.confirmOnReachEnd, isFalse);
    expect(widget.confirmOnFastFlick, isFalse);
    expect(_visual(tester).paintTravelFill, isTrue);
    expect(_visual(tester).mirror, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final direction in TextDirection.values) {
    testWidgets(
      'XL bare track retains input safety and success color ($direction)',
      (tester) async {
        var calls = 0;
        final request = Completer<void>();
        await tester.pumpWidget(
          _host(
            height: 96,
            fill: false,
            mirror: true,
            direction: direction,
            confirm: () {
              calls++;
              return request.future;
            },
          ),
        );
        final track = find.byType(DropletSlideToConfirm);
        expect(tester.getSize(track), const Size(256, 96));
        expect(tester.getSize(find.byKey(_thumb)), const Size.square(88));
        final trackRect = tester.getRect(track);
        final start = tester.getCenter(find.byKey(_thumb));
        final sign = direction == TextDirection.rtl ? -1.0 : 1.0;
        expect(
          (start.dx - (sign > 0 ? trackRect.left : trackRect.right)).abs(),
          48,
        );
        expect(_visual(tester).paintTravelFill, isFalse);
        expect(_visual(tester).mirror, isTrue);
        expect(_visual(tester).fill, _successColor);

        // Exact XL travel = 256 - 88 - 2*4 = 160. A bare track and
        // mirror availability must never alter the confirmation threshold.
        final drag = await tester.startGesture(start);
        await drag.moveBy(Offset(sign * 25, 0));
        await drag.moveTo(start + Offset(sign * 160, 0));
        await tester.pump();
        expect(_visual(tester).motion.progress, 1);
        expect(calls, 0);
        await drag.up();
        await tester.pump();
        expect(calls, 1);
        expect(find.text('Sending'), findsOneWidget);
        expect(_visual(tester).motion.locked, isTrue);

        request.complete();
        await tester.pumpAndSettle();
        expect(find.text('Sent'), findsOneWidget);
        expect(_visual(tester).success, isTrue);
        expect(
          find.descendant(
            of: find.byType(SlideMembraneVisual),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).color == _successColor,
            ),
          ),
          findsOneWidget,
          reason: 'Bare travel must not erase the opaque success disc',
        );
        await tester.pump(const Duration(milliseconds: 2600));
        await tester.pumpAndSettle();
        expect(find.text('Send'), findsOneWidget);
        expect(_visual(tester).motion.progress, 0);
        expect(calls, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('changing XL size during a gesture invalidates confirmation', (
    tester,
  ) async {
    var calls = 0;
    Future<void> confirm() async {
      calls++;
    }

    await tester.pumpWidget(
      _host(confirm: confirm, height: 96, endpoint: true),
    );
    final start = tester.getCenter(find.byKey(_thumb));
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(25, 0));
    await tester.pump();
    await tester.pumpWidget(
      _host(confirm: confirm, height: 56, endpoint: true),
    );
    await drag.moveBy(const Offset(300, 0));
    await drag.up();
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(_visual(tester).motion.progress, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
