import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/cohesion_painter_probe.dart';
// ignore: implementation_imports
import 'package:droplets_ui/src/controls/droplet_optical_submenu.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/menu_basic_demo.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(660, 460);
const _parentMaterial = DropletMaterial(tint: Color(0x55FFFFFF));
final _material = DropletOpticalSubmenu.referenceMaterial(Brightness.light);
final _card = find.byKey(const ValueKey('submenu-radial-card'));
final _surface = find.descendant(
  of: _card,
  matching: find.byType(DropletSurface),
);
final _parent = find.byType(DropletCohesionSurface);

class _Grid extends CustomPainter {
  const _Grid();

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFF080A16),
      Color(0xFFFDF9E3),
      Color(0xFFDC253E),
      Color(0xFF153BBD),
      Color(0xFF36E369),
      Color(0xFFEFB629),
    ];
    final paint = Paint();
    for (var y = 0; y * 21 < size.height; y++) {
      for (var x = 0; x * 15 < size.width; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * 15.0, y * 21.0, 15, 21),
          paint..color = colors[(x + y * 5 + x ~/ 3) % colors.length],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}

bool _actual() =>
    _surface.evaluate().length == 1 &&
    find
            .descendant(
              of: _surface,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is CustomPaint &&
                    w.painter.runtimeType.toString() == '_ExplicitPainter',
              ),
            )
            .evaluate()
            .length ==
        1;

bool _parentActual() =>
    _parent.evaluate().length == 1 &&
    find
            .descendant(
              of: _parent,
              matching: find.byWidgetPredicate(
                (w) => w is CustomPaint && isActualCohesionPainter(w.painter),
              ),
            )
            .evaluate()
            .length ==
        1;

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String reason,
) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 1500; i++) {
    expect(tester.takeException(), isNull);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 8));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 3)),
    );
  }
  fail(reason);
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync<Uint8List>(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        expect((image.width, image.height), (660, 460));
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

int _delta(Uint8List a, Uint8List b, int i) => math.max(
  (a[i] - b[i]).abs(),
  math.max((a[i + 1] - b[i + 1]).abs(), (a[i + 2] - b[i + 2]).abs()),
);

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(900, 700);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _host(Widget child, {bool reduced = false}) => MaterialApp(
  theme: ThemeData.light(),
  home: Scaffold(
    body: MediaQuery(
      data: MediaQueryData(
        size: const Size(900, 700),
        devicePixelRatio: 1,
        disableAnimations: reduced,
      ),
      child: Center(child: child),
    ),
  ),
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'nested native menu has independent mapped radial card and passive return',
    (tester) async {
      _viewport(tester);
      final policy = binding.framePolicy;
      final oldDilation = timeDilation;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      final stage = GlobalKey();
      final scene = DropletSceneController();
      final parent = MenuController();
      final parentFocus = FocusNode(debugLabel: 'parent');
      final subFocus = FocusNode(debugLabel: 'submenu');
      final itemFocus = FocusNode(debugLabel: 'child row');
      final selected = <int>[];
      var opens = 0, closes = 0;
      ui.Image? retained;
      const itemStyle = DropletButtonStyle(
        overlayColor: WidgetStatePropertyAll(Colors.transparent),
        backgroundColor: WidgetStatePropertyAll(Colors.transparent),
      );

      Widget fixture({bool reduced = false}) => _host(
        RepaintBoundary(
          key: stage,
          child: SizedBox.fromSize(
            size: _size,
            child: DropletScene(
              controller: scene,
              pixelRatio: 1,
              background: const CustomPaint(
                painter: _Grid(),
                child: SizedBox.expand(),
              ),
              child: Navigator(
                pages: [
                  MaterialPage<void>(
                    key: const ValueKey('native-menu-stage'),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Align(
                        alignment: const Alignment(-.6, -.35),
                        child: DropletMenuAnchor(
                          material: _parentMaterial,
                          controller: parent,
                          childFocusNode: parentFocus,
                          builder: (_, menu, _) => TextButton(
                            focusNode: parentFocus,
                            onPressed: menu.open,
                            child: const Text('Open parent'),
                          ),
                          menuChildren: [
                            DropletMenuItemButton(
                              onPressed: () => selected.add(7),
                              child: const Text('Save'),
                            ),
                            DropletOpticalSubmenu(
                              focusNode: subFocus,
                              material: _material,
                              onOpen: () => opens++,
                              onClose: () => closes++,
                              menuChildren: [
                                DropletMenuItemButton(
                                  focusNode: itemFocus,
                                  style: itemStyle,
                                  onPressed: () => selected.add(17),
                                  child: const SizedBox(
                                    width: 150,
                                    child: Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text('Archive item'),
                                    ),
                                  ),
                                ),
                                const DropletMenuItemButton(
                                  style: itemStyle,
                                  child: SizedBox(
                                    width: 150,
                                    child: Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text('Disabled item'),
                                    ),
                                  ),
                                ),
                                DropletMenuItemButton(
                                  style: itemStyle,
                                  onPressed: () => selected.add(42),
                                  child: const SizedBox(
                                    width: 150,
                                    child: Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text('Move item'),
                                    ),
                                  ),
                                ),
                              ],
                              child: const Text('Move to'),
                            ),
                            DropletMenuItemButton(
                              onPressed: () => selected.add(9),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                onDidRemovePage: (_) {},
              ),
            ),
          ),
        ),
        reduced: reduced,
      );

      try {
        await tester.runAsync<void>(
          () => DropletCohesionSurface.precache(_parentMaterial),
        );
        await tester.runAsync<void>(
          () => DropletSurface.precache(_material, explicitSource: true),
        );
        await tester.pumpWidget(fixture());
        await _until(
          tester,
          () => scene.captureCount > 0,
          'actual scene capture',
        );
        await tester.pumpAndSettle();
        parentFocus.requestFocus();
        await tester.pump();
        await tester.tap(find.text('Open parent'));
        await _until(tester, _parentActual, 'parent grow shader');
        await tester.pumpAndSettle();
        final root = tester.widget<DropletCohesionSurface>(_parent);
        final rootElement = tester.element(_parent);
        final rootBounds = root.geometry.rawBounds.shift(
          tester.getTopLeft(_parent),
        );
        final subIdentity = tester.element(find.byType(DropletSubmenuButton));
        final captures = scene.captureCount;
        expect(captures, 1);

        subFocus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await _until(
          tester,
          _actual,
          'independent native radial submenu shader',
        );
        await tester.pumpAndSettle();
        expect(parent.isOpen, isTrue);
        expect(opens, 1);
        expect(_parentActual(), isTrue);
        expect(tester.element(_parent), same(rootElement));
        expect(
          tester.widget<DropletCohesionSurface>(_parent).geometry,
          root.geometry,
        );
        expect(
          tester.widget<DropletCohesionSurface>(_parent).source.image,
          same(root.source.image),
        );
        expect(
          tester.element(find.byType(DropletSubmenuButton)),
          same(subIdentity),
        );
        expect(find.text('Archive item'), findsOneWidget);
        expect(find.text('Move item'), findsOneWidget);
        expect(scene.captureCount, captures);
        final surface = tester.widget<DropletSurface>(_surface);
        expect(surface.material, _material);
        expect(surface.source!.isValid, isTrue);
        final lease = surface.source!.image;
        retained = lease.clone();
        expect((retained.width, retained.height), (660, 460));
        final stageTop = tester.getTopLeft(find.byKey(stage));
        final bounds = tester.getRect(_surface).shift(-stageTop);
        final region = surface.source!.region;
        expect(region.left, closeTo(bounds.left, .05));
        expect(region.top, closeTo(bounds.top, .05));
        expect(region.width, closeTo(bounds.width, .05));
        expect(region.height, closeTo(bounds.height, .05));
        final rootLocal = rootBounds.shift(-stageTop);
        final textBounds = [
          for (final text in ['Archive item', 'Disabled item', 'Move item'])
            tester.getRect(find.text(text)).shift(-stageTop).inflate(6),
        ];
        final actual = await _capture(tester, stage);

        // Native left-arrow closes the submenu but retains the parent. Only
        // the separate radial card survives for its passive 100ms fade.
        // Sample real native frames at a slower scheduler rate, rather than
        // assume a debug Windows frame consumes exactly the pump duration.
        timeDilation = 8;
        await tester.pump();
        itemFocus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        expect(closes, 1);
        expect(parent.isOpen, isTrue);
        expect(find.text('Archive item'), findsNothing);
        expect(_card, findsOneWidget);
        expect(
          tester.widget<DropletSurface>(_surface).source!.image,
          same(lease),
        );
        final returning = tester.getRect(_surface);
        expect(
          returning.center.dx,
          closeTo(bounds.center.dx + stageTop.dx, .05),
        );
        expect(
          returning.center.dy,
          closeTo(bounds.center.dy + stageTop.dy, .05),
        );
        final returnStart = Stopwatch()..start();
        await tester.pump(const Duration(milliseconds: 160));
        expect(_card, findsOneWidget);
        expect(tester.getSize(_surface).width, lessThan(bounds.width));
        debugPrint(
          'NESTED_MENU_RETURN wall=${returnStart.elapsed} dilation=$timeDilation width=${tester.getSize(_surface).width} original=${bounds.width}',
        );
        expect(
          tester.widget<DropletSurface>(_surface).source!.image,
          same(lease),
        );
        await tester.pumpAndSettle();
        timeDilation = oldDilation;
        expect(_card, findsNothing);
        expect(parent.isOpen, isTrue);
        expect(subFocus.hasFocus, isTrue);
        expect(
          tester.element(find.byType(DropletSubmenuButton)),
          same(subIdentity),
        );
        expect(scene.captureCount, captures);

        // Reopen using the same native row, then choose a typed value.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await _until(tester, _actual, 'reopened nested radial card');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Disabled item'), warnIfMissed: false);
        await tester.pump();
        expect(selected, isEmpty);
        expect(parent.isOpen, isTrue);
        await tester.tap(find.text('Move item'));
        await tester.pumpAndSettle();
        expect(selected, [42]);
        expect(parent.isOpen, isFalse);
        expect(_card, findsNothing);
        expect(scene.captureCount, captures);

        // Same retained background and measured region, with independently
        // rendered explicit radial card versus a zero-refraction control.
        final sourceImage = retained;
        Future<Uint8List> oracle(DropletMaterial material) async {
          await tester.pumpWidget(
            _host(
              RepaintBoundary(
                key: stage,
                child: SizedBox.fromSize(
                  size: _size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RawImage(
                        image: sourceImage,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                      ),
                      Positioned.fromRect(
                        rect: bounds,
                        child: DropletCard(
                          key: const ValueKey('submenu-radial-card'),
                          shape: DropletOpticalSubmenu.shape,
                          material: material,
                          renderer: DropletRenderMode.explicit,
                          source: DropletImageSource(sourceImage, rect: region),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await _until(tester, _actual, 'explicit radial oracle');
          await tester.pump();
          return _capture(tester, stage);
        }

        final expected = await oracle(_material);
        final flat = await oracle(
          _material.copyWith(optics: _material.optics.copyWith(refraction: 0)),
        );
        final interior = RRect.fromRectAndRadius(
          bounds.deflate(3),
          const Radius.circular(21),
        );
        var count = 0, sum = 0, witnesses = 0, closer = 0;
        for (var y = 0; y < _size.height; y++) {
          for (var x = 0; x < _size.width; x++) {
            final p = Offset(x + .5, y + .5);
            if (!interior.contains(p) ||
                rootLocal.inflate(3).contains(p) ||
                textBounds.any((r) => r.contains(p))) {
              continue;
            }
            final i = (y * _size.width.toInt() + x) * 4;
            final error = _delta(actual, expected, i);
            sum += error;
            count++;
            if (_delta(expected, flat, i) > 6) {
              witnesses++;
              if (error < _delta(actual, flat, i)) closer++;
            }
          }
        }
        expect(count, greaterThan(1000));
        debugPrint(
          'NESTED_MENU_RADIAL mae=${sum / count} closer=$closer/$witnesses',
        );
        expect(sum / count, lessThan(2.5));
        expect(witnesses, greaterThan(30));
        expect(closer, greaterThan(witnesses * .65));

        // Reduced motion keeps the actual native menu rows and behavior
        // without allocating or retaining a radial card.
        await tester.pumpWidget(fixture(reduced: true));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open parent'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Move to'));
        await tester.pumpAndSettle();
        expect(find.text('Archive item'), findsOneWidget);
        expect(_card, findsNothing);
        await tester.tap(find.text('Archive item'));
        await tester.pumpAndSettle();
        expect(selected, [42, 17]);
        expect(parent.isOpen, isFalse);
        expect(_card, findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        timeDilation = oldDilation;
        await tester.pumpWidget(const SizedBox.shrink());
        retained?.dispose();
        scene.dispose();
        parentFocus.dispose();
        subFocus.dispose();
        itemFocus.dispose();
        binding.framePolicy = policy;
      }
    },
  );

  testWidgets(
    'pinned Menu demo opens independent optical submenu and native selection',
    (tester) async {
      _viewport(tester);
      final policy = binding.framePolicy;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      try {
        await tester.runAsync<void>(
          () => DropletSurface.precache(_material, explicitSource: true),
        );
        await tester.pumpWidget(_host(const MenuBasicDemo()));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byWidgetPredicate(
            (widget) => widget is DropletIconButton && widget.tooltip == 'More',
          ),
        );
        await _until(tester, _parentActual, 'pinned parent Menu shader');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Move to'));
        await _until(
          tester,
          _actual,
          'pinned independent submenu radial shader',
        );
        await tester.pumpAndSettle();
        expect(_parentActual(), isTrue);
        expect(tester.widget<DropletSurface>(_surface).material, _material);
        expect(find.byType(DropletSubmenuButton), findsOneWidget);
        expect(find.text('Archive'), findsOneWidget);
        await tester.tap(find.text('Archive'));
        await tester.pumpAndSettle();
        expect(find.text('Selected: Move to Archive'), findsOneWidget);
        expect(_card, findsNothing);
        expect(_parent, findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        binding.framePolicy = policy;
      }
    },
  );
}
