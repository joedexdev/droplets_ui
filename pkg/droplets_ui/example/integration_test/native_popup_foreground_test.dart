import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/cohesion_painter_probe.dart';
import 'package:material_ui/material_ui.dart';

import 'native_test_helpers.dart';

const _material = DropletMaterial(tint: Color(0x00FFFFFF));
const _red = Color(0xFFFF0020);
const _green = Color(0xFF00EF30);
const _blue = Color(0xFF0020FF);
final _glass = find.byType(DropletCohesionSurface);
final _retained = find.byWidgetPredicate(
  (w) => w is RawImage && w.debugImageLabel == 'liquid-popup-foreground',
);

bool _shader() =>
    _glass.evaluate().length == 1 &&
    find
            .descendant(
              of: _glass,
              matching: find.byWidgetPredicate(
                (w) => w is CustomPaint && isActualCohesionPainter(w.painter),
              ),
            )
            .evaluate()
            .length ==
        1;

Widget _mark(Color color, {Key? key}) => SizedBox(
  key: key,
  width: 14,
  height: 14,
  child: ColoredBox(color: color),
);

Widget _label(String name, Color color) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [_mark(color), const SizedBox(width: 8), Text(name)],
);

// Inspect the actual painted entry's widget ancestors, not a duplicate
// numerical progress variable or an intrinsic sizing copy.
(double, double)? _motion(Finder row) {
  final matches = row.evaluate().toList();
  if (matches.length != 1) return null;
  double? dy, opacity;
  matches.single.visitAncestorElements((element) {
    final w = element.widget;
    if (w is Transform && !w.transformHitTests && dy == null) {
      dy = w.transform.storage[13];
    }
    if (w is Opacity && opacity == null) opacity = w.opacity;
    return dy == null || opacity == null;
  });
  return dy == null || opacity == null ? null : (opacity!, dy!);
}

Future<void> _until(
  WidgetTester tester,
  bool Function() done,
  String label,
) => pollUntil(
  tester,
  done,
  label,
  maxIterations: 1800,
  timeout: const Duration(seconds: 45),
  step: const Duration(milliseconds: 8),
  delay: const Duration(milliseconds: 2),
  checkAfterStep: true,
  onFail: () =>
      '$label; shader=${_shader()} retained=${_retained.evaluate().length} '
      'scheduled=${tester.binding.hasScheduledFrame} dilation=$timeDilation',
);

Future<ui.Image> _source(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      await DropletCohesionSurface.precache(_material);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      for (var x = 0; x < 800; x += 16) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), 0, 16, 600),
          Paint()
            ..color = x % 32 == 0
                ? const Color(0xFF303030)
                : const Color(0xFFCCCCCC),
        );
      }
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(800, 600);
      } finally {
        picture.dispose();
      }
    }))!;

Future<Set<int>> _colors(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final result = <int>{};
  for (var offset = 0; offset < data.lengthInBytes; offset += 4) {
    final r = data.getUint8(offset), g = data.getUint8(offset + 1);
    final b = data.getUint8(offset + 2), a = data.getUint8(offset + 3);
    if (a < 240) continue;
    if (r > 220 && g < 45 && b < 75) result.add(0);
    if (g > 210 && r < 45 && b < 75) result.add(1);
    if (b > 220 && r < 45 && g < 75) result.add(2);
  }
  return result;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final select in [false, true]) {
    testWidgets(
      '${select ? "Select" : "Dropdown"} actual entry rise, exit pixels and interrupted ownership',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 600);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final policy = binding.framePolicy;
        final oldDilation = timeDilation;
        binding.framePolicy =
            LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
        final image = await _source(tester);
        final menu = MenuController();
        final values = <int?>[];
        final witnesses = <ui.Image>[];
        const iconKey = ValueKey('native-entry-icon');
        Finder row(String text) => select
            ? find
                  .descendant(
                    of: find.byType(DropletMenuItemButton),
                    matching: find.text(text),
                  )
                  .hitTestable()
            : find.text(text).hitTestable();
        Future<void> open() async {
          if (select) {
            menu.open();
          } else {
            await tester.tap(find.text('Options'));
          }
        }

        Future<void> close() async {
          if (select) {
            menu.close();
          } else {
            await tester.tapAt(const Offset(8, 8));
          }
        }

        try {
          final control = select
              ? DropletDropdownMenu<int>(
                  source: DropletImageSource(image),
                  material: _material,
                  menuController: menu,
                  selectOnly: true,
                  width: 240,
                  onSelected: values.add,
                  dropdownMenuEntries: [
                    DropletDropdownMenuEntry(
                      value: 1,
                      label: 'First',
                      labelWidget: _label('First', _red),
                      leadingIcon: _mark(_green, key: iconKey),
                    ),
                    DropletDropdownMenuEntry(
                      value: 2,
                      label: 'Disabled',
                      enabled: false,
                      labelWidget: _label('Disabled', _green),
                    ),
                    DropletDropdownMenuEntry(
                      value: 3,
                      label: 'Last',
                      labelWidget: _label('Last', _blue),
                    ),
                  ],
                )
              : DropletPopupMenuButton<int>(
                  source: DropletImageSource(image),
                  material: _material,
                  position: DropletPopupMenuPosition.under,
                  offset: const Offset(0, 12),
                  onSelected: values.add,
                  child: const Text('Options'),
                  itemBuilder: (_) => [
                    DropletPopupMenuItem(
                      value: 1,
                      child: _label('First', _red),
                    ),
                    DropletPopupMenuItem(
                      value: 2,
                      enabled: false,
                      child: _label('Disabled', _green),
                    ),
                    DropletPopupMenuItem(
                      value: 3,
                      child: _label('Last', _blue),
                    ),
                  ],
                );
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    RawImage(image: image, fit: BoxFit.fill),
                    Align(alignment: const Alignment(0, -.65), child: control),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          timeDilation = 8;
          await open();
          var sawRise = false, sawStagger = false, sawIcon = !select;
          var fullFrames = 0;
          await _until(tester, () {
            if (!_shader()) return false;
            final first = _motion(row('First'));
            final last = _motion(row('Last'));
            if (first == null || last == null) return false;
            if (first.$1 > 0 && first.$1 < 1) {
              expect(first.$2, closeTo(6 * (1 - first.$1), .001));
              sawRise = true;
            }
            if (last.$1 > 0 && last.$1 < 1) {
              expect(last.$2, closeTo(6 * (1 - last.$1), .001));
              sawRise = true;
            }
            sawStagger |= last.$2 > first.$2 + .25;
            if (select) {
              final icon = _motion(find.byKey(iconKey).hitTestable());
              if (icon != null && first.$2 > .25 && first.$1 > 0) {
                expect(icon.$1, closeTo(first.$1, .001));
                expect(icon.$2, closeTo(first.$2, .001));
                sawIcon = true;
              }
            }
            if (first == (1.0, 0.0) && last == (1.0, 0.0)) {
              timeDilation = 1;
              fullFrames++;
            } else {
              fullFrames = 0;
            }
            return fullFrames >= 3;
          }, 'actual entry reveal');
          expect(sawRise, isTrue);
          expect(sawStagger, isTrue);
          expect(sawIcon, isTrue);
          expect(_retained, findsNothing);
          final lease = tester
              .widget<DropletCohesionSurface>(_glass)
              .source
              .image;
          await tester.tap(row('Disabled'), warnIfMissed: false);
          await tester.pump();
          expect(values, isEmpty);
          timeDilation = 8;
          await close();
          await _until(tester, () {
            if (!_shader() || _retained.evaluate().isEmpty) return false;
            final parts = _retained.evaluate().toList();
            final fades = parts
                .map((e) => _motion(find.byWidget(e.widget)))
                .toList();
            return fades.every(
              (fade) => fade != null && fade.$1 > 0 && fade.$1 < 1,
            );
          }, 'native foreground persists with real exit fade');
          expect(row('First'), findsNothing);
          expect(row('Last'), findsNothing);
          expect(_retained, findsNWidgets(select ? 4 : 3));
          for (final element in _retained.evaluate()) {
            final finder = find.byWidget(element.widget);
            expect(
              find.ancestor(
                of: finder,
                matching: find.byWidgetPredicate(
                  (w) => w is IgnorePointer && w.ignoring,
                ),
              ),
              findsWidgets,
            );
            expect(
              find.ancestor(
                of: finder,
                matching: find.byWidgetPredicate(
                  (w) => w is ExcludeSemantics && w.excluding,
                ),
              ),
              findsWidgets,
            );
            final part = element.widget as RawImage;
            witnesses.add(part.image!.clone());
          }
          expect(
            tester.widget<DropletCohesionSurface>(_glass).source.image,
            same(lease),
          );
          // Interrupt while the exit images still have visible opacity. Their
          // ownership must disappear immediately; no stale picture can overlap
          // the newly opened native rows. The existing body lease stays intact.
          await open();
          await tester.pump();
          expect(_retained, findsNothing);
          expect(
            tester.widget<DropletCohesionSurface>(_glass).source.image,
            same(lease),
          );
          await tester.pump();
          // The engine only records open-handle traces in debug builds.
          if (kDebugMode) {
            for (final witness in witnesses) {
              expect(witness.debugGetOpenHandleStackTraces(), hasLength(1));
            }
          }
          final colors = await tester.runAsync(() async {
            final all = <int>{};
            for (final witness in witnesses) {
              all.addAll(await _colors(witness));
            }
            return all;
          });
          expect(colors, {
            0,
            1,
            2,
          }, reason: 'actual retained native marker pixels');
          timeDilation = 1;
          await _until(
            tester,
            () => _motion(row('Last')) == (1.0, 0.0),
            'reopened native foreground',
          );
          await tester.tap(row('Last'));
          await tester.pump();
          expect(values, [3]);
          await _until(
            tester,
            () => _glass.evaluate().isEmpty && _retained.evaluate().isEmpty,
            'final return released',
          );
          expect(tester.takeException(), isNull);
        } finally {
          timeDilation = oldDilation;
          await tester.pumpWidget(const SizedBox.shrink());
          for (final witness in witnesses) {
            witness.dispose();
          }
          image.dispose();
          binding.framePolicy = policy;
        }
      },
    );
  }
}
