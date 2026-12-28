import 'package:droplets_ui/src/controls/droplet_popup_route.dart'
    show DropletPopupPanelMarker;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/cohesion_painter_probe.dart';
import 'package:material_ui/material_ui.dart';

const _material = DropletMaterial(tint: Color(0x00FFFFFF));
final _surface = find.byType(DropletCohesionSurface);
const _samplingDilation = 8.0;

DropletCohesionSurface _glass(WidgetTester tester) =>
    tester.widget<DropletCohesionSurface>(_surface);

bool _actual() =>
    _surface.evaluate().length == 1 &&
    find
            .descendant(
              of: _surface,
              matching: find.byWidgetPredicate(
                (w) => w is CustomPaint && isActualCohesionPainter(w.painter),
              ),
            )
            .evaluate()
            .length ==
        1;

Future<ui.Image> _source(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      await DropletCohesionSurface.precache(_material);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      const colors = [Color(0xFF174E98), Color(0xFFF3DB49), Color(0xFFCB384A)];
      final paint = Paint();
      for (var y = 0; y < 600; y += 13) {
        for (var x = 0; x < 800; x += 17) {
          canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 17, 13),
            paint..color = colors[(x ~/ 17 + y ~/ 13) % 3],
          );
        }
      }
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(800, 600);
      } finally {
        picture.dispose();
      }
    }))!;

Widget _host(ui.Image image, Widget child) => MaterialApp(
  home: Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        RawImage(image: image, fit: BoxFit.fill),
        Align(alignment: const Alignment(0, -.65), child: child),
      ],
    ),
  ),
);

Future<Duration?> _pump(WidgetTester tester) async {
  Duration? frame;
  tester.binding.addPostFrameCallback((timestamp) => frame = timestamp);
  await tester.pump(const Duration(milliseconds: 8));
  await tester.runAsync<void>(
    () => Future<void>.delayed(const Duration(milliseconds: 2)),
  );
  expect(tester.takeException(), isNull);
  return frame;
}

Future<void> _until(
  WidgetTester tester,
  bool Function(Duration? frame) predicate,
  String reason, {
  required String Function() diagnostics,
}) async {
  final watch = Stopwatch()..start();
  Duration? frame;
  for (var i = 0; i < 1800; i++) {
    if (predicate(frame)) return;
    if (watch.elapsed > const Duration(seconds: 45)) break;
    frame = await _pump(tester);
  }
  fail(
    '$reason after ${watch.elapsed}; ${diagnostics()}; '
    'scheduled=${tester.binding.hasScheduledFrame}, '
    'transient=${tester.binding.transientCallbackCount}, '
    'dilation=$timeDilation',
  );
}

double _rectError(Rect a, Rect b) => [
  (a.left - b.left).abs(),
  (a.top - b.top).abs(),
  (a.right - b.right).abs(),
  (a.bottom - b.bottom).abs(),
].reduce(math.max);

double _opacity(WidgetTester tester, Finder row) {
  if (row.evaluate().length != 1) return -1;
  final fades = tester.widgetList<Opacity>(
    find.ancestor(of: row, matching: find.byType(Opacity)),
  );
  if (fades.isEmpty) return -1;
  return fades.fold(1.0, (value, fade) => math.min(value, fade.opacity));
}

// Measure the actual native panel Material above the native entry, not the
// optical body or an expected height derived from the list's item count.
Rect? _panelOf(Finder row, bool select) {
  final matches = row.evaluate().toList();
  if (matches.length != 1) return null;
  var sawEntry = false;
  Rect? result;
  matches.single.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is Offstage && widget.offstage ||
        widget is Visibility && !widget.visible) {
      result = null;
      return false;
    }
    if (widget is Scaffold ||
        widget is Overlay ||
        widget is DropletDropdownMenu<int> ||
        widget is DropletPopupMenuButton<int>) {
      return false;
    }
    if (select
        ? widget is DropletMenuItemButton
        : widget is DropletPopupMenuItem<int>) {
      sawEntry = true;
    }
    if (sawEntry && result == null && widget is DropletPopupPanelMarker) {
      final box = element.findRenderObject();
      if (box is RenderBox &&
          box.attached &&
          box.hasSize &&
          box.size.isFinite &&
          !box.size.isEmpty) {
        result = box.localToGlobal(Offset.zero) & box.size;
      }
    }
    return true;
  });
  return result;
}

double _geometryError(DropletCohesionGeometry a, DropletCohesionGeometry b) {
  if (a.shapes.length != b.shapes.length) return double.infinity;
  var error = (a.smoothness - b.smoothness).abs();
  for (var i = 0; i < a.shapes.length; i++) {
    error = math.max(error, _rectError(a.shapes[i].bounds, b.shapes[i].bounds));
  }
  return error;
}

class _Trace {
  final opening = <DropletCohesionGeometry>[];
  late Rect anchor, panel;
  late ui.Image lease;
  bool down = true;
  String _last = 'no sampled opening frame';
  final _returnProgress = <double>[];
  final _observedReturnProgress = <double>[];
  Duration? _lastReturnFrame;

  double progress(DropletCohesionGeometry geometry) {
    if (geometry.shapes.length < 2) return 0;
    final body = geometry.shapes.last.bounds;
    final start = down ? anchor.bottom - 1 : anchor.top + 1;
    final end = down ? panel.bottom : panel.top;
    return ((down ? body.bottom : body.top) - start) / (end - start);
  }

  Future<void> record(
    WidgetTester tester,
    Finder trigger,
    Finder first,
    Finder disabled,
    Finder last, {
    required bool select,
    bool witnessOpening = true,
  }) async {
    var sawStagger = false;
    var stableFrames = 0;
    Duration? sampledFrame;
    DropletCohesionGeometry? terminal;
    ui.Image? terminalLease;

    await _until(
      tester,
      (frame) {
        if (frame == null || frame == sampledFrame) return false;
        sampledFrame = frame;
        final firstOpacity = _opacity(tester, first);
        final disabledOpacity = _opacity(tester, disabled);
        final lastOpacity = _opacity(tester, last);
        final firstPanel = _panelOf(first, select);
        final lastPanel = _panelOf(last, select);
        final anchorRect = trigger.evaluate().length == 1
            ? tester.getRect(trigger)
            : null;
        final actual = _actual();
        _last =
            'surfaces=${_surface.evaluate().length} shader=$actual '
            'anchor=$anchorRect panel=$firstPanel/$lastPanel '
            'opacity=$firstOpacity/$disabledOpacity/$lastOpacity '
            'openingSamples=${opening.length} stagger=$sawStagger';
        if (!actual) {
          stableFrames = 0;
          terminal = null;
          return false;
        }
        final glass = _glass(tester);
        final g = glass.geometry;
        if (g.shapes.length == 2 &&
            (opening.isEmpty || _geometryError(opening.last, g) > .0001)) {
          opening.add(g);
        }
        if (firstOpacity >= 0 && lastOpacity >= 0) {
          sawStagger |= firstOpacity > lastOpacity + .15;
        }
        _last +=
            ' shapes=${g.shapes.map((s) => s.bounds).toList()} '
            'smoothness=${g.smoothness} sourceValid=${glass.source.isValid}';
        if (g.shapes.length != 2 ||
            anchorRect == null ||
            firstPanel == null ||
            lastPanel == null ||
            _rectError(firstPanel, lastPanel) > .01) {
          stableFrames = 0;
          terminal = null;
          return false;
        }
        final origin = tester.getTopLeft(_surface);
        final a = anchorRect.shift(-origin);
        final b = firstPanel.shift(-origin);
        final opensDown = b.top >= a.top;
        final start = opensDown ? a.bottom - 1 : a.top + 1;
        final end = opensDown ? b.bottom : b.top;
        final body = g.shapes.last.bounds;
        final p =
            ((opensDown ? body.bottom : body.top) - start) / (end - start);
        final anchorError = _rectError(g.shapes.first.bounds, a);
        final panelError = _rectError(body, b);
        // Densely sample the comparable opening trajectory. Once the far edge
        // is beyond the comparison interval, normal scheduler speed lets the
        // long recoil tail settle without multiplying the wall-clock budget.
        if (p >= .92 && timeDilation == _samplingDilation) timeDilation = 1;
        final ready =
            glass.source.isValid &&
            g.smoothness == 0 &&
            anchorError <= .01 &&
            panelError <= .01 &&
            firstOpacity == 1 &&
            disabledOpacity == 1 &&
            lastOpacity == 1;
        if (ready) {
          stableFrames =
              terminal != null &&
                  _geometryError(terminal!, g) <= .0001 &&
                  identical(terminalLease, glass.source.image)
              ? stableFrames + 1
              : 1;
          terminal = g;
          terminalLease = glass.source.image;
        } else {
          stableFrames = 0;
          terminal = null;
        }
        _last +=
            ' progress=$p anchorError=$anchorError panelError=$panelError '
            'stableFrames=$stableFrames';
        return stableFrames >= 3;
      },
      'real native stretch opening settled',
      diagnostics: () => _last,
    );
    if (witnessOpening) {
      expect(opening.length, greaterThan(8), reason: _last);
      expect(sawStagger, isTrue, reason: _last);
    }
    debugPrint('POPUP_STRETCH_OPEN ${select ? "Select" : "Dropdown"} $_last');
    final settled = _glass(tester);
    anchor = settled.geometry.shapes.first.bounds;
    panel = settled.geometry.shapes.last.bounds;
    down = panel.top >= anchor.top;
    lease = settled.source.image;
    expect(settled.geometry.smoothness, 0);
    expect(settled.source.isValid, isTrue);
    if (!witnessOpening) return;
    expect(opening.any((g) => g.smoothness > .5), isTrue);
    // A fixed trigger would pass the old scalar geometry test. Require the
    // independent bridge/recoil to actually move the optical trigger.
    expect(
      opening.any((g) => _rectError(g.shapes.first.bounds, anchor) > .25),
      isTrue,
    );
  }

  int comparisons = 0;

  void checkReturn(WidgetTester tester, Duration? frame) {
    final actual = _glass(tester);
    expect(actual.source.image, same(lease));
    expect(actual.source.isValid, isTrue);
    final g = actual.geometry;
    final p = progress(g);
    if (frame == null || _lastReturnFrame == frame) return;
    _lastReturnFrame = frame;
    if (p < .12 || p > .88) return;
    _observedReturnProgress.add(p);
    if (_returnProgress.any((previous) => (previous - p).abs() < .001)) return;
    final i = opening.indexWhere((sample) => progress(sample) >= p);
    if (i <= 0) return;
    final a = opening[i - 1], b = opening[i];
    final pa = progress(a), pb = progress(b);
    // Do not compare across a skipped native frame or a topology change.
    if (pb - pa > .12 || pb <= pa) return;
    final expected = DropletCohesionGeometry.lerp(a, b, (p - pa) / (pb - pa));
    expect(
      _rectError(g.shapes.first.bounds, expected.shapes.first.bounds),
      lessThan(1),
    );
    expect(
      _rectError(g.shapes.last.bounds, expected.shapes.last.bounds),
      lessThan(1.5),
    );
    expect(g.smoothness, closeTo(expected.smoothness, 1));
    _returnProgress.add(p);
    comparisons++;
  }

  String returnDiagnostics(WidgetTester tester) {
    final glass = _surface.evaluate().length == 1 ? _glass(tester) : null;
    final g = glass?.geometry;
    return 'surfaces=${_surface.evaluate().length} shader=${_actual()} '
        'progress=${g == null ? null : progress(g)} '
        'shapes=${g?.shapes.map((s) => s.bounds).toList()} '
        'smoothness=${g?.smoothness} sourceValid=${glass?.source.isValid} '
        'comparisons=$comparisons '
        'acceptedProgress=$_returnProgress observedProgress=$_observedReturnProgress '
        'openingSamples=${opening.length}';
  }

  Future<void> finishReturn(WidgetTester tester) async {
    await _until(
      tester,
      (frame) {
        if (_surface.evaluate().isEmpty) return true;
        expect(_actual(), isTrue);
        checkReturn(tester, frame);
        return false;
      },
      'passive recorded return completed',
      diagnostics: () => returnDiagnostics(tester),
    );
    expect(
      comparisons,
      greaterThanOrEqualTo(3),
      reason: returnDiagnostics(tester),
    );
    debugPrint('POPUP_STRETCH_RETURN ${returnDiagnostics(tester)}');
  }
}

/// The helper test checks exact timestamps/26:11 interpolation. These native
/// gates compare actual optical outlines at matching far-edge progress,
/// avoiding false failures from wall-clock frame jitter or native layout.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final select in [false, true]) {
    testWidgets(
      '${select ? 'Select' : 'Dropdown'} native recorded stretch return and reopen',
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
        final text = TextEditingController();
        final focus = FocusNode();
        final values = <int?>[];
        var canceled = 0;
        final trigger = select
            ? find.byType(DropletDropdownMenu<int>)
            : find.byType(DropletPopupMenuButton<int>);
        Finder row(String name) => select
            ? find
                  .descendant(
                    of: find.byType(DropletMenuItemButton),
                    matching: find.text(name),
                  )
                  .hitTestable()
            : find.text(name);
        Future<void> open() async {
          if (select) {
            menu.open();
          } else {
            await tester.tap(find.text('Options'));
          }
        }

        Future<void> cancel() async {
          if (select) {
            menu.close();
          } else {
            await tester.tapAt(const Offset(8, 8));
          }
        }

        try {
          await tester.pumpWidget(
            _host(
              image,
              select
                  ? DropletDropdownMenu<int>(
                      material: _material,
                      source: DropletImageSource(image),
                      menuController: menu,
                      controller: text,
                      focusNode: focus,
                      selectOnly: true,
                      width: 220,
                      initialSelection: 1,
                      onSelected: values.add,
                      dropdownMenuEntries: const [
                        DropletDropdownMenuEntry(value: 1, label: 'First'),
                        DropletDropdownMenuEntry(
                          value: 2,
                          label: 'Disabled',
                          enabled: false,
                        ),
                        DropletDropdownMenuEntry(value: 42, label: 'Move'),
                      ],
                    )
                  : DropletPopupMenuButton<int>(
                      material: _material,
                      source: DropletImageSource(image),
                      position: DropletPopupMenuPosition.under,
                      offset: const Offset(0, 12),
                      onSelected: values.add,
                      onCanceled: () => canceled++,
                      child: const Text('Options'),
                      itemBuilder: (_) => const [
                        DropletPopupMenuItem(value: 1, child: Text('First')),
                        DropletPopupMenuItem(
                          value: 2,
                          enabled: false,
                          child: Text('Disabled'),
                        ),
                        DropletPopupMenuDivider(),
                        DropletPopupMenuItem(value: 42, child: Text('Move')),
                      ],
                    ),
            ),
          );
          await tester.pumpAndSettle();
          final identity = tester.element(trigger);
          timeDilation = _samplingDilation;
          await open();
          final trace = _Trace();
          await trace.record(
            tester,
            trigger,
            row('First'),
            row('Disabled'),
            row('Move'),
            select: select,
          );
          expect(row('Disabled'), findsOneWidget);
          await tester.tap(row('Disabled'), warnIfMissed: false);
          await tester.pump();
          expect(values, isEmpty);
          expect(row('Move'), findsOneWidget);
          timeDilation = _samplingDilation;
          await tester.tap(row('Move'));
          await tester.pump();
          expect(values, [42]);
          expect(row('Move'), findsNothing);
          expect(_surface, findsOneWidget);
          await trace.finishReturn(tester);
          expect(tester.element(trigger), same(identity));
          if (select) {
            expect(text.text, 'Move');
            expect(menu.isOpen, isFalse);
          }

          // A second run is interrupted during its recorded reverse. The
          // existing native control and retained source must be reused.
          await open();
          final replay = _Trace();
          await replay.record(
            tester,
            trigger,
            row('First'),
            row('Disabled'),
            row('Move'),
            select: select,
          );
          timeDilation = _samplingDilation;
          await cancel();
          await _until(
            tester,
            (_) {
              if (!_actual()) return false;
              final p = replay.progress(_glass(tester).geometry);
              return p > .25 && p < .65;
            },
            'visible mid-return frame',
            diagnostics: () => replay.returnDiagnostics(tester),
          );
          final before = _glass(tester).geometry;
          expect(_glass(tester).source.image, same(replay.lease));
          await open();
          await tester.pump();
          expect(_surface, findsOneWidget);
          final resumed = _glass(tester);
          expect(resumed.source.image, same(replay.lease));
          expect(
            (replay.progress(resumed.geometry) - replay.progress(before)).abs(),
            lessThan(.08),
          );
          expect(tester.element(trigger), same(identity));
          final reopened = _Trace();
          await reopened.record(
            tester,
            trigger,
            row('First'),
            row('Disabled'),
            row('Move'),
            select: select,
            witnessOpening: false,
          );
          expect(_actual(), isTrue);
          expect(row('First'), findsOneWidget);
          expect(_glass(tester).geometry.smoothness, 0);
          expect(_glass(tester).source.image, same(replay.lease));
          timeDilation = _samplingDilation;
          await cancel();
          await _until(
            tester,
            (_) {
              if (_surface.evaluate().isEmpty) return true;
              expect(_actual(), isTrue);
              expect(_glass(tester).source.image, same(replay.lease));
              return false;
            },
            'reopened passive return completed',
            diagnostics: () => reopened.returnDiagnostics(tester),
          );
          expect(_surface, findsNothing);
          expect(values, [42]);
          if (!select) expect(canceled, 2);
          expect(tester.element(trigger), same(identity));
          expect(tester.takeException(), isNull);
        } finally {
          timeDilation = oldDilation;
          await tester.pumpWidget(const SizedBox.shrink());
          image.dispose();
          text.dispose();
          focus.dispose();
          binding.framePolicy = policy;
        }
      },
    );
  }
}
