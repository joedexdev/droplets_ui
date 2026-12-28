import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_custom_demo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('billing hold previews without committing and cancel returns', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: TabsCustomDemo())),
    );
    final monthly = find.text('Monthly');
    DropletAnimatedLens<dynamic> lens() => tester
        .widget<DropletAnimatedLens<dynamic>>(find.byType(DropletAnimatedLens));
    final initial = lens().target;
    final hold = await tester.startGesture(tester.getCenter(monthly));
    await tester.pump(const Duration(milliseconds: 99));
    expect(lens().pressed, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(lens().pressed, isTrue);
    expect(lens().target, isNot(initial));
    expect(find.text('per year, four months free'), findsOneWidget);
    await hold.cancel();
    await tester.pumpAndSettle();
    expect(lens().target, initial);
    expect(lens().pressed, isFalse);
    await tester.tap(monthly);
    await tester.pumpAndSettle();
    expect(find.text('per month, cancel any time'), findsOneWidget);
    expect(lens().pressed, isFalse);
  });
}
