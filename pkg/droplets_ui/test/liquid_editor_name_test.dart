import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  testWidgets('editing node owns its persistent accessible name after typing', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xffffffff),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (ctx, _, _) => builder(ctx),
          ),
          home: const Center(
            child: SizedBox(
              width: 280,
              child: DropletTextField(
                decoration: DropletInputDecoration(
                  hintText: 'Find a component',
                ),
              ),
            ),
          ),
        ),
      );
      final editor = find.byType(EditableText);
      expect(tester.getSemantics(editor).label, 'Find a component');
      await tester.enterText(editor, 'range');
      await tester.pump();
      expect(tester.getSemantics(editor).label, 'Find a component');
      expect(tester.getSemantics(editor).value, 'range');
    } finally {
      semantics.dispose();
    }
  });
}
