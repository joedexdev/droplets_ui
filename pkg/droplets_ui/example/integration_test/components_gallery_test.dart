import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_popup_primitives.dart'
    show DropletAnimatedGlassPanel;
import 'package:droplets_ui_example/main.dart';

const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _case = String.fromEnvironment(
  'LIQUID_GALLERY_CASE',
  defaultValue: 'all',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final (name, logicalSize, dpr) in [
    ('desktop', const Size(1200, 900), 1.0),
    ('mobile', const Size(393, 852), 2.0),
  ]) {
    if (_case != 'all' && _case != name) continue;
    testWidgets(
      'components gallery $name native overlay and route screenshots',
      (tester) async {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(
          logicalSize.width * dpr,
          logicalSize.height * dpr,
        );
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final root = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(key: root, child: const MyApp()),
        );
        await tester.tap(find.text('Components'));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await DropletSurface.precache(DropletMaterial.clear);
          await DropletSurface.precache(DropletMaterial.frosted);
        });
        await tester.pumpAndSettle();
        expect(find.text('Plan a journey'), findsOneWidget);
        expect(find.byType(DropletAppBar), findsOneWidget);
        expect(find.byType(DropletNavigationBar), findsOneWidget);
        expect(find.byType(DropletSearchAnchor), findsOneWidget);
        expect(find.byType(DropletDropdownMenu<String>), findsOneWidget);
        expect(find.byType(DropletBadge), findsOneWidget);
        final coverage = find.byKey(
          const ValueKey('components-filter-coverage'),
        );
        expect(
          tester.widget<DropletLinearProgressIndicator>(coverage).value,
          1,
        );

        // Read actual rendered pixels at the requested physical resolution.
        // The sampled comparison is a change/blank-frame guard, not a
        // fabricated golden baseline or optical-quality/performance metric.
        Future<Uint8List> capture(String phase) async {
          final sampled = await tester.runAsync(() async {
            final boundary =
                root.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: dpr);
            try {
              expect(image.width, (logicalSize.width * dpr).round());
              expect(image.height, (logicalSize.height * dpr).round());
              final data = (await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              ))!;
              final samples = Uint8List(32 * 32 * 4);
              final colors = <int>{};
              for (var y = 0; y < 32; y++) {
                for (var x = 0; x < 32; x++) {
                  final px = ((x + .5) * image.width / 32).floor();
                  final py = ((y + .5) * image.height / 32).floor();
                  final source = (py * image.width + px) * 4;
                  final target = (y * 32 + x) * 4;
                  for (var k = 0; k < 4; k++) {
                    samples[target + k] = data.getUint8(source + k);
                  }
                  colors.add(data.getUint32(source));
                }
              }
              expect(colors.length, greaterThan(12));
              if (_output.isNotEmpty) {
                final png = (await image.toByteData(
                  format: ui.ImageByteFormat.png,
                ))!;
                await Directory(_output).create(recursive: true);
                await File('$_output/components-$name-$phase.png').writeAsBytes(
                  png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
                );
              }
              return samples;
            } finally {
              image.dispose();
            }
          });
          return sampled!;
        }

        int changed(Uint8List a, Uint8List b) {
          var count = 0;
          for (var i = 0; i < a.length; i += 4) {
            if ((a[i] - b[i]).abs() +
                    (a[i + 1] - b[i + 1]).abs() +
                    (a[i + 2] - b[i + 2]).abs() >
                12) {
              count++;
            }
          }
          return count;
        }

        // The toolbar and navigation bar float above the scroll view.
        // Aligning a target to the leading edge can put it under the
        // toolbar, especially with a physical display cutout.
        Future<void> reveal(Finder target) async {
          await Scrollable.ensureVisible(tester.element(target), alignment: .5);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
        }

        await capture('initial');
        final sort = find.byKey(const ValueKey('components-sort'));
        await reveal(sort);
        final closed = await capture('menu-closed');
        await tester.tap(sort);
        await tester.pumpAndSettle();
        expect(find.text('Recently added'), findsOneWidget);
        // Resolve the open pane itself. The renderer selects a live source
        // automatically when the preview has no explicit scene.
        final menuPanel = find.descendant(
          of: find.byType(DropletAnimatedGlassPanel),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DropletSurface &&
                w.renderer == DropletRenderMode.auto &&
                w.material?.blurSigma == 8,
          ),
        );
        expect(menuPanel, findsOneWidget);
        final menuBounds = tester.getRect(menuPanel);
        expect(menuBounds.left, greaterThanOrEqualTo(0));
        expect(menuBounds.right, lessThanOrEqualTo(logicalSize.width));
        expect(menuBounds.bottom, lessThanOrEqualTo(logicalSize.height));
        final open = await capture('menu-open');
        expect(changed(closed, open), greaterThan(5));
        await tester.tap(find.text('Recently added'));
        await tester.pumpAndSettle();
        expect(menuPanel, findsNothing);

        final popover = find.byKey(const ValueKey('components-popover'));
        await reveal(popover);
        await tester.tap(popover);
        await tester.pumpAndSettle();
        expect(find.text('Filter guide'), findsOneWidget);
        expect(menuPanel, findsOneWidget);
        await capture('popover');
        await tester.tap(find.text('Close guide'));
        await tester.pumpAndSettle();
        expect(find.text('Filter guide'), findsNothing);

        final region = find.byKey(const ValueKey('components-region'));
        await reveal(region);
        // A select-only dropdown has no EditableText.
        await tester.tap(region);
        await tester.pumpAndSettle();
        expect(find.text('Mountains'), findsOneWidget);
        await tester.tap(find.text('Mountains'));
        await tester.pumpAndSettle();
        expect(find.text('Saint Catherine'), findsOneWidget);
        expect(find.text('Sharm El Sheikh'), findsNothing);
        expect(
          tester.widget<DropletLinearProgressIndicator>(coverage).value,
          .25,
        );

        final search = find.byKey(const ValueKey('components-search'));
        await reveal(search);
        await tester.tap(search);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText).last, 'nuw');
        await tester.pumpAndSettle();
        expect(find.text('Nuweiba'), findsOneWidget);
        await capture('search');
        await tester.tap(find.text('Nuweiba'));
        await tester.pumpAndSettle();

        final review = find.text('Current filters');
        await reveal(review);
        await tester.tap(review);
        await tester.pumpAndSettle();
        expect(find.text('Selected region: Mountains'), findsOneWidget);
        expect(find.text('Order: Recently added'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('components-selection')))
              .data,
          'Nuweiba',
        );
        await reveal(find.text('Open destination'));
        await capture('review');

        await tester.tap(find.text('Open destination'));
        await tester.pumpAndSettle();
        expect(find.text('Selected destination preview'), findsOneWidget);
        // Nested navigation does not replace the gallery shell.
        expect(find.byType(DropletNavigationBar), findsOneWidget);
        await capture('destination');
        await tester.tap(find.text('Back to workspace'));
        await tester.pumpAndSettle();
        expect(find.text('Plan a journey'), findsOneWidget);

        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }
}
