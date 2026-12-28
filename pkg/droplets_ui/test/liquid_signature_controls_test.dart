import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_button_group.dart';
import 'package:droplets_ui/src/controls/droplet_lens.dart';
import 'package:droplets_ui/src/controls/droplet_sliding_segmented_control.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';
import 'package:droplets_ui/src/physics/droplet_motion.dart';
import 'package:material_ui/material_ui.dart';

const _solid = DropletMaterial.solid(Colors.blueGrey);

Widget _host(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  bool reduced = false,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: Directionality(textDirection: direction, child: child),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('lens retargets actual optical geometry and settles', (
    tester,
  ) async {
    const first = Rect.fromLTWH(10, 20, 48, 40);
    const second = Rect.fromLTWH(140, 20, 70, 40);
    const third = Rect.fromLTWH(64, 30, 54, 42);
    const face = SizedBox(width: 240, height: 100);
    Widget lens(Rect? rect, {bool reduced = false}) => _host(
      DropletAnimatedLens<dynamic>(target: rect, material: _solid, child: face),
      reduced: reduced,
    );
    final surface = find.byType(DropletSurface);
    Rect localRect() => tester
        .getRect(surface)
        .shift(-tester.getTopLeft(find.byType(DropletAnimatedLens)));
    await tester.pumpWidget(lens(first));
    expect(localRect(), first);
    await tester.pumpWidget(lens(second));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final moving = localRect();
    expect(moving.center.dx, greaterThan(first.center.dx));
    expect(moving.center.dx, lessThan(second.center.dx));
    expect(moving.height, greaterThan(first.height));
    await tester.pumpWidget(lens(third));
    expect(localRect(), moving);
    await tester.pumpAndSettle();
    expect(localRect(), third);
    await tester.pumpWidget(lens(second, reduced: true));
    expect(localRect(), second);
    await tester.pumpWidget(lens(null));
    expect(surface, findsNothing);
  });

  testWidgets('held lens remains optical after its spring settles', (
    tester,
  ) async {
    const target = Rect.fromLTWH(20, 20, 64, 40);
    Widget lens(bool pressed) => _host(
      DropletAnimatedLens<dynamic>(
        target: target,
        material: DropletMaterial.clear,
        restingColor: Colors.white,
        pressed: pressed,
        child: const SizedBox(width: 120, height: 100),
      ),
    );
    final surface = find.byType(DropletSurface);
    await tester.pumpWidget(lens(false));
    expect(tester.widget<DropletSurface>(surface).material!.isSolid, isTrue);
    await tester.pumpWidget(lens(true));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletSurface>(surface).material!.isSolid, isFalse);
    expect(tester.getSize(surface).height, closeTo(54, 0.01));
    await tester.pumpWidget(lens(false));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletSurface>(surface).material!.isSolid, isTrue);
    expect(tester.getSize(surface), target.size);
  });

  testWidgets('segmented selection stays controlled, keyboard and RTL work', (
    tester,
  ) async {
    final calls = <String?>[];
    final semantics = tester.ensureSemantics();
    try {
      Widget control(String? selected, {bool enabled = true}) => _host(
        DropletSlidingSegmentedControl<String>(
          children: const {
            'a': Text('Alpha'),
            'b': Text('Beta'),
            'c': Text('Gamma'),
          },
          groupValue: selected,
          onValueChanged: enabled ? calls.add : null,
          disabledChildren: const {'c'},
          material: _solid,
          motion: DropletMotion.none,
          semanticLabel: 'Period',
        ),
        direction: TextDirection.rtl,
      );
      await tester.pumpWidget(control('a'));
      await tester.pumpAndSettle();
      expect(find.byType(RawRadio<String>), findsNWidgets(3));
      expect(find.bySemanticsLabel('Alpha'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Alpha')).dx,
        greaterThan(tester.getCenter(find.text('Beta')).dx),
      );
      final selectedCenter = tester.getCenter(find.byType(DropletSurface));
      await tester.tap(find.text('Beta'));
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(calls, ['b', 'b']);
      expect(tester.getCenter(find.byType(DropletSurface)), selectedCenter);
      await tester.tap(find.text('Gamma'));
      expect(calls.length, 2);
      final first = tester.widget<RawRadio<String>>(
        find.byType(RawRadio<String>).first,
      );
      first.focusNode.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(calls.last, 'b');
      await tester.pumpWidget(control('b'));
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byType(DropletSurface)).dx,
        closeTo(tester.getCenter(find.text('Beta')).dx, 1),
      );
      await tester.pumpWidget(control('b', enabled: false));
      await tester.pumpAndSettle();
      final count = calls.length;
      await tester.tap(find.text('Alpha'));
      expect(calls.length, count);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('drag preview does not commit; cancellation restores selection', (
    tester,
  ) async {
    final calls = <String?>[];
    await tester.pumpWidget(
      _host(
        DropletSlidingSegmentedControl<String>(
          children: const {'a': Text('Alpha'), 'b': Text('Beta')},
          groupValue: 'a',
          onValueChanged: calls.add,
          material: _solid,
          motion: DropletMotion.none,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final a = tester.getCenter(find.text('Alpha'));
    final b = tester.getCenter(find.text('Beta'));
    final surface = find.byType(DropletSurface);
    final selected = tester.getCenter(surface);
    final gesture = await tester.startGesture(a);
    await gesture.moveBy(const Offset(24, 0));
    await gesture.moveTo(b);
    await tester.pump();
    expect(calls, isEmpty);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(tester.getCenter(surface), selected);
    final second = await tester.startGesture(a);
    await second.moveBy(const Offset(24, 0));
    await second.moveTo(b);
    await tester.pump();
    await second.up();
    await tester.pumpAndSettle();
    expect(calls, ['b']);
    expect(tester.getCenter(surface), selected);
  });

  testWidgets(
    'one shared group body, keyboard focus and native disabled actions',
    (tester) async {
      final first = FocusNode();
      final second = FocusNode();
      final calls = <String>[];
      try {
        await tester.pumpWidget(
          _host(
            DropletButtonGroup(
              material: _solid,
              motion: DropletMotion.none,
              children: [
                DropletButtonGroupItem(
                  focusNode: first,
                  onPressed: () => calls.add('a'),
                  child: const Text('Archive'),
                ),
                const DropletButtonGroupSeparator(),
                const DropletButtonGroupItem(
                  onPressed: null,
                  child: Text('Disabled'),
                ),
                DropletButtonGroupItem(
                  focusNode: second,
                  onPressed: () => calls.add('b'),
                  child: const Text('Report'),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DropletSurface), findsOneWidget);
        first.requestFocus();
        await tester.pumpAndSettle();
        expect(first.skipTraversal, isFalse);
        expect(second.skipTraversal, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(second.hasFocus, isTrue);
        expect(second.skipTraversal, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(calls, ['b']);
        await tester.tap(find.text('Disabled'));
        expect(calls, ['b']);
        await tester.sendKeyEvent(LogicalKeyboardKey.home);
        await tester.pumpAndSettle();
        expect(first.hasFocus, isTrue);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        first.dispose();
        second.dispose();
      }
    },
  );

  testWidgets('nested button groups paint distinct bodies', (tester) async {
    await tester.pumpWidget(
      _host(
        const DropletButtonGroup(
          material: _solid,
          motion: DropletMotion.none,
          children: [
            DropletButtonGroup(
              children: [
                DropletButtonGroupItem(onPressed: null, child: Text('One')),
              ],
            ),
            DropletButtonGroup(
              children: [
                DropletButtonGroupItem(onPressed: null, child: Text('Two')),
                DropletButtonGroupItem(onPressed: null, child: Text('Three')),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DropletSurface), findsNWidgets(2));
  });
}
