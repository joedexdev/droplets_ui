import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

const _output = Size(200, 100);
const _left = Rect.fromLTWH(20, 26, 70, 48);
const _right = Rect.fromLTWH(96, 26, 60, 48);
const _gap = Offset(93, 50);

Future<ui.Image> _image(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xFF345678), BlendMode.src);
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(200, 100);
      } finally {
        picture.dispose();
      }
    }))!;

Widget _host(Widget group, {bool highContrast = false, bool reduced = false}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: MediaQuery(
            data: MediaQueryData(
              highContrast: highContrast,
              disableAnimations: reduced,
            ),
            child: DropletTheme(data: const DropletThemeData(), child: group),
          ),
        ),
      ),
    );

void main() {
  testWidgets(
    'registered bodies use a single real smooth union and independent input',
    (tester) async {
      final image = await _image(tester);
      final semantics = tester.ensureSemantics();
      final focus = FocusNode();
      var leftCalls = 0;
      var rightCalls = 0;
      final a = DropletGroupMergeMember(
        id: 'a',
        bounds: _left,
        child: TextButton(
          focusNode: focus,
          onPressed: () => leftCalls++,
          child: const Text('Left'),
        ),
      );
      final b = DropletGroupMergeMember(
        id: 'b',
        bounds: _right,
        child: TextButton(
          onPressed: () => rightCalls++,
          child: const Text('Right'),
        ),
      );
      Widget tree({
        bool explicit = true,
        bool reverse = false,
        double cohesion = 24,
      }) => _host(
        DropletGroup.merge(
          outputSize: _output,
          source: explicit ? DropletImageSource(image) : null,
          cohesion: cohesion,
          members: reverse ? [b, a] : [a, b],
        ),
      );
      try {
        await tester.pumpWidget(tree());
        final merged = find.byType(DropletCohesionSurface);
        expect(merged, findsOneWidget);
        expect(find.byType(DropletSurface), findsNothing);
        final geometry = tester.widget<DropletCohesionSurface>(merged).geometry;
        expect(geometry.shapes.map((s) => s.bounds), [_left, _right]);
        expect(geometry.shapes.every((s) => s.distanceTo(_gap) > 0), isTrue);
        expect(geometry.contains(_gap), isTrue);
        final origin = tester.getTopLeft(merged);
        expect(
          tester.getRect(find.widgetWithText(TextButton, 'Left')),
          _left.shift(origin),
        );
        expect(
          tester.getRect(find.widgetWithText(TextButton, 'Right')),
          _right.shift(origin),
        );
        expect(find.bySemanticsLabel('Left'), findsOneWidget);
        expect(find.bySemanticsLabel('Right'), findsOneWidget);
        await tester.tapAt(origin + _gap);
        expect(leftCalls + rightCalls, 0);
        await tester.tap(find.text('Left'));
        await tester.tap(find.text('Right'));
        expect([leftCalls, rightCalls], [1, 1]);

        focus.requestFocus();
        await tester.pump();
        expect(focus.hasFocus, isTrue);
        final leftElement = tester.element(
          find.widgetWithText(TextButton, 'Left'),
        );
        await tester.pumpWidget(tree(explicit: false, reverse: true));
        expect(merged, findsNothing);
        expect(find.byType(DropletSurface), findsNWidgets(2));
        expect(
          tester.element(find.widgetWithText(TextButton, 'Left')),
          same(leftElement),
        );
        expect(focus.hasFocus, isTrue);
        await tester.pumpWidget(tree(reverse: true, cohesion: 0));
        final hard = tester.widget<DropletCohesionSurface>(merged).geometry;
        expect(hard.shapes.map((s) => s.bounds), [_right, _left]);
        expect(hard.contains(_gap), isFalse);
        expect(
          tester.element(find.widgetWithText(TextButton, 'Left')),
          same(leftElement),
        );
        expect(focus.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        // The caller's original handle survives group disposal and fallback.
        final retained = image.clone();
        retained.dispose();
        image.dispose();
        focus.dispose();
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'incompatible registrations retain individual paint and source mapping',
    (tester) async {
      final image = await _image(tester);
      const region = Rect.fromLTWH(20, 10, 160, 80);
      final source = DropletImageSource(image, rect: region);
      Widget tree({
        ShapeBorder shape = const StadiumBorder(),
        DropletMaterial? secondMaterial,
        DropletQuality? secondQuality,
        bool highContrast = false,
      }) => _host(
        DropletGroup.merge(
          outputSize: _output,
          source: source,
          members: [
            DropletGroupMergeMember(
              id: 1,
              bounds: _left,
              shape: shape,
              child: const Text('A'),
            ),
            DropletGroupMergeMember(
              id: 2,
              bounds: _right,
              material: secondMaterial,
              quality: secondQuality,
              child: const Text('B'),
            ),
          ],
        ),
        highContrast: highContrast,
      );
      try {
        await tester.pumpWidget(tree());
        expect(find.byType(DropletCohesionSurface), findsOneWidget);
        for (final incompatible in [
          tree(shape: const CircleBorder()),
          tree(secondMaterial: DropletMaterial.frosted),
          tree(secondQuality: DropletQuality.efficient),
          tree(highContrast: true),
        ]) {
          await tester.pumpWidget(incompatible);
          expect(find.byType(DropletCohesionSurface), findsNothing);
          final surfaces = tester
              .widgetList<DropletSurface>(find.byType(DropletSurface))
              .toList();
          expect(surfaces, hasLength(2));
          final crop = surfaces.first.source!.region;
          expect(crop.left, closeTo(36, 1e-9));
          expect(crop.top, closeTo(30.8, 1e-9));
          expect(crop.width, closeTo(56, 1e-9));
          expect(crop.height, closeTo(38.4, 1e-9));
          expect(surfaces.first.source!.image, same(image));
        }
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        final retained = image.clone();
        retained.dispose();
        image.dispose();
      }
    },
  );

  testWidgets(
    'explicit glassId transfers only optical geometry across foreground replacement',
    (tester) async {
      final image = await _image(tester);
      final anotherImage = await _image(tester);
      final focus = FocusNode();
      const expanded = Rect.fromLTWH(24, 18, 148, 64);
      const third = Rect.fromLTWH(40, 22, 100, 52);
      Widget tree(
        Rect bounds, {
        Object id = 'search-button',
        Object glassId = 'search',
        ui.Image? source,
        Rect? region,
        bool reduced = false,
        bool highContrast = false,
        DropletMaterial material = DropletMaterial.clear,
      }) => _host(
        DropletGroup.merge(
          outputSize: _output,
          source: DropletImageSource(source ?? image, rect: region),
          material: material,
          members: [
            DropletGroupMergeMember(
              id: id,
              glassId: glassId,
              bounds: bounds,
              child: TextButton(
                focusNode: id == 'search-field' ? focus : null,
                onPressed: () {},
                child: Text(id.toString()),
              ),
            ),
          ],
        ),
        reduced: reduced,
        highContrast: highContrast,
      );
      Rect displayed() => tester
          .widget<DropletCohesionSurface>(find.byType(DropletCohesionSurface))
          .geometry
          .shapes
          .single
          .bounds;
      try {
        await tester.pumpWidget(tree(_left));
        expect(find.byType(DropletAnimatedMorph), findsOneWidget);
        expect(displayed(), _left);
        final foreground = tester.element(find.byType(TextButton));
        await tester.pumpWidget(tree(expanded, id: 'search-field'));
        // Visual identity survives replacement; Flutter foreground state does not.
        expect(displayed(), _left);
        expect(
          tester.element(find.byType(TextButton)),
          isNot(same(foreground)),
        );
        expect(tester.getSize(find.byType(TextButton)), expanded.size);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 35));
        final intermediate = displayed();
        expect(intermediate.width, greaterThan(_left.width));
        expect(intermediate.width, lessThan(expanded.width));
        // Interrupted transitions start from the actually displayed shape.
        final replacement = tester.element(find.byType(TextButton));
        focus.requestFocus();
        await tester.pump();
        await tester.pumpWidget(tree(third, id: 'search-field'));
        expect(displayed(), intermediate);
        expect(tester.element(find.byType(TextButton)), same(replacement));
        expect(focus.hasFocus, isTrue);
        await tester.pumpAndSettle();
        expect(displayed(), third);

        await tester.pumpWidget(
          tree(_left, glassId: 'different', id: 'search-field'),
        );
        expect(displayed(), _left);
        expect(tester.element(find.byType(TextButton)), same(replacement));
        await tester.pumpWidget(
          tree(
            expanded,
            glassId: 'different',
            id: 'search-field',
            source: anotherImage,
          ),
        );
        expect(displayed(), expanded);
        await tester.pumpWidget(
          tree(
            third,
            glassId: 'different',
            id: 'search-field',
            source: anotherImage,
            region: const Rect.fromLTWH(0, 0, 190, 90),
          ),
        );
        expect(displayed(), third);
        await tester.pumpWidget(
          tree(
            _left,
            glassId: 'different',
            id: 'search-field',
            source: anotherImage,
            region: const Rect.fromLTWH(0, 0, 190, 90),
            material: DropletMaterial.frosted,
          ),
        );
        expect(displayed(), _left);
        await tester.pumpWidget(
          tree(
            expanded,
            glassId: 'different',
            id: 'search-field',
            source: anotherImage,
            region: const Rect.fromLTWH(0, 0, 190, 90),
            material: DropletMaterial.frosted,
            reduced: true,
          ),
        );
        expect(displayed(), expanded);
        await tester.pumpWidget(tree(third, highContrast: true));
        expect(find.byType(DropletAnimatedMorph), findsNothing);
        expect(find.byType(DropletSurface), findsOneWidget);
        await tester.pumpWidget(tree(_left));
        expect(displayed(), _left);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        image.dispose();
        anotherImage.dispose();
        focus.dispose();
      }
    },
  );

  testWidgets(
    'visual identities are group-local and duplicate identities are rejected',
    (tester) async {
      final image = await _image(tester);
      Widget group(Rect bounds, {bool duplicate = false}) => DropletGroup.merge(
        outputSize: _output,
        source: DropletImageSource(image),
        members: [
          DropletGroupMergeMember(
            id: 1,
            glassId: 'same',
            bounds: bounds,
            child: const SizedBox.expand(),
          ),
          if (duplicate)
            const DropletGroupMergeMember(
              id: 2,
              glassId: 'same',
              bounds: _right,
              child: SizedBox.expand(),
            ),
        ],
      );
      try {
        await tester.pumpWidget(
          _host(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [group(_left), group(_right)],
            ),
          ),
        );
        expect(find.byType(DropletAnimatedMorph), findsNWidgets(2));
        expect(
          tester
              .widgetList<DropletCohesionSurface>(
                find.byType(DropletCohesionSurface),
              )
              .map((surface) => surface.geometry.shapes.single.bounds),
          [_left, _right],
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(_host(group(_left, duplicate: true)));
        expect(tester.takeException(), isA<ArgumentError>());
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        image.dispose();
      }
    },
  );

  testWidgets(
    'ordinary child subtree retains independent surfaces without registration',
    (tester) async {
      await tester.pumpWidget(
        _host(
          const DropletGroup.merge(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropletSurface(child: SizedBox(width: 40, height: 40)),
                DropletSurface(child: SizedBox(width: 40, height: 40)),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(DropletCohesionSurface), findsNothing);
      expect(find.byType(DropletSurface), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );
}
