// Native profile-only, independent PRD B02/B03/B04/B10 workloads.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/diagnostics.dart';
import 'package:droplets_ui/droplets_ui.dart';

const stage = Size(640, 360);
const seed = 42;
const reservation = Rect.fromLTWH(160, 70, 320, 220);
const material = DropletMaterial(tint: Color(0x28ffffff), blurSigma: 3);

enum Mode { explicit, scene, backdrop, noGlass, stockBlur }

class Config {
  Config(List<String> args) {
    final options = <String, String>{};
    const allowed = {
      'scenario',
      'mode',
      'count',
      'layout',
      'travel',
      'speed',
      'dpr',
      'seconds',
      'warmup',
      'output',
      'source-id',
    };
    for (final a in args) {
      final i = a.indexOf('=');
      if (!a.startsWith('--') || i < 3) {
        throw FormatException('Expected --key=value', a);
      }
      final k = a.substring(2, i), v = a.substring(i + 1);
      if (!allowed.contains(k) || options.containsKey(k) || v.isEmpty) {
        throw FormatException('Unknown, repeated or empty option', a);
      }
      options[k] = v;
    }
    scenario = options['scenario'] ?? 'B02';
    mode = Mode.values.byName(options['mode'] ?? 'explicit');
    count = int.parse(options['count'] ?? (scenario == 'B02' ? '10' : '1'));
    layout = options['layout'] ?? 'distributed';
    travel = options['travel'] ?? 'inside';
    speed = options['speed'] ?? 'slow';
    dpr = double.parse(options['dpr'] ?? '1');
    seconds = int.parse(options['seconds'] ?? '30');
    warmup = int.parse(options['warmup'] ?? '5');
    sourceId = options['source-id'];
    if (!['B02', 'B03', 'B04', 'B10'].contains(scenario) ||
        ![1.0, 2.0].contains(dpr) ||
        !['dense', 'distributed'].contains(layout) ||
        !['inside', 'outside'].contains(travel) ||
        !['slow', 'fast'].contains(speed) ||
        seconds < 30 ||
        seconds > 120 ||
        warmup < 5 ||
        warmup > 30 ||
        (scenario == 'B02' ? ![10, 50, 100].contains(count) : count != 1) ||
        (scenario != 'B02' &&
            (options.containsKey('count') || options.containsKey('layout'))) ||
        (scenario != 'B03' && options.containsKey('travel')) ||
        (scenario != 'B04' && options.containsKey('speed')) ||
        (cold &&
            (options.containsKey('seconds') ||
                options.containsKey('warmup'))) ||
        !options.containsKey('output')) {
      throw ArgumentError(
        'Invalid scenario-specific options; see companion documentation',
      );
    }
    output = Directory(options['output']!).absolute;
    if (output.existsSync() || File(output.path).existsSync()) {
      throw StateError('Choose a new output directory');
    }
  }
  late final String scenario, layout, travel, speed;
  late final String? sourceId;
  late final Mode mode;
  late final int count, seconds, warmup;
  late final double dpr;
  late final Directory output;
  bool get cold => scenario == 'B10';
  bool get scrolling => scenario == 'B04';
  int get scrollStep => scrolling ? (speed == 'slow' ? 1 : 8) : 0;
  int shift(int phase) => phase * scrollStep % 360;
  double get radius => scenario == 'B02' ? 8 : 24;
  Rect bounds(int i, int phase) {
    if (scenario == 'B02') {
      final cols = math.sqrt(count).ceil();
      final rows = (count / cols).ceil();
      final dx = layout == 'dense' ? 56.0 : stage.width / cols;
      final dy = layout == 'dense' ? 30.0 : stage.height / rows;
      return Rect.fromCenter(
        center: Offset(
          (stage.width - cols * dx) / 2 +
              (i % cols + .5) * dx +
              1.5 * math.sin(phase * math.pi / 60 + i),
          (stage.height - rows * dy) / 2 + (i ~/ cols + .5) * dy,
        ),
        width: 52,
        height: 26,
      );
    }
    final x = switch (scenario) {
      'B03' =>
        320.0 +
            (travel == 'inside' ? 64 : 190) * math.sin(phase * math.pi / 60),
      'B10' => phase == 0 ? 320.0 : 352.0,
      _ => 320.0,
    };
    return Rect.fromCenter(center: Offset(x, 180), width: 144, height: 96);
  }

  Map<String, Object?> manifest() => {
    'scenario': scenario,
    'implementation': mode.name,
    'sourceCommitCallerLabel': sourceId,
    'configuration': {
      'seed': seed,
      'logicalSize': [stage.width, stage.height],
      'requestedDpr': dpr,
      'count': count,
      'layout': scenario == 'B02' ? layout : null,
      'travel': scenario == 'B03' ? travel : null,
      'speed': scrolling ? speed : null,
      'lensSize': scenario == 'B02' ? [52, 26] : [144, 96],
      'radius': radius,
      'virtualReservation': scenario == 'B03' ? rectJson(reservation) : null,
      'quality': 'reference',
      'material': 'tint 28ffffff, blur sigma 3, default DropletOptics',
      'stockBlur': 'sigma 3, tint 28ffffff, same rounded shape',
      'source': 'seeded opaque text/contrast wallpaper, wrapped vertical integer scroll',
      'scrollStepLogicalPerCommittedPhase': scrollStep,
      'seconds': cold ? null : seconds,
      'warmupSeconds': cold ? null : warmup,
      'motion': 'one phase per framework endOfFrame; not wall-time velocity',
      'grouping': 'none; independent nonoverlapping surfaces',
    },
  };
}

List<double> rectJson(Rect r) => [r.left, r.top, r.right, r.bottom];
bool containsRect(Rect a, Rect b) =>
    a.left <= b.left &&
    a.top <= b.top &&
    a.right >= b.right &&
    a.bottom >= b.bottom;
bool glass(Mode m) =>
    m == Mode.explicit || m == Mode.scene || m == Mode.backdrop;
Map<String, Object?> stats(Iterable<int> data) {
  final v = data.toList()..sort();
  if (v.isEmpty) return {'count': 0};
  int p(double n) => v[(v.length * n).ceil() - 1];
  return {
    'count': v.length,
    'p50': p(.5),
    'p95': p(.95),
    'p99': p(.99),
    'max': v.last,
  };
}

int counter(Map<String, Object> d, String k) => (d['counts'] as Map)[k] as int;
int optical(Mode m, Map<String, Object> d) => switch (m) {
  Mode.explicit => counter(d, 'explicitPaint'),
  Mode.scene => counter(d, 'sceneOpticalDraw'),
  Mode.backdrop => counter(d, 'liveBackdropPush'),
  _ => 0,
};

Future<ui.Image> wallpaper(double dpr) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(dpr);
  final random = math.Random(seed);
  final p = Paint()..isAntiAlias = false;
  for (var y = 0; y < 360; y += 24) {
    for (var x = 0; x < 640; x += 32) {
      p.color = Color(
        0xff000000 |
            ((32 + random.nextInt(192)) << 16) |
            ((32 + random.nextInt(192)) << 8) |
            (32 + random.nextInt(192)),
      );
      canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 32, 24), p);
      p.color = (x ~/ 32 + y ~/ 24).isEven
          ? const Color(0xfff5f5f5)
          : const Color(0xff111111);
      canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 3, 24), p);
    }
    for (var x = 0; x < 640; x += 128) {
      p.color = const Color(0xff111111);
      canvas.drawRect(Rect.fromLTWH(x + 5.0, y + 5.0, 118, 14), p);
      final text = TextPainter(
        text: TextSpan(
          text: 'ROW ${(y ~/ 24).toString().padLeft(2, '0')} / C${x ~/ 128}',
          style: const TextStyle(
            fontFamily: 'Geist Mono',
            fontSize: 11,
            color: Color(0xffffffff),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 118);
      text.paint(canvas, Offset(x + 8.0, y + 5.0));
      text.dispose();
    }
  }
  final pic = recorder.endRecording();
  try {
    return await pic.toImage(
      (stage.width * dpr).round(),
      (stage.height * dpr).round(),
    );
  } finally {
    pic.dispose();
  }
}

void paintSource(Canvas canvas, ui.Image tile, int shift, double dpr) {
  final cut = (shift * dpr).roundToDouble();
  final w = tile.width.toDouble(), h = tile.height.toDouble(), remain = h - cut;
  final p = Paint()
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;
  canvas.drawImageRect(
    tile,
    Rect.fromLTWH(0, cut, w, remain),
    Rect.fromLTWH(0, 0, stage.width, remain / dpr),
    p,
  );
  if (cut > 0) {
    canvas.drawImageRect(
      tile,
      Rect.fromLTWH(0, 0, w, cut),
      Rect.fromLTWH(0, remain / dpr, stage.width, cut / dpr),
      p,
    );
  }
}

class SourcePainter extends CustomPainter {
  const SourcePainter(this.tile, this.shift, this.dpr);
  final ui.Image tile;
  final int shift;
  final double dpr;
  @override
  void paint(Canvas canvas, Size size) => paintSource(canvas, tile, shift, dpr);
  @override
  bool shouldRepaint(covariant SourcePainter old) =>
      tile != old.tile || shift != old.shift || dpr != old.dpr;
}

Future<ui.Image> shifted(ui.Image tile, int shift, double dpr) async {
  if (shift == 0) return tile.clone();
  final r = ui.PictureRecorder();
  paintSource(Canvas(r)..scale(dpr), tile, shift, dpr);
  final pic = r.endRecording();
  try {
    return await pic.toImage(tile.width, tile.height);
  } finally {
    pic.dispose();
  }
}

Future<Uint8List> rgba(ui.Image image) async {
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (bytes == null) throw StateError('RGBA unavailable');
  return Uint8List.fromList(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

Uint8List wrapped(Uint8List src, int w, int h, int shift, double dpr) {
  final out = Uint8List(src.length);
  final stride = w * 4, cut = (shift * dpr).round();
  for (var y = 0; y < h; y++) {
    out.setRange(y * stride, (y + 1) * stride, src, ((y + cut) % h) * stride);
  }
  return out;
}

double distance(double x, double y, Rect r, double radius) {
  final dx = (x - r.center.dx).abs() - (r.width / 2 - radius);
  final dy = (y - r.center.dy).abs() - (r.height / 2 - radius);
  final ax = math.max(dx, 0.0), ay = math.max(dy, 0.0);
  return math.sqrt(ax * ax + ay * ay) +
      math.min(math.max(dx, dy), 0.0) -
      radius;
}

// Composite-only necessary RGB checks. No manufactured layer alpha or SSIM.
Map<String, Object?> pixels(
  Uint8List source,
  Uint8List actual,
  Uint8List oracle,
  Config c,
  int phase,
) {
  final w = (stage.width * c.dpr).round(), h = (stage.height * c.dpr).round();
  final mask = Uint8List(w * h);
  final lenses = <Map<String, Object?>>[];
  for (var i = 0; i < c.count; i++) {
    final r = c.bounds(i, phase);
    final left = math.max(0, (r.left * c.dpr).floor() - 3);
    final right = math.min(w, (r.right * c.dpr).ceil() + 3);
    final top = math.max(0, (r.top * c.dpr).floor() - 3);
    final bottom = math.min(h, (r.bottom * c.dpr).ceil() + 3);
    var activity = 0, error = 0, n = 0, changed = 0;
    final hist = List<int>.filled(256, 0);
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final d = distance((x + .5) / c.dpr, (y + .5) / c.dpr, r, c.radius);
        final j = y * w + x;
        if (d <= 2 / c.dpr) mask[j] = 1;
        if (d >= -2 / c.dpr) continue;
        for (var k = 0; k < 3; k++) {
          final p = j * 4 + k;
          final a = (actual[p] - source[p]).abs(),
              e = (actual[p] - oracle[p]).abs();
          activity += a;
          error += e;
          n++;
          hist[e]++;
          if (a > 12) changed++;
        }
      }
    }
    if (n == 0) throw StateError('Empty lens interior');
    var p95 = 0, seen = 0;
    for (; p95 < 256; p95++) {
      seen += hist[p95];
      if (seen >= (n * .95).ceil()) break;
    }
    lenses.add({
      'index': i,
      'bounds': rectJson(r),
      'channels': n,
      'rgbMaeFromSource': activity / n,
      'changedChannelsOver12': changed,
      'rgbMaeFromExplicit': error / n,
      'rgbP95FromExplicit': p95,
    });
  }
  var outside = 0, alpha = 0;
  for (var j = 0; j < mask.length; j++) {
    if (actual[j * 4 + 3] != source[j * 4 + 3]) alpha++;
    if (mask[j] != 0) continue;
    for (var k = 0; k < 3; k++) {
      outside = math.max(
        outside,
        (actual[j * 4 + k] - source[j * 4 + k]).abs(),
      );
    }
  }
  return {
    'lenses': lenses,
    'outsideRgbMaxFromSource': outside,
    'compositeAlphaChanges': alpha,
    'sourceCompositeExact': listEquals(source, actual),
    'explicitCompositeExact': listEquals(oracle, actual),
    'layerAlphaMae': null,
    'silhouetteIou': null,
    'interiorSsim': null,
  };
}

class Driver extends StatefulWidget {
  const Driver(this.config, this.clock, this.raw, {super.key});
  final Config config;
  final Stopwatch clock;
  final List<Map<String, int>> raw;
  @override
  State<Driver> createState() => DriverState();
}

class DriverState extends State<Driver> {
  final stageKey = GlobalKey(), sourceKey = GlobalKey();
  final controller = DropletSceneController();
  late final c = widget.config;
  late Mode mode = c.cold ? Mode.noGlass : c.mode;
  ui.Image? tile, explicitImage;
  Uint8List? tileBytes;
  Widget? background;
  int phase = 0, shift = -1, requiredCaptureCount = 0;
  bool shown = false;
  late Size physical;
  late double refresh;
  late final report = <String, Object?>{
    'schemaVersion': 1,
    ...c.manifest(),
    'startedUtc': DateTime.now().toUtc().toIso8601String(),
    'profile': kProfileMode,
    'pid': pid,
    'exe': Platform.resolvedExecutable,
    'sdkDart': Platform.version,
    'os': Platform.operatingSystemVersion,
    'shaderFilterSupported': DropletCapabilities.supportsBackdrop,
    'diagnosticsEnabled': DropletRenderDiagnostics.enabled,
    'rankingAllowed': false,
    'gpuTimeUs': null,
    'presentationFps': null,
    'missedPresentationRate': null,
    'pointerToPhotonUs': null,
    'sourceAgeFrames': null,
    'limitations': [
      'No cross-renderer quality equivalence; no actual layer alpha, silhouette or SSIM.',
      'Independent surfaces only; no offscreen culling, group, or nested-source claim.',
      'B03 reservation is geometric only; production DropletScene captures full background.',
      'Async capture count is not per-draw source generation.',
      'Framework and engine telemetry, not GPU execution or presentation.',
      'Cold process only; OS/driver caches not reset; no hardware input latency.',
    ],
  };
  String path(String name) => c.output.path + Platform.pathSeparator + name;
  void checkDisplay() {
    final v = View.of(context);
    if (v.devicePixelRatio != c.dpr ||
        v.physicalSize != physical ||
        v.display.refreshRate != refresh) {
      throw StateError('Actual display identity changed');
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(run()));
  }

  Future<void> save() async {
    report['completedUtc'] = DateTime.now().toUtc().toIso8601String();
    await File(path('report.json')).writeAsString(
      const JsonEncoder.withIndent('  ').convert(report),
      flush: true,
    );
  }

  Future<Map<String, Object?>> step(int p, Mode target) async {
    checkDisplay();
    final watch = Stopwatch()..start();
    final s = c.shift(p), before = controller.captureCount;
    if (target == Mode.scene && (mode != target || s != shift || !shown)) {
      requiredCaptureCount = before + 1;
    }
    final old = explicitImage;
    ui.Image? next;
    var sourceUs = 0, generated = 0;
    if (target == Mode.explicit) {
      if (mode != target || old == null || s != shift) {
        next = await shifted(tile!, s, c.dpr);
        sourceUs = watch.elapsedMicroseconds;
        generated = s == 0 ? 0 : 1;
      } else {
        next = old;
      }
    }
    final submit = watch.elapsedMicroseconds;
    setState(() {
      phase = p;
      mode = target;
      explicitImage = next;
      if (background == null || shift != s) {
        background = RepaintBoundary(
          key: sourceKey,
          child: CustomPaint(
            painter: SourcePainter(tile!, s, c.dpr),
            size: stage,
          ),
        );
      }
      // Changed background widget triggers DropletScene capture invalidation.
      // Static source identity is retained; moving geometry never forces capture.
      shift = s;
      shown = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    final cycle = watch.elapsedMicroseconds;
    if (!identical(old, next)) old?.dispose();
    checkDisplay();
    return {
      'phase': p,
      'shiftLogical': s,
      'sourceStageUs': sourceUs,
      'sourceImagesGeneratedByDriver': generated,
      'submitToEndOfFrameUs': cycle - submit,
      'cycleUs': cycle,
      'vsyncUs':
          SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds,
      'captureCountBefore': before,
      'captureCountAfter': controller.captureCount,
      'lastCaptureUs': controller.lastCaptureDuration.inMicroseconds,
      'capturePixelSize': controller.capturePixelSize == null
          ? null
          : [
              controller.capturePixelSize!.width,
              controller.capturePixelSize!.height,
            ],
      if (c.scenario == 'B03')
        'lensInsideVirtualReservation': containsRect(
          reservation,
          c.bounds(0, p),
        ),
      if (c.scenario == 'B03') 'lensBounds': rectJson(c.bounds(0, p)),
    };
  }

  Future<void> frame() async {
    SchedulerBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    checkDisplay();
  }

  Future<void> settle(Mode target) async {
    final watch = Stopwatch()..start();
    var stable = 0, previous = controller.captureCount;
    while (watch.elapsed < const Duration(seconds: 8)) {
      await frame();
      final now = controller.captureCount;
      stable = now == previous ? stable + 1 : 0;
      previous = now;
      if (stable >= 6 &&
          (target != Mode.scene || now >= requiredCaptureCount) &&
          (!glass(target) ||
              optical(target, DropletRenderDiagnostics.snapshot()) > 0)) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    throw StateError('Optical/capture readiness timeout');
  }

  Future<Uint8List> capture(GlobalKey key, String name) async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: c.dpr);
    try {
      if (image.width != (stage.width * c.dpr).round() ||
          image.height != (stage.height * c.dpr).round()) {
        throw StateError('Wrong capture dimensions');
      }
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw StateError('PNG unavailable');
      await File(path('$name.png')).writeAsBytes(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        flush: true,
      );
      return await rgba(image);
    } finally {
      image.dispose();
    }
  }

  Future<Uint8List> captureSource(int p, String name) async {
    final actual = await capture(sourceKey, name);
    if (!listEquals(
      actual,
      wrapped(tileBytes!, tile!.width, tile!.height, c.shift(p), c.dpr),
    )) {
      throw StateError('Source pixels do not equal seeded integer wrap: $name');
    }
    return actual;
  }

  Future<void> verifyExplicitSource(int p, String name) async {
    final image = explicitImage;
    if (mode != Mode.explicit ||
        image == null ||
        image.width != tile!.width ||
        image.height != tile!.height) {
      throw StateError('Missing explicit source image');
    }
    final actual = await rgba(image);
    if (!listEquals(
      actual,
      wrapped(tileBytes!, tile!.width, tile!.height, c.shift(p), c.dpr),
    )) {
      throw StateError('Explicit sampler input differs from seeded wrap');
    }
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw StateError('Explicit source PNG unavailable');
    await File(path('$name.png')).writeAsBytes(
      png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      flush: true,
    );
  }

  Future<Map<String, Object?>> preflight(int p) async {
    await step(p, Mode.noGlass);
    await settle(Mode.noGlass);
    final source = await captureSource(p, 'phase-$p-source');
    final baseline = await capture(stageKey, 'phase-$p-no-glass');
    if (!listEquals(source, baseline)) {
      throw StateError('No-glass source mismatch');
    }
    DropletRenderDiagnostics.reset();
    await step(p, c.mode);
    await settle(c.mode);
    final actual = await capture(stageKey, 'phase-$p-composite');
    await captureSource(p, 'phase-$p-actual-source');
    if (c.mode == Mode.explicit) {
      await verifyExplicitSource(p, 'phase-$p-actual-explicit-input');
    }
    final diag = DropletRenderDiagnostics.snapshot();
    final eventCount = optical(c.mode, diag);
    if (glass(c.mode) && eventCount < c.count) {
      throw StateError('Insufficient actual optical events');
    }
    final sceneSize = controller.capturePixelSize;
    if (c.mode == Mode.scene &&
        (sceneSize == null ||
            sceneSize.width != tile!.width ||
            sceneSize.height != tile!.height)) {
      throw StateError('Scene capture resolution mismatch');
    }
    await step(p, Mode.noGlass);
    DropletRenderDiagnostics.reset();
    await step(p, Mode.explicit);
    await settle(Mode.explicit);
    final oracle = await capture(stageKey, 'phase-$p-explicit');
    await captureSource(p, 'phase-$p-explicit-source');
    await verifyExplicitSource(p, 'phase-$p-explicit-input');
    final oracleDiag = DropletRenderDiagnostics.snapshot();
    if (optical(Mode.explicit, oracleDiag) < c.count) {
      throw StateError('Explicit oracle not optical');
    }
    final metrics = pixels(source, actual, oracle, c, p);
    final lenses = metrics['lenses'] as List<Map<String, Object?>>;
    final active = lenses.every((r) => (r['rgbMaeFromSource'] as double) > .01);
    if (c.mode == Mode.noGlass
        ? metrics['sourceCompositeExact'] != true
        : !active) {
      throw StateError('Missing expected pixel activity');
    }
    final oracleMetrics = pixels(source, oracle, oracle, c, p);
    if (!(oracleMetrics['lenses'] as List<Map<String, Object?>>).every(
      (r) => (r['rgbMaeFromSource'] as double) > .01,
    )) {
      throw StateError('Explicit oracle has inactive lens');
    }
    return {
      'phase': p,
      'sourceExact': true,
      'actualOpticalEvents': eventCount,
      'actualDiagnostics': diag,
      'explicitDiagnostics': oracleDiag,
      'sceneCapturePixelSize': sceneSize == null
          ? null
          : [sceneSize.width, sceneSize.height],
      'metrics': metrics,
      'equivalentQuality': false,
      'compositeRgbSubsetWithinThresholds':
          glass(c.mode) &&
          lenses.every(
            (r) =>
                (r['rgbMaeFromExplicit'] as double) <= 3 &&
                (r['rgbP95FromExplicit'] as int) <= 10 &&
                (r['changedChannelsOver12'] as int) > 100,
          ) &&
          (metrics['outsideRgbMaxFromSource'] as int) <= 1 &&
          metrics['compositeAlphaChanges'] == 0,
    };
  }

  double score(Uint8List src, Uint8List a, Uint8List b, int p) =>
      ((pixels(src, a, b, c, p)['lenses'] as List<Map<String, Object?>>)
              .single['rgbMaeFromExplicit']
          as double);
  Future<Map<String, Object?>> freshness() async {
    // Fixed lens: only source changes. Immediate readback is not a frame age.
    const p = 17;
    await step(0, Mode.explicit);
    await settle(Mode.explicit);
    final old = await capture(stageKey, 'freshness-old-explicit');
    await verifyExplicitSource(0, 'freshness-old-explicit-input');
    await step(p, Mode.explicit);
    await settle(Mode.explicit);
    final current = await capture(stageKey, 'freshness-current-explicit');
    await verifyExplicitSource(p, 'freshness-current-explicit-input');
    final src = await captureSource(p, 'freshness-current-source');
    await step(0, c.mode);
    await settle(c.mode);
    await capture(stageKey, 'freshness-old-target');
    final before = controller.captureCount;
    final watch = Stopwatch()..start();
    final movement = await step(p, c.mode);
    final first = await capture(stageKey, 'freshness-first-readback');
    final elapsed = watch.elapsedMicroseconds,
        firstCount = controller.captureCount;
    await settle(c.mode);
    final settled = await capture(stageKey, 'freshness-settled-target');
    await captureSource(p, 'freshness-settled-source');
    return {
      'sourceShiftLogical': c.shift(p),
      'step': movement,
      'templateSeparationMae': score(src, old, current, p),
      'firstReadbackWallUsIncludingPngAndReadback': elapsed,
      'firstMaeOld': score(src, first, old, p),
      'firstMaeCurrent': score(src, first, current, p),
      'settledMaeOld': score(src, settled, old, p),
      'settledMaeCurrent': score(src, settled, current, p),
      'captureCountBefore': before,
      'captureCountAtFirstReadback': firstCount,
      'captureCountSettled': controller.captureCount,
      'diagnostics': DropletRenderDiagnostics.snapshot(),
      'sourceAgeFrames': null,
      'scope': 'Current backdrop plus stale refraction can resemble current composite; no exact sampled texture or display age.',
    };
  }

  Future<void> coldRun() async {
    // First activation before any optical precache or comparison.
    DropletRenderDiagnostics.reset();
    final requestFromMain = widget.clock.elapsedMicroseconds;
    final beforeVsync =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final watch = Stopwatch()..start(), before = controller.captureCount;
    final mount = await step(0, c.mode);
    final firstFrame = watch.elapsedMicroseconds;
    final samples = <Map<String, Object?>>[];
    int? firstOptical, firstCapture;
    while (watch.elapsed < const Duration(seconds: 8)) {
      final diag = DropletRenderDiagnostics.snapshot(),
          elapsed = watch.elapsedMicroseconds;
      final count = optical(c.mode, diag);
      if (count > 0) firstOptical ??= elapsed;
      if (controller.captureCount > before) firstCapture ??= elapsed;
      samples.add({
        'wallUs': elapsed,
        'opticalEvents': count,
        'captureCount': controller.captureCount,
        'captureLastUs': controller.lastCaptureDuration.inMicroseconds,
        'vsyncUs': SchedulerBinding
            .instance
            .currentSystemFrameTimeStamp
            .inMicroseconds,
      });
      if ((!glass(c.mode) || firstOptical != null) &&
          (c.mode != Mode.scene || firstCapture != null)) {
        break;
      }
      await frame();
    }
    if (glass(c.mode) && firstOptical == null) {
      throw StateError('No first optical event');
    }
    if (c.mode == Mode.scene && firstCapture == null) {
      throw StateError('No first scene capture');
    }
    final firstDiag = DropletRenderDiagnostics.snapshot();
    final firstReady = watch.elapsedMicroseconds;
    final readyVsync =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final first = await capture(stageKey, 'cold-first-ready-composite');
    final src = await captureSource(0, 'cold-first-ready-source');
    if (c.mode == Mode.explicit) {
      await verifyExplicitSource(0, 'cold-first-explicit-input');
    }
    final firstPixels = pixels(src, first, first, c, 0);
    final firstLens =
        (firstPixels['lenses'] as List<Map<String, Object?>>).single;
    final interaction = Stopwatch()..start();
    final move = await step(1, c.mode);
    final moveUs = interaction.elapsedMicroseconds;
    final moved = await capture(stageKey, 'cold-first-programmatic-move');
    await captureSource(1, 'cold-first-move-source');
    report['cold'] = {
      'cacheState': 'fresh process, no precache, OS/driver cache not reset',
      'mainToFirstUseRequestUs': requestFromMain,
      'firstUseWindowAfterVsyncUs': beforeVsync,
      'firstUseWindowThroughVsyncUs': readyVsync,
      'firstMountStep': mount,
      'firstSubmittedFrameworkFrameUs': firstFrame,
      'firstOpticalEventObservedUs': firstOptical,
      'firstCapturePublicationObservedUs': firstCapture,
      'firstReadyObservedUs': firstReady,
      'firstReadyDiagnostics': firstDiag,
      'samples': samples,
      'firstReadyPixels': firstPixels,
      'firstProgrammaticMoveStep': move,
      'firstProgrammaticMoveEndOfFrameUs': moveUs,
      'firstMoveCompositeChanged': !listEquals(first, moved),
      'diagnosticsAfterMove': DropletRenderDiagnostics.snapshot(),
      'isolatedShaderCompilationUs': null,
      'firstHardwareInteractionLatencyUs': null,
    };
    if (glass(c.mode) && listEquals(first, moved)) {
      throw StateError('First move had no visible change');
    }
    if (c.mode == Mode.noGlass
        ? !listEquals(src, first)
        : (firstLens['rgbMaeFromSource'] as double) <= .01) {
      throw StateError(
        'First-use pixels do not support the selected rendering path',
      );
    }
    // Baselines only after first use.
    await runPreflights([0, 1]);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final raw = List<Map<String, int>>.from(widget.raw);
    report['coldRawFrameTimingIncludingSetupAndPostUsePreflight'] = raw;
    report['coldFirstUseFrameTimingWindow'] = raw
        .where(
          (r) => r['vsyncUs']! > beforeVsync && r['vsyncUs']! <= readyVsync,
        )
        .toList();
    if ((report['coldFirstUseFrameTimingWindow'] as List).isEmpty) {
      throw StateError('Missing actual first-use FrameTiming rows');
    }
  }

  Future<void> runPreflights(List<int> phases) async {
    final rows = <Map<String, Object?>>[];
    report['preflight'] = rows;
    for (final p in phases) {
      rows.add(await preflight(p));
    }
  }

  Future<void> steadyRun() async {
    await runPreflights([0, 30, 90]);
    if (c.scrolling) report['freshnessProbe'] = await freshness();
    await step(0, c.mode);
    await settle(c.mode);
    final warm = Stopwatch()..start();
    var p = 0;
    while (warm.elapsed < Duration(seconds: c.warmup)) {
      await step(p++, c.mode);
    }
    await step(0, c.mode);
    await settle(c.mode);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    checkDisplay();
    widget.raw.clear();
    DropletRenderDiagnostics.reset();
    final captures = controller.captureCount, rss = ProcessInfo.currentRss;
    final begin =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final cycles = <Map<String, Object?>>[];
    final timer = Stopwatch()..start();
    p = 0;
    while (timer.elapsed < Duration(seconds: c.seconds)) {
      cycles.add(await step(p++, c.mode));
    }
    timer.stop();
    final end =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final diag = DropletRenderDiagnostics.snapshot(),
        captureEnd = controller.captureCount;
    final rssEnd = ProcessInfo.currentRss;
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    final raw = List<Map<String, int>>.from(widget.raw);
    final window = raw
        .where((r) => r['vsyncUs']! > begin && r['vsyncUs']! <= end)
        .toList();
    report.addAll({
      'elapsedUs': timer.elapsedMicroseconds,
      'windowAfterUs': begin,
      'windowThroughUs': end,
      'cycles': cycles,
      'frameTimingRaw': raw,
      'frameTimingWindow': window,
      'diagnosticsTimedEnd': diag,
      'sceneCaptureCountStart': captures,
      'sceneCaptureCountEnd': captureEnd,
      'scenePublishedCaptureDelta': captureEnd - captures,
      'rssStartBytes': rss,
      'rssEndBytes': rssEnd,
      'timedOpticalEvents': optical(c.mode, diag),
      'timedOpticalEventScope': 'Dart paint/push events, not a count of unique surfaces or proof of no fallback on every frame',
      'timedSceneTintDraws': counter(diag, 'sceneTintDraw'),
      'timedLiveBackdropSkips': counter(diag, 'liveBackdropSkip'),
      'timingScope': 'Explicit B04 viewport-image generation included in cycle wall time and separately reported; scene internal asynchronous capture included in workload; driver readback excluded',
      'summary': {
        for (final k in ['cycleUs', 'sourceStageUs', 'submitToEndOfFrameUs'])
          k: stats(cycles.map((r) => r[k] as int)),
        for (final k in ['buildUs', 'rasterUs', 'totalUs'])
          k: stats(window.map((r) => r[k]!)),
      },
    });
    if (cycles.isEmpty || window.isEmpty) {
      throw StateError('No actual timing rows');
    }
    if (glass(c.mode) && optical(c.mode, diag) == 0) {
      throw StateError('No timed optical events');
    }
    if (c.mode == Mode.scene && counter(diag, 'sceneTintDraw') > 0) {
      throw StateError('Scene tint-only draw occurred during timed window');
    }
    if (c.mode == Mode.backdrop && counter(diag, 'liveBackdropSkip') > 0) {
      throw StateError('Live backdrop skipped a draw during timed window');
    }
    if (c.mode == Mode.scene && !c.scrolling && captureEnd != captures) {
      throw StateError('Static source recaptured during geometry-only trial');
    }
    if (c.scenario == 'B03') {
      final inside = cycles
          .where((r) => r['lensInsideVirtualReservation'] == true)
          .length;
      report['reservationWitness'] = {
        'insideSubmittedPhases': inside,
        'outsideSubmittedPhases': cycles.length - inside,
        'actualRegionalCaptureImplemented': false,
      };
      if (c.travel == 'inside'
          ? inside != cycles.length
          : inside == 0 || inside == cycles.length) {
        throw StateError('Intended reservation coverage not exercised');
      }
    }
  }

  Future<void> run() async {
    try {
      if (!kProfileMode || kIsWeb || !DropletRenderDiagnostics.enabled) {
        throw StateError(
          'Native profile with LIQUID_PROFILE_DIAGNOSTICS=true required',
        );
      }
      if (c.mode == Mode.backdrop && !DropletCapabilities.supportsBackdrop) {
        report['status'] = 'unsupported';
        report['error'] = 'No shader-filter capability; not running fallback';
        await save();
        exit(2);
      }
      final view = View.of(context);
      physical = view.physicalSize;
      refresh = view.display.refreshRate;
      if (!refresh.isFinite ||
          refresh <= 0 ||
          view.devicePixelRatio != c.dpr ||
          physical.width < stage.width * c.dpr ||
          physical.height < stage.height * c.dpr) {
        throw StateError(
          'Need real requested DPR and 640x360 logical viewport',
        );
      }
      report['display'] = {
        'dpr': view.devicePixelRatio,
        'refreshHz': refresh,
        'windowPhysical': [physical.width, physical.height],
      };
      report['mainToFirstFrameworkPostFrameUs'] =
          widget.clock.elapsedMicroseconds;
      final watch = Stopwatch()..start();
      tile = await wallpaper(c.dpr);
      report['seededWallpaperCreationUs'] = watch.elapsedMicroseconds;
      tileBytes = await rgba(tile!);
      report['mainToFixtureReadyUs'] = widget.clock.elapsedMicroseconds;
      if (c.cold) {
        await coldRun();
      } else {
        await steadyRun();
      }
      report['status'] = 'completedDescriptive';
      await save();
      exit(0);
    } catch (error, stack) {
      report['status'] = 'failed';
      report['error'] = '$error';
      report['stack'] = '$stack';
      report['diagnosticsAtFailure'] = DropletRenderDiagnostics.snapshot();
      report['rawFrameTimingAtFailure'] = List<Map<String, int>>.from(
        widget.raw,
      );
      await save();
      exit(1);
    }
  }

  Widget lens(int i) {
    final r = c.bounds(i, phase);
    final border = BorderRadius.circular(c.radius);
    const child = SizedBox.expand();
    final image = explicitImage;
    final Widget effect = switch (mode) {
      Mode.noGlass => child,
      Mode.stockBlur => ClipRRect(
        borderRadius: border,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
          child: const ColoredBox(color: Color(0x28ffffff), child: child),
        ),
      ),
      _ => DropletSurface(
        key: ValueKey(mode),
        material: material,
        shape: RoundedRectangleBorder(borderRadius: border),
        quality: DropletQuality.reference,
        renderer: mode == Mode.backdrop
            ? DropletRenderMode.backdrop
            : DropletRenderMode.explicit,
        source: mode == Mode.explicit && image != null
            ? DropletImageSource(
                image,
                rect: Rect.fromLTRB(
                  r.left * c.dpr,
                  r.top * c.dpr,
                  r.right * c.dpr,
                  r.bottom * c.dpr,
                ),
              )
            : null,
        child: child,
      ),
    };
    return Positioned.fromRect(key: ValueKey(i), rect: r, child: effect);
  }

  @override
  Widget build(BuildContext context) {
    final lenses = Stack(
      fit: StackFit.expand,
      children: [for (var i = 0; i < c.count; i++) lens(i)],
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xff182435),
        child: !shown
            ? const SizedBox.expand()
            : Align(
                alignment: Alignment.topLeft,
                child: SizedBox.fromSize(
                  size: stage,
                  child: RepaintBoundary(
                    key: stageKey,
                    child: mode == Mode.scene
                        ? DropletScene(
                            controller: controller,
                            pixelRatio: c.dpr,
                            maxPixels: 4000000,
                            background: background!,
                            child: lenses,
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [background!, lenses],
                          ),
                  ),
                ),
              ),
      ),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    explicitImage?.dispose();
    tile?.dispose();
    super.dispose();
  }
}

void main(List<String> args) {
  final clock = Stopwatch()..start();
  try {
    final c = Config(args);
    c.output.createSync(recursive: true);
    WidgetsFlutterBinding.ensureInitialized();
    final raw = <Map<String, int>>[];
    SchedulerBinding.instance.addTimingsCallback((batch) {
      for (final t in batch) {
        raw.add({
          'vsyncUs': t.timestampInMicroseconds(ui.FramePhase.vsyncStart),
          'buildUs': t.buildDuration.inMicroseconds,
          'rasterUs': t.rasterDuration.inMicroseconds,
          'totalUs': t.totalSpan.inMicroseconds,
        });
      }
    });
    runApp(Driver(c, clock, raw));
  } catch (error) {
    stderr.writeln('INDEPENDENT_WORKLOAD_INVALID $error');
    exit(1);
  }
}
