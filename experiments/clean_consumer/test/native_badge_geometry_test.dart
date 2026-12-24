import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

const _solid = LiquidMaterial.solid(Color(0xff607d8b));

/// This intentional external oracle needs the consumer's Material dependency,
/// not one in the Widgets-only Liquid package.
Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Directionality(
          textDirection: direction,
          child: Center(child: child),
        ),
      ),
    );

void main() {
  testWidgets('optical label retains the native explicit directional offset', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LiquidBadge(
              material: _solid,
              label: Text('7', key: Key('glass-label')),
              offset: Offset(-3, 5),
              alignment: AlignmentDirectional.topEnd,
              child: SizedBox(key: Key('glass-anchor'), width: 48, height: 48),
            ),
            SizedBox(width: 50),
            Badge(
              label: Text('7', key: Key('native-label')),
              offset: Offset(-3, 5),
              alignment: AlignmentDirectional.topEnd,
              child: SizedBox(key: Key('native-anchor'), width: 48, height: 48),
            ),
          ],
        ),
        direction: TextDirection.rtl,
      ),
    );
    Offset relative(String label, String anchor) =>
        tester.getCenter(find.byKey(Key(label))) -
        tester.getTopLeft(find.byKey(Key(anchor)));
    expect(
      relative('glass-label', 'glass-anchor'),
      relative('native-label', 'native-anchor'),
    );
  });
}
