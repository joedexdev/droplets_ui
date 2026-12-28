import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_action_geometry.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(240, 48);

void main() {
  test(
    'upstream full-sized drop pulls back, then merges through a real neck',
    () {
      DropletActionGeometry at(
        double t, {
        bool rtl = false,
        double closing = 1,
      }) => DropletActionGeometry(
        size: _size,
        apart: t,
        closing: closing,
        rtl: rtl,
      );
      final idle = at(1);
      final idleBody = idle.geometry.shapes.first.bounds;
      final idleDrop = idle.geometry.shapes.last.bounds;
      expect(idleDrop.width, idleBody.height);
      expect(idleDrop.height, idleBody.height);
      expect(
        idleDrop.left - idleBody.right,
        closeTo(idleBody.height * .25, 1e-9),
      );
      expect(idle.geometry.smoothness, 0);
      expect(
        idle.geometry.contains(
          Offset((idleBody.right + idleDrop.left) / 2, 24),
        ),
        isFalse,
      );
      final neck = at(.83);
      final body = neck.geometry.shapes.first;
      final drop = neck.geometry.shapes.last;
      expect(drop.bounds.width, idleDrop.width);
      expect(body.bounds.width, greaterThan(idleBody.width));
      expect(body.bounds.right, lessThan(drop.bounds.left));
      final gap = Offset((body.bounds.right + drop.bounds.left) / 2, 24);
      expect(body.distanceTo(gap), greaterThan(0));
      expect(drop.distanceTo(gap), greaterThan(0));
      expect(neck.geometry.distanceTo(gap), lessThan(0));
      expect(neck.contour(_size).contains(gap), isTrue);
      final mirrored = at(.83, rtl: true);
      expect(
        mirrored.geometry.distanceTo(Offset(_size.width - gap.dx, gap.dy)),
        closeTo(neck.geometry.distanceTo(gap), 1e-9),
      );
      final merged = at(0);
      expect(merged.geometry.shapes, hasLength(1));
      expect(merged.geometry.smoothness, 0);
      expect(merged.geometry.shapes.first.bounds.width, 236);
      expect(merged.geometry.opticalFrame, Offset.zero & _size);
      expect(merged.contour(_size).contains(gap), isTrue);
    },
  );

  test('bounded contour matches the common SDF away from subpixel edges', () {
    for (final rtl in [false, true]) {
      for (final t in [0.0, .001, .06, .25, .55, .8, .83, .9, 1.0, 1.06]) {
        for (final closing in [0.0, 1.0]) {
          final shape = DropletActionGeometry(
            size: _size,
            apart: t,
            closing: closing,
            rtl: rtl,
          );
          final path = shape.contour(_size);
          for (var x = 2.0; x < 238; x += 3) {
            for (var y = 2.0; y < 46; y += 3) {
              final p = Offset(x, y),
                  d = shape.geometry.distanceTo(Offset(x, y));
              // Polygon tolerance, excluding AA/near-tangent endpoints.
              if (d.abs() > 1.5) {
                expect(
                  path.contains(p),
                  d < 0,
                  reason: 't=$t closing=$closing rtl=$rtl p=$p d=$d',
                );
              }
            }
          }
        }
      }
    }
  });

  testWidgets(
    'no-source fallback retains duplicate prevention and reduced motion',
    (tester) async {
      final first = Completer<void>();
      var calls = 0;
      Widget host(int reset) => MaterialApp(
        home: Center(
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: DropletActionButton(
              resetKey: reset,
              material: DropletMaterial.clear,
              semanticLabel: 'Run action',
              style: const DropletButtonStyle(
                fixedSize: WidgetStatePropertyAll(_size),
              ),
              onPressed: () {
                calls++;
                return first.future;
              },
              child: const Text('Run'),
            ),
          ),
        ),
      );
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(host(0));
        expect(find.byType(DropletCohesionSurface), findsNothing);
        expect(find.byType(DropletSurface), findsNothing);
        final native = find.byType(DropletActionTarget);
        final original = tester.getRect(native);
        final oldCallback = tester
            .widget<DropletActionTarget>(native)
            .onPressed!;
        oldCallback();
        oldCallback();
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(find.text('Working…'), findsOneWidget);
        expect(tester.getRect(native), original);
        expect(find.byType(DropletCohesionSurface), findsNothing);
        await tester.pumpWidget(host(1));
        expect(tester.widget<DropletActionTarget>(native).onPressed, isNull);
        first.complete();
        await tester.pumpAndSettle();
        expect(find.text('Run'), findsOneWidget);
        expect(find.bySemanticsLabel('Run action'), findsOneWidget);
        expect(tester.widget<DropletActionTarget>(native).onPressed, isNotNull);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
      }
    },
  );
}
