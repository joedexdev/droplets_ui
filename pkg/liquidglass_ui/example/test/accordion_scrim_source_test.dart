import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/accordion_tiles_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_scrim_demo.dart';

void main() {
  Future<void> mount(
    WidgetTester t,
    double width,
    Widget child, {
    Brightness brightness = Brightness.dark,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 520);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      WidgetsApp(
        color: const Color(0xff121315),
        pageRouteBuilder: <T>(s, b) =>
            PageRouteBuilder<T>(settings: s, pageBuilder: (c, a, v) => b(c)),
        home: LiquidBrightness(
          brightness: brightness,
          child: Center(child: child),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final width in [393.0, 680.0]) {
    testWidgets(
      'Tiles follow the source width and retain a usable alternate question at $width',
      (t) async {
        await mount(t, width, const AccordionTilesDemo());
        const open = 'When does the fast begin and end?';
        final surface = find.byKey(const ValueKey(open));
        final box = t.getRect(surface);
        expect(box.left, closeTo(width == 393 ? 0 : 116, .1));
        expect(box.width, closeTo(width == 393 ? 393 : 448, .1));
        final side =
            (t.widget<LiquidSurface>(surface).shape as RoundedRectangleBorder)
                .side;
        expect(side.color.a, closeTo(.79, .003));
        await t.tap(find.text('Who may leave the fast?'));
        await t.pumpAndSettle();
        expect(
          find.textContaining('The sick and the traveller'),
          findsOneWidget,
        );
      },
    );
  }
  testWidgets(
    'Tiles retain 48px phone input and match the desktop bordered header',
    (t) async {
      await mount(t, 680, const AccordionTilesDemo());
      final surface = find.byKey(const ValueKey('What is zakat al-fitr?'));
      final target = find.descendant(
        of: surface,
        matching: find.byType(LiquidActionTarget),
      );
      final desktop = defaultTargetPlatform == TargetPlatform.macOS;
      expect(t.getSize(surface).height, desktop ? 46 : 48);
      expect(t.getSize(target).height, desktop ? 44 : 48);
      expect(t.getRect(target).top - t.getRect(surface).top, desktop ? 1 : 0);
      await t.tap(target);
      await t.pumpAndSettle();
      expect(find.textContaining('A small charity'), findsOneWidget);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.android,
    }),
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'Scrim actions take their dark glass tone from the painted scene in $brightness',
      (t) async {
        await mount(t, 393, const ButtonScrimDemo(), brightness: brightness);
        final trip = find.widgetWithText(LiquidButton, 'Plan the trip');
        final film = find.widgetWithText(LiquidButton, 'Watch the film');
        for (final entry in [(trip, .35), (film, .15)]) {
          final tint = t.widget<LiquidButton>(entry.$1).material!.tint;
          expect(
            tint.toARGB32() & 0x00ffffff,
            0,
            reason: 'Scene is permanently dark, even inside a light catalog',
          );
          expect(tint.a, closeTo(entry.$2, .003));
          expect(t.getSize(entry.$1).height, 48);
        }
        await t.tap(film);
        await t.pumpAndSettle();
        expect(find.bySemanticsLabel('Film preview selected'), findsOneWidget);
      },
    );
  }
}
