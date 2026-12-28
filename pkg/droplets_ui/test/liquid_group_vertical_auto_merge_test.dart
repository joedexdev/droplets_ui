import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_auto_merge.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'vertical group without scene preserves independent native input',
    (tester) async {
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      var creates = 0;
      var adds = 0;
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(visualDensity: VisualDensity.standard),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(highContrast: true),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: DropletGroup.merge(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      SizedBox(
                        width: 120,
                        height: 48,
                        child: DropletButton(
                          shadows: false,
                          focusNode: focus,
                          onPressed: () => creates++,
                          child: const Text('Create'),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: DropletIconButton(
                          shadows: false,
                          semanticLabel: 'Add',
                          onPressed: () => adds++,
                          icon: const Icon(Icons.add),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final paint = tester.renderObject<DropletAutoMergeRenderBox>(
          find.byType(DropletAutoMergeHost),
        );
        final top = find.byType(DropletActionTarget).first;
        final bottom = find.byType(DropletActionTarget).last;
        final a = tester.getRect(top);
        final b = tester.getRect(bottom);
        expect(a.size, const Size(120, 48));
        expect(b.size, const Size(48, 48));
        expect(b.top - a.bottom, 4);
        expect(paint.lastDrawGeometry, isNull);
        expect(paint.lastSuppressedMembers, 0);
        expect(find.byType(DropletSurface), findsNWidgets(2));
        expect(find.bySemanticsLabel('Create'), findsOneWidget);
        expect(find.bySemanticsLabel('Add'), findsOneWidget);
        await tester.tapAt(Offset(a.center.dx, (a.bottom + b.top) / 2));
        expect([creates, adds], [0, 0]);
        await tester.tap(top);
        await tester.tap(bottom);
        expect([creates, adds], [1, 1]);
        focus.requestFocus();
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect([creates, adds], [2, 1]);
        expect(paint.lastDrawGeometry, isNull);
        expect(paint.lastSuppressedMembers, 0);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        focus.dispose();
      }
    },
  );
}
