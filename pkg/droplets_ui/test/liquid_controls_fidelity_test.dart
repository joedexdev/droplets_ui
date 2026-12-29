import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_reference_track.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Directionality(textDirection: direction, child: child),
        ),
      ),
    );

ReferenceControlGlass _glass(WidgetTester tester) =>
    tester.widget<ReferenceControlGlass>(find.byType(ReferenceControlGlass));

BoxShadow _lensShadow(WidgetTester tester) {
  for (final box in tester.widgetList<DecoratedBox>(
    find.byType(DecoratedBox),
  )) {
    final decoration = box.decoration;
    if (decoration is BoxDecoration &&
        decoration.boxShadow != null &&
        decoration.boxShadow!.isNotEmpty) {
      return decoration.boxShadow!.first;
    }
  }
  fail('Expected a lens BoxShadow');
}

void main() {
  testWidgets('switch press starts at pointer down, not the tap deadline', (
    tester,
  ) async {
    final calls = <bool>[];
    await tester.pumpWidget(
      _host(DropletSwitch(value: false, onChanged: calls.add)),
    );
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(DropletSwitch)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(_glass(tester).press, greaterThan(.2));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(_glass(tester).press, 0);
    expect(calls, isEmpty);
  });

  testWidgets('switch drag tracks from pointer down after 3 px and does not '
      'turn a slow sub-slop drag into a tap', (tester) async {
    final calls = <bool>[];
    await tester.pumpWidget(
      _host(DropletSwitch(value: false, onChanged: calls.add)),
    );
    await tester.pumpAndSettle();
    final restCenter = _glass(tester).lens.center.dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(DropletSwitch)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_glass(tester).lens.center.dx, closeTo(restCenter, 1e-6));

    // 8 px is below Flutter's 18 px drag slop, above upstream's 3 px
    // pointermove threshold, and left of the 0.5 release fraction.
    await gesture.moveBy(const Offset(8, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_glass(tester).lens.center.dx, closeTo(restCenter + 8, .01));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(_glass(tester).lens.center.dx, closeTo(restCenter, 1e-6));
  });

  testWidgets('slider press opens on pointer down; thumb drag is relative '
      'while a far track press jumps and cancels back', (tester) async {
    final changes = <double>[];
    final starts = <double>[];
    final ends = <double>[];
    double value = .5;
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, setState) {
            return SizedBox(
              width: 240,
              child: DropletSlider(
                value: value,
                onChanged: (next) {
                  changes.add(next);
                  setState(() => value = next);
                },
                onChangeStart: starts.add,
                onChangeEnd: ends.add,
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final slider = find.byType(DropletSlider);
    final rect = tester.getRect(slider);
    final unit = 12 / 32;
    final thumbCenter = Offset(rect.left + 120, rect.center.dy);
    expect(_glass(tester).lens.center.dx, closeTo(120, 1e-6));

    // Press inside the optical thumb, 20 px right of its centre.
    final thumb = await tester.startGesture(thumbCenter + const Offset(20, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(changes, isEmpty);
    expect(starts, [.5]);
    expect(_glass(tester).press, greaterThan(.8));
    expect(_glass(tester).lens.width, greaterThan(132 * unit));
    expect(
      _glass(tester).lens.center.dx,
      closeTo(120 - 22 * unit * _glass(tester).press.clamp(0.0, 1.0), .2),
    );

    // A 24 px drag from that off-centre press adds 24/240 to the value,
    // instead of jumping the thumb under the pointer at 164/240.
    await thumb.moveBy(const Offset(24, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(changes.last, closeTo(.6, 1e-6));
    expect(_glass(tester).lens.center.dx, closeTo(144 - 22 * unit, .1));
    await thumb.up();
    await tester.pumpAndSettle();
    expect(ends, [closeTo(.6, 1e-6)]);
    expect(value, closeTo(.6, 1e-6));

    // Far from the thumb (lens rest half-width 24.75 + 3 px margin): the
    // value jumps at pointerdown, before any release or drag.
    final far = await tester.startGesture(
      Offset(rect.left + 20, rect.center.dy),
    );
    expect(changes.last, closeTo(20 / 240, 1e-6));
    expect(starts.last, closeTo(.6, 1e-6));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_glass(tester).track.progress, closeTo(20 / 240, .01));
    // A cancelled press that never moved restores where it began.
    await far.cancel();
    await tester.pumpAndSettle();
    expect(changes.last, closeTo(.6, 1e-6));
    expect(ends.last, closeTo(.6, 1e-6));
    expect(value, closeTo(.6, 1e-6));
    expect(_glass(tester).track.progress, closeTo(.6, .01));
  });

  testWidgets('reference track lens shadow uses upstream clearance ramp', (
    tester,
  ) async {
    Future<double> alphaAt(double press) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(highContrast: true, devicePixelRatio: 1),
            child: Center(
              child: ReferenceControlGlass(
                size: const Size(240, 48),
                track: const ControlTrack(
                  rect: Rect.fromLTWH(0, 18, 240, 12),
                  inactive: Color(0xFFC6C5C9),
                  active: Color(0xFF3291FF),
                  progress: .5,
                  rtl: false,
                ),
                lens: const Rect.fromLTWH(95, 10, 50, 28),
                radius: 13,
                press: press,
                material: DropletMaterial.clear,
                surface: const Color(0xFFDEDFE2),
                bevel: 14,
                shadowSoftness: 12,
                shadowOffset: 8,
              ),
            ),
          ),
        ),
      );
      return _lensShadow(tester).color.a;
    }

    expect(await alphaAt(.5), closeTo(.12 * .775 * .5, 1e-6));
    expect(await alphaAt(1), closeTo(.12, 1e-6));
    expect(await alphaAt(.25), closeTo(.12 * .6625 * .25, 1e-6));
  });

  testWidgets('segmented uses reference label/icon palette, hover ink and '
      'blue visual-pill focus ring', (tester) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    final material = const DropletMaterial.solid(Color(0xFFFFFFFF));
    await tester.pumpWidget(
      _host(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: DropletSlidingSegmentedControl<String>(
            children: const {
              'a': Text('Alpha'),
              'b': Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.star, size: 16),
                  SizedBox(width: 6),
                  Text('Beta'),
                ],
              ),
              'c': Text('Gamma'),
            },
            groupValue: 'a',
            onValueChanged: (_) {},
            material: material,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Color textColor(String text) => tester
        .renderObject<RenderParagraph>(find.text(text))
        .text
        .style!
        .color!;
    Color iconColor() =>
        IconTheme.of(tester.element(find.byIcon(Icons.star))).color!;

    expect(textColor('Alpha'), const Color(0xFF171717));
    expect(textColor('Beta'), const Color(0xFF737373));
    expect(iconColor(), const Color(0xFF737373));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Beta')));
    await tester.pump();
    await tester.pump();
    expect(textColor('Beta'), const Color(0xFF171717));
    expect(iconColor(), const Color(0xFF171717));

    final radio = find.byType(RawRadio<String>).first;
    tester.widget<RawRadio<String>>(radio).focusNode.requestFocus();
    await tester.pump();
    final ring = find.byWidgetPredicate((widget) {
      if (widget is! DecoratedBox) return false;
      final decoration = widget.decoration;
      if (decoration is! ShapeDecoration) return false;
      final shape = decoration.shape;
      return shape is StadiumBorder &&
          shape.side.color == const Color(0xFF3291FF) &&
          shape.side.width == 2;
    });
    expect(ring, findsOneWidget);
    final ringRect = tester.getRect(ring);
    final radioRect = tester.getRect(radio);
    expect(ringRect.height, 32);
    expect(ringRect.width, closeTo(radioRect.width, .01));
    expect(radioRect.height, greaterThanOrEqualTo(48));
  });

  testWidgets('held press on another segment opens at the press x, not the '
      'option centre, and follows small pointer motion', (tester) async {
    final calls = <String?>[];
    await tester.pumpWidget(
      _host(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: DropletSlidingSegmentedControl<String>(
            children: const {
              'a': Text('Alpha'),
              'b': Text('Beta'),
              'c': Text('Gamma'),
            },
            groupValue: 'a',
            onValueChanged: calls.add,
            material: const DropletMaterial.solid(Color(0xFFFFFFFF)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final radios = find.byType(RawRadio<String>);
    final lensFinder = find.byType(DropletTabsOpticalLens);
    final origin = tester.getTopLeft(lensFinder).dx;
    final betaCenter = tester.getCenter(radios.at(1)).dx - origin;
    final press = betaCenter + 10;
    final gesture = await tester.startGesture(
      Offset(origin + press, tester.getCenter(radios.at(1)).dy),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    await tester.pump(const Duration(milliseconds: 16));
    Rect lensTarget() {
      final lens = tester.widget<DropletTabsOpticalLens>(lensFinder);
      return lens.target!;
    }

    expect(lensTarget().center.dx, closeTo(press, .01));
    expect(lensTarget().center.dx, greaterThan(betaCenter + 9));
    expect(lensTarget().height, 32);

    // Before the drag recognizer's 18 px slop, 5 px of motion still moves
    // the appeared lens with the pointer (GlassLens.tsx:599–617).
    await gesture.moveBy(const Offset(5, 0));
    await tester.pump();
    expect(lensTarget().center.dx, closeTo(press + 5, .01));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });

  testWidgets('held segment lens uses reference swell, optics and shadow', (
    tester,
  ) async {
    final calls = <String?>[];
    await tester.pumpWidget(
      _host(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: DropletSlidingSegmentedControl<String>(
            children: const {'a': Text('Alpha'), 'b': Text('Beta')},
            groupValue: 'a',
            onValueChanged: calls.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final radioWidth = tester
        .getSize(find.byType(RawRadio<String>).first)
        .width;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Alpha')),
    );
    DropletSurface? optical;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync<void>(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      final surfaces = tester.widgetList<DropletSurface>(
        find.byType(DropletSurface),
      );
      if (surfaces.length == 1 && !surfaces.single.material!.isSolid) {
        optical = surfaces.single;
        break;
      }
    }
    expect(optical, isNotNull, reason: 'captured optical lens should appear');
    await tester.pumpAndSettle();
    final surfaceFinder = find.byType(DropletSurface);
    optical = tester.widget<DropletSurface>(surfaceFinder);
    final size = tester.getSize(surfaceFinder);
    expect(size.height, closeTo(32 * 1.35, .02));
    expect(size.width, closeTo(radioWidth * 1.12, .02));
    final optics = optical.material!.optics;
    expect(optics.refraction, closeTo(37 * .9 * 1.5 / (44 * 1.35), .002));
    expect(optics.dispersion, closeTo(.12, .002));
    expect(optics.magnify, closeTo(.12, .002));
    expect(optics.thickness, closeTo(55.8 * 32 / 80, .05));
    expect(optics.bendDepth, closeTo(55.8 / (33.6 * 1.35), .002));
    expect(optics.light, closeTo(1, .002));
    final lod = math.log(1.5 / 1.35) / math.ln2;
    expect(optics.clearBlur, closeTo(.35 + lod, .002));
    expect(optics.clearBlurEdge, closeTo(2.2 + lod, .002));
    final shadow = _lensShadow(tester);
    expect(shadow.color.a, closeTo(.12, .005));
    // Upstream softness is sigma; BoxShadow blurRadius = (sigma - .5)/.57735.
    expect(shadow.blurRadius, closeTo((34 * .9 * .4 - .5) / .57735, .1));
    expect(shadow.offset.dy, closeTo(22 * .9 * .4, .1));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
  });
}
