import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _stage = Size(320, 224);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.only(
    topLeft: Radius.circular(18),
    topRight: Radius.circular(35),
    bottomRight: Radius.circular(26),
    bottomLeft: Radius.circular(12),
  ),
);
const _material = DropletMaterial(
  tint: Color(0x22ffffff),
  blurSigma: 3,
  optics: DropletOptics(dispersion: .21, magnify: .08),
);

Future<ui.Image> _capture(
  WidgetTester tester,
  GlobalKey key,
  double dpr,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() => boundary.toImage(pixelRatio: dpr)))!;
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

double _distance(Offset p, Rect rect) {
  final local = p - rect.center;
  final radius = local.dx < 0
      ? (local.dy < 0 ? 18.0 : 12.0)
      : (local.dy < 0 ? 35.0 : 26.0);
  final qx = local.dx.abs() - rect.width / 2 + radius;
  final qy = local.dy.abs() - rect.height / 2 + radius;
  return math.sqrt(
        math.pow(math.max(qx, 0), 2) + math.pow(math.max(qy, 0), 2),
      ) +
      math.min(math.max(qx, qy), 0) -
      radius;
}

Future<Map<String, Object>> _compare(
  ui.Image baseline,
  ui.Image live,
  ui.Image explicit,
  Rect bounds,
  double dpr,
) async {
  final a = await _pixels(baseline),
      b = await _pixels(live),
      c = await _pixels(explicit);
  final histogram = List<int>.filled(256, 0);
  var sum = 0, samples = 0, changed = 0, outside = 0;
  for (var y = 0; y < live.height; y++) {
    for (var x = 0; x < live.width; x++) {
      final distance = _distance(
        Offset((x + .5) / dpr, (y + .5) / dpr),
        bounds,
      );
      final i = (y * live.width + x) * 4;
      for (var channel = 0; channel < 3; channel++) {
        if (distance < -2 / dpr) {
          final error = (b.getUint8(i + channel) - c.getUint8(i + channel))
              .abs();
          histogram[error]++;
          sum += error;
          samples++;
          if ((b.getUint8(i + channel) - a.getUint8(i + channel)).abs() > 12) {
            changed++;
          }
        } else if (distance > 2 / dpr) {
          outside = math.max(
            outside,
            (b.getUint8(i + channel) - a.getUint8(i + channel)).abs(),
          );
        }
      }
    }
  }
  var p95 = 0, accumulated = 0;
  for (; p95 < 256; p95++) {
    accumulated += histogram[p95];
    if (accumulated >= samples * .95) break;
  }
  return {
    'mae': sum / samples,
    'p95': p95,
    'samples': samples,
    'changed': changed,
    'outsideMax': outside,
  };
}

Widget _frame(GlobalKey key, double dpr, List<Widget> children) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: dpr),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.fromSize(
              size: _stage,
              child: Stack(fit: StackFit.expand, children: children),
            ),
          ),
        ),
      ),
    );

Widget _background(ScrollController scroll, GlobalKey key) => RepaintBoundary(
  key: key,
  child: ListView.builder(
    controller: scroll,
    padding: EdgeInsets.zero,
    itemExtent: 32,
    itemCount: 24,
    itemBuilder: (context, index) => Row(
      children: [
        for (var i = 0; i < 10; i++)
          Expanded(
            child: ColoredBox(
              color: Color(
                0xff000000 |
                    ((index * 57 + i * 47) % 256) << 16 |
                    ((index * 31 + i * 83) % 256) << 8 |
                    ((index * 91 + i * 19) % 256),
              ),
              child: Center(
                child: Text(
                  '$index:$i',
                  style: const TextStyle(color: Color(0xffeeeeee), fontSize: 9),
                ),
              ),
            ),
          ),
      ],
    ),
  ),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'current live scroll pixels and retained translated asymmetric surface match explicit at integer and fractional DPR',
    (tester) async {
      if (!DropletCapabilities.supportsBackdrop) {
        markTestSkipped('Engine shader filters unavailable');
        return;
      }
      final reports = <Map<String, Object>>[];
      for (final dpr in [1.0, 1.5, 2.0, 3.0]) {
        final quality = dpr == 1.5 || dpr == 3.0
            ? DropletQuality.efficient
            : DropletQuality.reference;
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(640 * dpr, 480 * dpr);
        final scroll = ScrollController();
        final motion = ValueNotifier<Offset>(Offset.zero);
        final stageKey = GlobalKey(),
            backgroundKey = GlobalKey(),
            retainedKey = GlobalKey();
        final pending =
            <
              ({
                ui.Image source,
                ui.Image live,
                Rect region,
                Rect bounds,
                int phase,
                GlobalKey key,
              })
            >[];
        const body = Rect.fromLTWH(42, 48, 160, 100);
        final retained = RepaintBoundary(
          key: retainedKey,
          child: DropletSurface(
            renderer: .backdrop,
            shape: _shape,
            quality: quality,
            material: _material,
            child: const SizedBox.expand(),
          ),
        );
        try {
          await tester.pumpWidget(
            _frame(stageKey, dpr, [
              _background(scroll, backgroundKey),
              Positioned.fromRect(
                rect: body,
                child: ValueListenableBuilder(
                  valueListenable: motion,
                  child: retained,
                  builder: (context, offset, child) =>
                      Transform.translate(offset: offset, child: child),
                ),
              ),
            ]),
          );
          await tester.runAsync(() => DropletSurface.precache(_material));
          await tester.pumpAndSettle();
          for (var phase = 0; phase < 3; phase++) {
            scroll.jumpTo(phase * 27.0);
            motion.value = Offset(phase * 23.0, phase * 13.0);
            await tester.pumpAndSettle();
            final source = await _capture(tester, backgroundKey, dpr);
            final live = await _capture(tester, stageKey, dpr);
            final bounds = body.shift(motion.value);
            final explicitKey = GlobalKey();
            // Keep the retained live render tree mounted throughout all phases.
            // Hold the exact source and live pixels for independent explicit
            // reference composition after the last live phase.
            final explicitRegion = Rect.fromLTRB(
              bounds.left * dpr,
              bounds.top * dpr,
              bounds.right * dpr,
              bounds.bottom * dpr,
            );
            pending.add((
              source: source,
              live: live,
              region: explicitRegion,
              bounds: bounds,
              phase: phase,
              key: explicitKey,
            ));
          }
          for (final entry in pending) {
            await tester.pumpWidget(
              _frame(entry.key, dpr, [
                RawImage(
                  image: entry.source,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.none,
                ),
                Positioned.fromRect(
                  rect: entry.bounds,
                  child: DropletSurface(
                    renderer: .explicit,
                    shape: _shape,
                    quality: quality,
                    material: _material,
                    source: DropletImageSource(
                      entry.source,
                      rect: entry.region,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ]),
            );
            await tester.runAsync(
              () => DropletSurface.precache(_material, explicitSource: true),
            );
            await tester.pumpAndSettle();
            final explicit = await _capture(tester, entry.key, dpr);
            try {
              final report = (await tester.runAsync(() async {
                final result = await _compare(
                  entry.source,
                  entry.live,
                  explicit,
                  entry.bounds,
                  dpr,
                );
                final name = 'live-scroll-${dpr}x-${entry.phase}';
                await _save(entry.live, '$name-live');
                await _save(explicit, '$name-explicit');
                final recorder = ui.PictureRecorder();
                final canvas = Canvas(recorder);
                for (final (index, image) in [
                  entry.source,
                  explicit,
                  entry.live,
                ].indexed) {
                  canvas.drawImage(
                    image,
                    Offset(index * image.width.toDouble(), 0),
                    Paint(),
                  );
                }
                final picture = recorder.endRecording();
                final panel = await picture.toImage(
                  explicit.width * 3,
                  explicit.height,
                );
                try {
                  await _save(panel, '$name-panel');
                } finally {
                  panel.dispose();
                  picture.dispose();
                }
                return {
                  'dpr': dpr,
                  'quality': quality.name,
                  'phase': entry.phase,
                  ...result,
                };
              }))!;
              reports.add(report);
              debugPrint('LIVE_SCROLL $report');
            } finally {
              explicit.dispose();
            }
          }
        } finally {
          await tester.pumpWidget(const SizedBox());
          for (final entry in pending) {
            entry.source.dispose();
            entry.live.dispose();
          }
          scroll.dispose();
          motion.dispose();
        }
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      if (_output.isNotEmpty) {
        await File('$_output/live-scroll-comparisons.json')
            .writeAsString(const JsonEncoder.withIndent('  ').convert(reports));
      }
      for (final report in reports) {
        expect(report['changed'], greaterThan(100), reason: report.toString());
        expect(report['mae'], lessThanOrEqualTo(3), reason: report.toString());
        expect(report['p95'], lessThanOrEqualTo(10), reason: report.toString());
        expect(
          report['outsideMax'],
          lessThanOrEqualTo(1),
          reason: report.toString(),
        );
      }
    },
  );
}
