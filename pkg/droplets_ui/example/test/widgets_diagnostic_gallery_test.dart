import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/widgets.dart';
import 'package:droplets_ui_example/catalog_page.dart';
import 'package:droplets_ui_example/components_gallery.dart';
import 'package:droplets_ui_example/destination_row.dart';
import 'package:droplets_ui_example/gallery.dart';

Widget _app(Widget page) => WidgetsApp(
  color: const Color(0xff15181b),
  pageRouteBuilder: catalogRouteFactory,
  builder: (_, navigator) => DropletBrightness(
    brightness: Brightness.dark,
    child: DropletNotificationHost(child: navigator!),
  ),
  home: page,
);

// The workspace includes a continuously shimmering Slide control. Advance
// bounded frames for route/spring motion instead of waiting for all tickers
// to stop; the assertions below witness the actual selection and navigation.
Future<void> _pumpWorkspaceMotion(WidgetTester tester) async {
  for (var frame = 0; frame < 20; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets(
    'Widgets diagnostic workspace selects a destination and returns from its nested detail route',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 768));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(const ComponentsGallery()));
      await _pumpWorkspaceMotion(tester);
      final row = find.widgetWithText(DestinationRow, 'Dahab');
      await tester.ensureVisible(row);
      await tester.tap(row);
      await _pumpWorkspaceMotion(tester);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('components-selection')))
            .data,
        'Dahab',
      );
      final detail = find.text('Open destination');
      await tester.ensureVisible(detail);
      await tester.tap(detail);
      await _pumpWorkspaceMotion(tester);
      expect(find.text('Selected destination preview'), findsOneWidget);
      await tester.tap(find.text('Back to workspace'));
      await _pumpWorkspaceMotion(tester);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('components-selection')))
            .data,
        'Dahab',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Widgets diagnostic lab changes rendering mode and typed quality without a Material ancestor',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(const DropletGallery()));
      final fallback = find.text('Blur fallback');
      await tester.ensureVisible(fallback);
      await tester.tap(fallback);
      await tester.pump();
      final state = tester
          .getSemantics(fallback)
          .getSemanticsData()
          .flagsCollection
          .isSelected;
      expect(state, ui.Tristate.isTrue);
      final select = find.byType(DropletDropdownMenu<DropletQuality>);
      await tester.ensureVisible(select);
      await tester.tap(select);
      await tester.pumpAndSettle();
      final q = DropletQuality.values.firstWhere(
        (e) => e != DropletQuality.high,
      );
      await tester.tap(find.text(q.name).last);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropletDropdownMenu<DropletQuality>>(select)
            .initialSelection,
        q,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
