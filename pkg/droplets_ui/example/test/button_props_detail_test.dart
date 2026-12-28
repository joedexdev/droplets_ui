import 'dart:ui' as ui;

import 'package:flutter/rendering.dart'
    show MatrixUtils, RenderBox, SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/component_catalog.dart';
import 'package:material_ui/material_ui.dart';

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _button(String name) => _key('button-props-$name');
Finder _row(String name) => _key('button-props-row-$name');

Finder _detailScroll() => find
    .descendant(
      of: _key('catalog-detail-scroll'),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  expect(finder.hitTestable(), findsOneWidget);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openProps(WidgetTester tester) async {
  await tester.pumpWidget(const MaterialApp(home: ComponentCatalog()));
  await tester.pumpAndSettle();
  await tester.enterText(_key('catalog-search'), 'props');
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await _tap(tester, _key('catalog-open-press_demo'));
  final variant = _key('catalog-variant-button_props_demo');
  await tester.scrollUntilVisible(variant, 180, scrollable: _detailScroll());
  await _tap(tester, variant);
  expect(find.text('Button · Props'), findsOneWidget);
  final stage = _key('catalog-live-stage-button_props_demo');
  await tester.scrollUntilVisible(stage, 180, scrollable: _detailScroll());
  await _reveal(tester, stage);
}

String? _activationLabel(WidgetTester tester) =>
    tester.widget<Semantics>(_key('button-props-activations')).properties.label;

// Node rectangles and inherited clip rectangles use node-local coordinates.
// Map through every ancestor, rather than assuming the article's origin.
Rect _worldRect(SemanticsNode node, Rect local) {
  var world = local;
  for (var current = node; ;) {
    final transform = current.transform;
    if (transform != null) world = MatrixUtils.transformRect(transform, world);
    final parent = current.parent;
    if (parent == null) return world;
    current = parent;
  }
}

void _expectRect(Rect actual, Rect expected, String reason) {
  expect(actual.left, closeTo(expected.left, .05), reason: reason);
  expect(actual.top, closeTo(expected.top, .05), reason: reason);
  expect(actual.right, closeTo(expected.right, .05), reason: reason);
  expect(actual.bottom, closeTo(expected.bottom, .05), reason: reason);
}

void main() {
  for (final size in [const Size(1200, 900), const Size(393, 852)]) {
    testWidgets('Button Props real detail stage and controls at $size', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await _openProps(tester);

        final desktop = size.width == 1200;
        final stage = _key('catalog-live-stage-button_props_demo');
        final bounds = tester.getRect(stage);
        // From the actual pinned expanded-stage observations:
        // 416px of controls + 2*48 desktop, 788px + 2*24 mobile.
        expect(bounds.width, closeTo(desktop ? 758 : 325, 1));
        expect(bounds.height, closeTo(desktop ? 512 : 836, 1));
        final viewport = find
            .descendant(of: _detailScroll(), matching: find.byType(Viewport))
            .first;
        final scrollPosition = tester
            .state<ScrollableState>(_detailScroll())
            .position;
        final initialOffset = scrollPosition.pixels;
        Rect checkStageGroupAndVisualCoverage() {
          final stageBounds = tester.getRect(stage);
          final clip = tester.getRect(viewport);
          final node = tester.getSemantics(stage);
          final data = node.getSemanticsData();
          expect(
            data.label,
            'Live preview: lib/catalog_variants/button_props_demo.dart',
          );
          expect(data.flagsCollection.isButton, isFalse);
          expect(data.flagsCollection.isHidden, isFalse);
          expect(data.hasAction(ui.SemanticsAction.tap), isFalse);
          expect(node.isMergedIntoParent, isFalse);

          // Flutter's sliver semantics cache can retain a group's geometry
          // beyond the painted viewport. The non-actionable group is NOT a
          // hit target. Verify its own published clips using the SDK's
          // _SemanticsGeometry rule, not an invented visual clipping rule.
          // Every actual interactive child is checked separately below.
          final render = tester.renderObject<RenderBox>(stage);
          var expectedGroup = render.semanticBounds;
          final semanticsClip = node.parentSemanticsClipRect;
          if (semanticsClip != null) {
            expectedGroup = expectedGroup.intersect(semanticsClip);
          }
          final paintClip = node.parentPaintClipRect;
          if (paintClip != null) {
            final painted = expectedGroup.intersect(paintClip);
            expect(painted.isEmpty, isFalse);
            expectedGroup = painted;
          }
          _expectRect(node.rect, expectedGroup, 'published stage group');
          final world = _worldRect(node, node.rect);
          expect(world.isEmpty, isFalse);
          _expectRect(
            world.intersect(stageBounds),
            world,
            'group within stage',
          );
          expect(world.overlaps(clip), isTrue);
          if (desktop) _expectRect(world, stageBounds, 'desktop stage group');

          // Measure physical stage coverage independently of the semantic
          // group's cached rect; the full 836px must be scroll-reachable.
          return stageBounds.intersect(clip).shift(-stageBounds.topLeft);
        }

        final firstVisible = checkStageGroupAndVisualCoverage();
        if (!desktop) {
          await Scrollable.ensureVisible(tester.element(stage), alignment: 1);
          await tester.pumpAndSettle();
          final lastVisible = checkStageGroupAndVisualCoverage();
          // Both scroll positions expose the entire measured render stage.
          expect(firstVisible.overlaps(lastVisible), isTrue);
          final coverage = firstVisible.expandToInclude(lastVisible);
          expect(coverage.left, closeTo(0, .01));
          expect(coverage.top, closeTo(0, .01));
          expect(coverage.width, closeTo(bounds.width, .01));
          expect(coverage.height, closeTo(bounds.height, .01));
          scrollPosition.jumpTo(initialOffset);
          await tester.pumpAndSettle();
          expect(tester.getRect(stage), bounds);
        } else {
          expect(firstVisible.size, bounds.size);
        }

        const rows = ['material', 'tint', 'size', 'icon', 'pull'];
        final rowHeights = desktop
            ? [48.0, 48.0, 64.0, 48.0, 48.0]
            : [134.0, 134.0, 150.0, 134.0, 76.0];
        var top = bounds.top + (desktop ? 48 : 24);
        for (var i = 0; i < rows.length; i++) {
          final rect = tester.getRect(_row(rows[i]));
          expect(rect.top, closeTo(top, .05), reason: rows[i]);
          expect(rect.height, closeTo(rowHeights[i], .05), reason: rows[i]);
          top += rowHeights[i] + 40;
        }
        expect(top - 40, closeTo(bounds.bottom - (desktop ? 48 : 24), .05));

        const specimens = <String, Size>{
          'Clear': Size(88.671875, 48),
          'Save': Size(83.5625, 48),
          'Delete': Size(95.390625, 48),
          'Share': Size(92.078125, 48),
          '0': Size(80, 48),
          '0.25': Size(80, 48),
          '0.5': Size(80, 48),
          '0.75': Size(80, 48),
          '1': Size(80, 48),
          'sm': Size(50.65625, 32),
          'md': Size(61.015625, 40),
          'lg': Size(61.640625, 48),
          'xl': Size(79.84375, 64),
          'Back': Size(112.84375, 48),
          'Next': Size(108.140625, 48),
          'Add': Size(48, 48),
          'Hold and drag': Size(148.03125, 48),
          'Stays put': Size(118.359375, 48),
        };
        expect(
          find.descendant(of: stage, matching: find.byType(DropletButton)),
          findsNWidgets(18),
        );
        for (final entry in specimens.entries) {
          final rect = tester.getRect(_button(entry.key));
          expect(rect.width, closeTo(entry.value.width, .05));
          expect(rect.height, closeTo(entry.value.height, .05));
          expect(rect.left, greaterThanOrEqualTo(bounds.left + 23.9));
          expect(rect.right, lessThanOrEqualTo(bounds.right - 23.9));
          expect(rect.top, greaterThanOrEqualTo(bounds.top));
          expect(rect.bottom, lessThanOrEqualTo(bounds.bottom));
        }
        Rect rect(String name) => tester.getRect(_button(name));
        Rect hitRect(String name) => tester.getRect(
          name == 'sm' || name == 'md'
              ? _key('button-props-hit-$name')
              : _button(name),
        );
        final settingsRect = tester.getRect(_key('button-props-settings'));
        expect(settingsRect.height, closeTo(48, .05));
        expect(settingsRect.width, closeTo(desktop ? 80 : 48, .05));
        final targets = [
          for (final name in specimens.keys) (name, hitRect(name)),
          ('Props settings', settingsRect),
        ];
        for (var i = 0; i < targets.length; i++) {
          final (name, hit) = targets[i];
          expect(hit.width, greaterThanOrEqualTo(47.99), reason: name);
          expect(hit.height, greaterThanOrEqualTo(47.99), reason: name);
          expect(bounds.contains(hit.topLeft), isTrue, reason: name);
          expect(
            bounds.inflate(.01).contains(hit.bottomRight),
            isTrue,
            reason: name,
          );
          for (final (otherName, otherHit) in targets.skip(i + 1)) {
            expect(
              hit.overlaps(otherHit),
              isFalse,
              reason: '$name and $otherName must have independent targets',
            );
          }
        }
        final seenLabels = <String>{};
        for (final (name, _) in targets) {
          final compact = name == 'sm' || name == 'md';
          final target = name == 'Props settings'
              ? _key('button-props-settings')
              : compact
              ? _key('button-props-hit-$name')
              : _button(name);
          // Center each control in the real article viewport, so its
          // actionable semantics should be fully visible. No stale
          // offscreen/partially clipped node can pass the following check.
          await Scrollable.ensureVisible(tester.element(target), alignment: .5);
          await tester.pumpAndSettle();
          final hit = tester.getRect(target);
          final clip = tester.getRect(viewport);
          _expectRect(hit.intersect(clip), hit, '$name visible hit bounds');
          if (compact) {
            expect(hit.center, rect(name).center);
            expect(hit.height, closeTo(48, .05));
          }
          final native = compact || name == 'Props settings'
              ? target
              : find.descendant(
                  of: target,
                  matching: find.byType(DropletActionTarget),
                );
          final renderNode = tester.getSemantics(native);
          // The render object's debugSemantics can refer to a cached node
          // detached during sliver scrolling. In particular settings is
          // revisited after scrolling to the bottom of the article.
          // Find the actual attached platform action within the stage.
          final group = tester.getSemantics(stage);
          expect(group.attached, isTrue);
          final matchingActions = <SemanticsNode>[];
          void visit(SemanticsNode current) {
            if (current.isMergedIntoParent) return;
            final payload = current.getSemanticsData();
            if (payload.label == name &&
                payload.hasAction(ui.SemanticsAction.tap)) {
              matchingActions.add(current);
            }
            current.visitChildren((child) {
              visit(child);
              return true;
            });
          }

          visit(group);
          if (matchingActions.length != 1) {
            // Retain the actual attached tree and cached render node when a
            // visible native control is missing, rather than guessing which
            // ancestor clipped or merged it.
            debugPrint(
              'Props failure: $name; hit=$hit; clip=$clip; '
              'scroll=${scrollPosition.pixels}; group=${group.id}',
            );
            debugPrint('Cached node: ${renderNode.toStringDeep()}');
            debugPrint('Stage tree: ${group.toStringDeep()}');
            var root = group;
            while (root.parent != null) {
              root = root.parent!;
            }
            debugPrint('Attached root: ${root.toStringDeep()}');
            final object = tester.renderObject(target);
            debugPrint('Target render ancestry: ${object.toStringShallow()}');
          }
          expect(
            matchingActions,
            hasLength(1),
            reason:
                '$name unique attached stage action; render node '
                '${renderNode.id} attached=${renderNode.attached}',
          );
          final node = matchingActions.single;
          expect(node.attached, isTrue, reason: name);
          if (renderNode.attached) {
            expect(node, same(renderNode), reason: '$name native action');
          }
          final data = node.getSemanticsData();
          expect(data.label, name, reason: name);
          expect(data.flagsCollection.isButton, isTrue, reason: name);
          expect(
            data.flagsCollection.isEnabled,
            ui.Tristate.isTrue,
            reason: name,
          );
          expect(data.flagsCollection.isHidden, isFalse, reason: name);
          expect(data.hasAction(ui.SemanticsAction.tap), isTrue, reason: name);
          expect(node.isMergedIntoParent, isFalse, reason: name);
          _expectRect(
            _worldRect(node, node.rect),
            hit,
            '$name semantic bounds',
          );
          expect(target.hitTestable(), findsOneWidget, reason: name);
          // Every target must belong to the actual stage semantic group.
          var ancestor = node.parent;
          while (ancestor != null && ancestor != group) {
            ancestor = ancestor.parent;
          }
          expect(ancestor, same(group), reason: name);
          expect(seenLabels.add(name), isTrue);
        }
        expect(seenLabels.length, 19);
        expect(rect('Save').left - rect('Clear').right, closeTo(10, .05));
        expect(
          rect('Stays put').left - rect('Hold and drag').right,
          closeTo(10, .05),
        );
        if (desktop) {
          expect(rect('Delete').top, closeTo(rect('Clear').top, .05));
          expect(rect('1').top, closeTo(rect('0').top, .05));
          expect(rect('xl').center.dy, closeTo(rect('sm').center.dy, .05));
          expect(rect('Add').top, closeTo(rect('Back').top, .05));
        } else {
          expect(rect('Delete').top - rect('Clear').bottom, closeTo(10, .05));
          expect(rect('0.75').top - rect('0').bottom, closeTo(10, .05));
          expect(rect('xl').top - rect('lg').bottom, closeTo(10, .05));
          expect(rect('Add').top - rect('Back').bottom, closeTo(10, .05));
        }
        expect(
          tester.widget<DropletButton>(_button('Hold and drag')).pull,
          isTrue,
        );
        expect(
          tester.widget<DropletButton>(_button('Stays put')).pull,
          isFalse,
        );
        expect(
          tester.widget<DropletButton>(_button('Save')).material!.blurSigma,
          3,
        );
        expect(
          tester.widget<DropletButton>(_button('0.75')).material!.tint.a,
          closeTo(.75, .001),
        );
        expect(
          tester.widget<DropletButton>(_button('Add')).semanticLabel,
          'Add',
        );
        final sharedScene = find.ancestor(
          of: _button('Save'),
          matching: find.byType(DropletScene),
        );
        expect(sharedScene, findsOneWidget);
        // The five discs still have individual sources inside the shared
        // scene that provides the backdrop for the other specimens.
        expect(
          find.descendant(of: sharedScene, matching: find.byType(DropletScene)),
          findsNWidgets(5),
        );

        // Actual pointer presses change live state; no direct callback or
        // app-state injection is used. Settings retains the prior editable
        // specimen and can disable the real icon-only example.
        await _tap(tester, _button('Add'));
        expect(_activationLabel(tester), 'Activations: 1');
        await _tap(tester, _button('0.75'));
        expect(_activationLabel(tester), 'Activations: 2');
        await _tap(tester, _key('button-props-settings'));
        expect(find.text('Props settings'), findsOneWidget);
        expect(find.text('Tint: 75%'), findsOneWidget);
        final configured = _key('button-props-configured-add');
        final disabled = _key('props-option-Disabled');
        await _tap(tester, disabled);
        expect(tester.widget<DropletButton>(configured).onPressed, isNull);
        await _tap(tester, find.text('Close'));
        expect(tester.widget<DropletButton>(_button('Add')).onPressed, isNull);
        await _reveal(tester, _button('Add'));
        await tester.tap(_button('Add'));
        await tester.pumpAndSettle();
        expect(_activationLabel(tester), 'Activations: 2');

        await _tap(tester, _key('button-props-settings'));
        await _tap(tester, disabled);
        await _tap(tester, _key('props-option-Tinted'));
        await _tap(tester, _key('props-option-End icon'));
        await _tap(tester, _key('props-option-Elastic'));
        await _tap(tester, _key('props-height-64'));
        final sample = tester.widget<DropletButton>(configured);
        expect(sample.material!.blurSigma, 3);
        expect(sample.motion, DropletMotion.none);
        expect(sample.style!.minimumSize!.resolve({}), const Size(100, 64));
        expect((sample.child as Row).children.last, isA<Icon>());
        await _tap(tester, find.text('Close'));

        // Exercise the native focus/keyboard path on the re-enabled Add
        // specimen through its actual focus node.
        await _reveal(tester, _button('Add'));
        final addIcon = find.descendant(
          of: _button('Add'),
          matching: find.byIcon(Icons.add),
        );
        Focus.of(tester.element(addIcon)).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(_activationLabel(tester), 'Activations: 3');

        // Tap the newly available native input slop, outside the glass body.
        // No direct callback invocation or alternate GestureDetector.
        for (final (index, name) in ['sm', 'md'].indexed) {
          final target = _key('button-props-hit-$name');
          await _reveal(tester, target);
          final hit = tester.getRect(target);
          final point = Offset(hit.center.dx, hit.top + 1);
          expect(tester.getRect(_button(name)).contains(point), isFalse);
          await tester.tapAt(point);
          await tester.pumpAndSettle();
          expect(_activationLabel(tester), 'Activations: ${index + 4}');
        }
        // Exercise an edge of the full settings hit target, away from the
        // painted label/icon, and confirm the separate dialog still opens.
        final settings = _key('button-props-settings');
        await _reveal(tester, settings);
        final hit = tester.getRect(settings);
        await tester.tapAt(hit.topLeft + const Offset(2, 2));
        await tester.pumpAndSettle();
        expect(find.text('Props settings'), findsOneWidget);
        expect(find.text('Activations: 5'), findsOneWidget);
        await _tap(tester, find.text('Close'));
        expect(tester.getSize(stage).height, closeTo(desktop ? 512 : 836, 1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        semantics.dispose();
      }
    });
  }
}
