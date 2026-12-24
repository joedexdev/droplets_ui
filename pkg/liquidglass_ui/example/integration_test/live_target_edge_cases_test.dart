import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _material = LiquidMaterial(
  tint: Color(0xB3FFFFFF),
  optics: LiquidOptics.none,
);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(16)),
);

class _Pattern extends CustomPainter {
  const _Pattern();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xff203450), BlendMode.src);
    for (var y = 0; y < size.height; y += 16) {
      for (var x = 0; x < size.width; x += 16) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 16, 16),
          Paint()
            ..color = Color(
              0xff000000 |
                  ((x * 7 + y * 3) % 160 + 20) << 16 |
                  ((x * 3 + y * 11) % 160 + 20) << 8 |
                  ((x * 13 + y * 5) % 160 + 20),
            ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Pattern oldDelegate) => false;
}

Future<ui.Image> _capture(
  WidgetTester tester,
  GlobalKey key,
  double ratio,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() => boundary.toImage(pixelRatio: ratio)))!;
}

Future<ByteData> _pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

Future<void> _save(ui.Image image, String name) async {
  if (_output.isEmpty) return;
  await Directory(_output).create(recursive: true);
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File(
    '$_output/$name.png',
  ).writeAsBytes(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
}

Map<String, Object> _compare(
  ui.Image live,
  ByteData a,
  ByteData b,
  Size stage,
  double ratio,
) {
  var fullSum = 0, fullN = 0, fullMax = 0, roiN = 0;
  var identitySum = 0.0, tintSum = 0.0, outsideMax = 0;
  for (var y = 0; y < live.height; y++) {
    for (var x = 0; x < live.width; x++) {
      final p = Offset((x + .5) / ratio, (y + .5) / ratio);
      final delta = p - stage.center(Offset.zero);
      final i = (y * live.width + x) * 4;
      for (var c = 0; c < 3; c++) {
        final before = a.getUint8(i + c), after = b.getUint8(i + c);
        final error = (before - after).abs();
        fullSum += error;
        fullN++;
        fullMax = math.max(fullMax, error);
        // Center well inside every rotated/scaled lens used below. Tint-only
        // optics have a known expected RGB blend independent of displacement.
        if (delta.dx.abs() < 10 && delta.dy.abs() < 10) {
          roiN++;
          identitySum += error;
          final expected =
              before * (1 - _material.tint.a) + 255 * _material.tint.a;
          tintSum += (after - expected).abs();
        }
        // Far outside even the largest transformed lens.
        if (delta.dx.abs() > 115 || delta.dy.abs() > 85) {
          outsideMax = math.max(outsideMax, error);
        }
      }
    }
  }
  return {
    'fullIdentityMae': fullSum / fullN,
    'fullIdentityMax': fullMax,
    'centerIdentityMae': identitySum / roiN,
    'centerTintMae': tintSum / roiN,
    'centerSamples': roiN,
    'outsideMax': outsideMax,
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('live target extent collision, transform and resize fail-safe', (
    tester,
  ) async {
    if (!LiquidCapabilities.supportsBackdrop) {
      markTestSkipped('Engine shader filters unavailable');
      return;
    }
    final reports = <Map<String, Object>>[];
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final dpr in [1.0, 2.0]) {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(640 * dpr, 480 * dpr);
      final stageKey = GlobalKey(), backgroundKey = GlobalKey();
      final retainedKey = GlobalKey();
      // The actual output is the outer stage capture. A full-stage inner
      // RepaintBoundary has the exact same candidate texture extent.
      const lens = LiquidSurface(
        renderer: .backdrop,
        shape: _shape,
        material: _material,
        quality: .reference,
        child: SizedBox(width: 120, height: 76),
      );
      Future<void> mount(Size stage, String mode) async {
        Widget foreground = const Center(child: lens);
        switch (mode) {
          case 'scaled':
            foreground = Center(
              child: Transform.scale(scaleX: 1.25, scaleY: .8, child: lens),
            );
          case 'translated-equal-extent':
            foreground = Transform.translate(
              offset: const Offset(12, 8),
              child: RepaintBoundary(key: retainedKey, child: foreground),
            );
          case 'rotated-equal-extent':
            foreground = Transform.rotate(
              angle: .2,
              child: RepaintBoundary(key: retainedKey, child: foreground),
            );
          case 'rotated-no-inner':
            foreground = Transform.rotate(angle: .2, child: foreground);
          default:
            break;
        }
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(devicePixelRatio: dpr),
              child: Center(
                child: RepaintBoundary(
                  key: stageKey,
                  child: SizedBox.fromSize(
                    size: stage,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          key: backgroundKey,
                          child: const CustomPaint(painter: _Pattern()),
                        ),
                        foreground,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(() => LiquidSurface.precache(_material));
        await tester.pumpAndSettle();
      }

      try {
        for (final (name, stage, mode, ratio, expectTint) in [
          ('normal', const Size(320, 224), 'normal', dpr, true),
          ('resize', const Size(288, 208), 'normal', dpr, true),
          ('positive-scale', const Size(320, 224), 'scaled', dpr, true),
          (
            'translated-equal-extent',
            const Size(320, 224),
            'translated-equal-extent',
            dpr,
            false,
          ),
          (
            'rotated-no-inner',
            const Size(320, 224),
            'rotated-no-inner',
            dpr,
            false,
          ),
          (
            'rotated-equal-extent',
            const Size(320, 224),
            'rotated-equal-extent',
            dpr,
            false,
          ),
          (
            'unknown-snapshot-ratio',
            const Size(320, 224),
            'normal',
            dpr * 1.5,
            false,
          ),
        ]) {
          await mount(stage, mode);
          final source = await _capture(tester, backgroundKey, ratio);
          final live = await _capture(tester, stageKey, ratio);
          try {
            expect([live.width, live.height], [source.width, source.height]);
            final result = (await tester.runAsync(() async {
              await _save(source, 'target-$name-${dpr.toInt()}x-source');
              await _save(live, 'target-$name-${dpr.toInt()}x-live');
              return _compare(
                live,
                await _pixels(source),
                await _pixels(live),
                stage,
                ratio,
              );
            }))!;
            final report = <String, Object>{
              'case': name,
              'dpr': dpr,
              'captureRatio': ratio,
              'expectedTint': expectTint,
              ...result,
            };
            reports.add(report);
            debugPrint('LIVE_TARGET $report');
          } finally {
            source.dispose();
            live.dispose();
          }
        }
      } finally {
        await tester.pumpWidget(const SizedBox());
      }
    }
    if (_output.isNotEmpty) {
      await File('$_output/live-target-edge-cases.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(reports));
    }
    // Record every case before applying gates. Unknown targets must not
    // accidentally select a valid equal-extent candidate with wrong mapping.
    for (final report in reports) {
      final reason = report.toString();
      expect(report['outsideMax'], lessThanOrEqualTo(1), reason: reason);
      if (report['expectedTint'] == true) {
        expect(report['centerTintMae'], lessThanOrEqualTo(2), reason: reason);
        expect(report['centerIdentityMae'], greaterThan(20), reason: reason);
      } else {
        expect(
          report['centerIdentityMae'],
          lessThanOrEqualTo(.1),
          reason: reason,
        );
        expect(
          report['fullIdentityMae'],
          lessThanOrEqualTo(.1),
          reason: reason,
        );
      }
    }
  });
}
