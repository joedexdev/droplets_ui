import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_auto_merge.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('pull reach and bridge formation match engine.ts cohere', () {
    double softness(double gap) =>
        DropletAutoMergeRenderBox.pullSoftness(gap, 48, 18);
    expect(softness(16), 0);
    expect(softness(6), 0);
    expect(softness(4.5), 3);
    expect(softness(3), 6);
    expect(softness(-2), 6);
    expect(DropletAutoMergeRenderBox.pullSoftness(0, 48, 0), 0);
  });

  testWidgets('scoped glassId without scene retains native editing and input', (
    tester,
  ) async {
    final focus = FocusNode();
    final controller = TextEditingController();
    var actions = 0;
    Widget tree(bool expanded) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: DropletGroup(
            child: expanded
                ? DropletSearchBar(
                    glassId: 'search',
                    focusNode: focus,
                    controller: controller,
                    constraints: const BoxConstraints.tightFor(
                      width: 180,
                      height: 56,
                    ),
                  )
                : DropletIconButton(
                    glassId: 'search',
                    shadows: false,
                    onPressed: () => actions++,
                    icon: const Icon(Icons.search),
                  ),
          ),
        ),
      ),
    );
    void independent() {
      final paint = tester.renderObject<DropletAutoMergeRenderBox>(
        find.byType(DropletAutoMergeHost),
      );
      expect(paint.lastDrawGeometry, isNull);
      expect(paint.lastSuppressedMembers, 0);
      expect(find.byType(DropletSurface), findsOneWidget);
    }

    try {
      await tester.pumpWidget(tree(false));
      independent();
      await tester.tap(find.byType(DropletActionTarget));
      expect(actions, 1);
      await tester.pumpWidget(tree(true));
      independent();
      final native = tester.state(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'typed');
      await tester.pump();
      expect(controller.text, 'typed');
      expect(focus.hasFocus, isTrue);
      expect(tester.state(find.byType(EditableText)), same(native));
      independent();
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
      controller.dispose();
    }
  });

  for (final highContrast in [false, true]) {
    testWidgets('ordinary Row without a retained scene keeps native input '
        '(highContrast: $highContrast)', (tester) async {
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      var creates = 0;
      var adds = 0;
      var longPresses = 0;

      Widget tree({bool secondShadow = true}) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(highContrast: highContrast),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: DropletGroup.merge(
              cohesion: 18,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  DropletButton(
                    focusNode: focus,
                    onPressed: () => creates++,
                    onLongPress: () => longPresses++,
                    child: const Text('Create'),
                  ),
                  DropletIconButton(
                    semanticLabel: 'Add',
                    onPressed: () => adds++,
                    icon: const Icon(Icons.add),
                    shadows: secondShadow,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      void expectIndependent() {
        final paint = tester.renderObject<DropletAutoMergeRenderBox>(
          find.byType(DropletAutoMergeHost),
        );
        expect(paint.lastDrawGeometry, isNull);
        expect(paint.lastSuppressedMembers, 0);
        expect(find.byType(DropletSurface), findsNWidgets(2));
      }

      try {
        // No scene, explicit image, shader precache, or pixel readback.
        // Ordinary independent surfaces may use any supported backend;
        // high contrast also exercises the deterministic shader-free path.
        await tester.pumpWidget(tree());
        expectIndependent();
        expect(find.bySemanticsLabel('Create'), findsOneWidget);
        expect(find.bySemanticsLabel('Add'), findsOneWidget);
        final left = find.byType(DropletActionTarget).first;
        final right = find.byType(DropletActionTarget).last;
        final leftElement = tester.element(left);
        final rightElement = tester.element(right);
        final leftRect = tester.getRect(left);
        final rightRect = tester.getRect(right);
        final gap = Offset(
          (leftRect.right + rightRect.left) / 2,
          leftRect.center.dy,
        );
        await tester.tapAt(gap);
        expect([creates, adds, longPresses], [0, 0, 0]);
        await tester.tap(left);
        await tester.pumpAndSettle();
        expect(creates, 1);
        expectIndependent();
        await tester.longPress(left);
        await tester.pumpAndSettle();
        expect(longPresses, 1);
        expect(creates, 1);
        await tester.tap(right);
        await tester.pumpAndSettle();
        expect(adds, 1);
        focus.requestFocus();
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(creates, 2);
        expectIndependent();

        await tester.pumpWidget(tree(secondShadow: false));
        expectIndependent();
        expect(tester.element(left), same(leftElement));
        expect(tester.element(right), same(rightElement));
        expect(focus.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        focus.dispose();
      }
    });
  }
}
