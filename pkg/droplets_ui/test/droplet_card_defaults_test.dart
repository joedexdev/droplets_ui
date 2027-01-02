import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget card, {Brightness brightness = Brightness.light}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(size: Size(400, 400)),
        child: DropletBrightness(
          brightness: brightness,
          child: Center(child: SizedBox(width: 200, height: 160, child: card)),
        ),
      ),
    );

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('unconfigured card uses the current $brightness frosted face', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(const DropletCard(child: Text('Content')), brightness: brightness),
      );
      final face = tester.widget<DropletSurface>(find.byType(DropletSurface));
      expect(face.material, DropletMaterial.frostedFor(brightness));
      expect(face.material!.optics.bendMode, DropletBendMode.edge);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('liquid radial appearance is explicitly composable', (
    tester,
  ) async {
    final liquid = DropletCard.liquidMaterial(Brightness.dark);
    await tester.pumpWidget(
      host(
        DropletCard(material: liquid, child: const Text('Content')),
        brightness: Brightness.dark,
      ),
    );
    expect(
      tester.widget<DropletSurface>(find.byType(DropletSurface)).material,
      liquid,
    );
    expect(liquid.optics.bendMode, DropletBendMode.radial);
    expect(liquid.optics.bendDepth, .7);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shadow painter repaints when liquid mode toggles', (
    tester,
  ) async {
    Finder shadows() => find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter.runtimeType.toString() == '_CardShadow',
    );
    await tester.pumpWidget(host(const DropletCard(child: Text('Face'))));
    final face = tester.widget<CustomPaint>(shadows()).painter!;
    await tester.pumpWidget(
      host(
        DropletCard(
          material: DropletCard.liquidMaterial(Brightness.light),
          child: const Text('Liquid'),
        ),
      ),
    );
    final liquid = tester.widget<CustomPaint>(shadows()).painter!;
    expect(liquid.shouldRepaint(face), isTrue);
    expect(face.shouldRepaint(liquid), isTrue);
    expect(face.shouldRepaint(face), isFalse);
  });

  testWidgets('inherited and local material precedence remains explicit', (
    tester,
  ) async {
    const inherited = DropletMaterial.solid(Color(0xff005500));
    const local = DropletMaterial.solid(Color(0xff550000));
    await tester.pumpWidget(
      host(
        const DropletTheme(
          data: DropletThemeData(material: inherited),
          child: DropletCard(child: Text('Inherited')),
        ),
      ),
    );
    expect(
      tester.widget<DropletSurface>(find.byType(DropletSurface)).material,
      inherited,
    );
    await tester.pumpWidget(
      host(
        const DropletTheme(
          data: DropletThemeData(material: inherited),
          child: DropletCard(material: local, child: Text('Local')),
        ),
      ),
    );
    expect(
      tester.widget<DropletSurface>(find.byType(DropletSurface)).material,
      local,
    );
  });
}
