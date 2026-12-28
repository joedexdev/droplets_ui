import 'package:droplets_ui_example/catalog_variants/select_search_demo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'City select filters, accepts a keyboard choice and resets on reopen',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SelectSearchDemo())),
      );
      await tester.tap(find.text('İzmir'));
      await tester.pumpAndSettle();
      final field = find.byType(EditableText);
      await tester.enterText(field, 'zzz');
      await tester.pump();
      expect(find.text('No city found'), findsOneWidget);
      await tester.enterText(field, 'istan');
      await tester.pump();
      expect(find.text('İstanbul'), findsOneWidget);
      await tester.enterText(field, 'Japan');
      await tester.pump();
      expect(find.text('Kyoto'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      await tester.tap(find.text('Kyoto'));
      await tester.pumpAndSettle();
      expect(field, findsOneWidget);
      expect(find.text('Search cities'), findsOneWidget);
      expect(find.text('No city found'), findsNothing);
      await tester.enterText(field, 'Ankara');
      await tester.pump();
      await tester.tap(find.text('Ankara').last);
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(find.text('Ankara'), findsOneWidget);
    },
  );
}
