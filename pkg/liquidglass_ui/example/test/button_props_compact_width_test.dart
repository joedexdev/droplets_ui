import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_props_demo.dart';

void main() {
  testWidgets(
    '393px Props stage matches the source wrap without losing settings',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xffececee),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (c, a, b) => builder(c),
          ),
          home: const SingleChildScrollView(child: ButtonPropsDemo()),
        ),
      );
      await tester.pumpAndSettle();
      Finder id(String s) => find.byKey(ValueKey('button-props-$s'));
      Rect bounds(String s) => tester.getRect(id(s));
      // 359.703px of source button widths plus three 10px gaps fit 393.
      final clear = bounds('Clear');
      for (final name in ['Save', 'Delete', 'Share']) {
        expect(bounds(name).top, closeTo(clear.top, .1), reason: name);
      }
      expect(bounds('Share').right, closeTo(389.703125, .1));
      expect(bounds('row-tint').top - bounds('row-material').bottom, 40);
      final settings = bounds('settings');
      expect(settings.size, const Size(48, 48));
      for (final name in [
        'Clear',
        'Save',
        'Delete',
        'Share',
        '0',
        '0.25',
        '0.5',
        '0.75',
        '1',
      ]) {
        expect(settings.overlaps(bounds(name)), isFalse, reason: name);
      }
      await tester.tapAt(settings.topLeft + const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.text('Props settings'), findsOneWidget);
    },
  );
}
