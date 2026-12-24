// Shared native-only benchmark fixture; copied unchanged to each isolated app.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

const stageSize = Size(320, 224);
const upstreamPin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
const fragmentPin =
    '481c4051eecc623b95cc6b5d89a220efed27587559e43257b416b92d4ab5c44a';

abstract class Adapter {
  String get id;
  Map<String, Object?> get configuration;
  bool get expectsEffect => true;
  Future<void> initialize() async {}
  Widget scene(FixtureFrame frame);
  Map<String, Object?> diagnostics() => {};
  // Some packages offer positive evidence of the real optical path.
  bool? get confirmedOptics => null;
  // Optional independent snapshot of the actual sampled texture, only called
  // outside the timing interval. Do not claim unavailable capture diagnostics.
  Future<Map<String, Object?>> sourceProbe(Geometry geometry) async => {};
}

class FixtureFrame {
  const FixtureFrame(
    this.source,
    this.sourceKey,
    this.lens,
    this.radius,
    this.dpr,
    this.scroll,
    this.sourcePhase,
  );
  final Widget source;
  final GlobalKey sourceKey;
  final Rect lens;
  final double radius, dpr;
  final bool scroll;
  final int sourcePhase;
  BorderRadius get radii => BorderRadius.circular(radius);
  Widget position(Widget child) =>
      Positioned.fromRect(rect: lens, child: child);
  Widget overlay(Widget child) =>
      Stack(fit: StackFit.expand, children: [source, position(child)]);
}

Future<void> launch(List<String> args, Adapter adapter) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final config = Config(args);
    await config.output.create(recursive: true);
    if (!kProfileMode) throw StateError('Use a native profile build');
    await adapter.initialize();
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Runner(config, adapter)),
      ),
    );
  } catch (e, s) {
    stderr.writeln('$e\n$s');
    exit(1);
  }
}

class Config {
  Config(List<String> args) {
    final options = <String, String>{};
    const allowed = {
      'manifest',
      'output',
      'fixture',
      'freshness',
      'motion',
      'seconds',
      'warmup',
    };
    for (final arg in args) {
      final i = arg.indexOf('=');
      if (!arg.startsWith('--') ||
          i < 3 ||
          !allowed.contains(arg.substring(2, i)) ||
          options.containsKey(arg.substring(2, i)) ||
          i == arg.length - 1) {
        throw FormatException('Expected unique --key=value', arg);
      }
      options[arg.substring(2, i)] = arg.substring(i + 1);
    }
    manifest = File(
      options['manifest'] ?? (throw ArgumentError('manifest required')),
    );
    output = Directory(
      options['output'] ?? (throw ArgumentError('output required')),
    );
    if (output.existsSync()) throw StateError('Output must not exist');
    fixture = options['fixture'] ?? 'edge-isolated-1x';
    freshness = options['freshness'] ?? 'retained';
    motion = options['motion'] ?? 'animated';
    seconds = int.parse(options['seconds'] ?? '30');
    warmup = int.parse(options['warmup'] ?? '5');
    if (!{'edge-isolated-1x', 'edge-isolated-2x'}.contains(fixture) ||
        !{'retained', 'scroll'}.contains(freshness) ||
        !{'static', 'animated', 'idle-retained', 'static-submission'}.contains(motion) ||
        seconds < 1 ||
        seconds > 120 ||
        warmup < 1 ||
        warmup > 30) {
      throw ArgumentError('Unsupported fixture/freshness/motion/duration');
    }
    if (!moving && (scroll || seconds < 30 || warmup < 5)) {
      throw ArgumentError('Static requires retained source, 30s and 5s warmup');
    }
  }
  late final File manifest;
  late final Directory output;
  late final String fixture, freshness, motion;
  late final int seconds, warmup;
  bool get scroll => freshness == 'scroll';
  bool get moving => motion == 'animated';
  bool get idle => motion == 'static' || motion == 'idle-retained';
  String get workload => idle
      ? 'retainedTimerOnlyNoDriverSubmission'
      : moving
      ? 'animatedExplicitFrameSubmission'
      : 'stationaryExplicitFrameSubmission';
}

class Geometry {
  Geometry(this.entry) {
    dpr = (entry['dpr'] as num).toDouble();
    width = entry['width'] as int;
    height = entry['height'] as int;
    final layer = (entry['layers'] as List).single as Map;
    final v = layer['values'] as Map;
    final u = (v['uUnit'] as num).toDouble() / dpr;
    final c = v['uCenter'] as List, h = v['uHalf'] as List;
    center = Offset((c[0] as num).toDouble() * u, (c[1] as num).toDouble() * u);
    size = Size(
      (h[0] as num).toDouble() * u * 2,
      (h[1] as num).toDouble() * u * 2,
    );
    final corners = (v['uCorners'] as List)
        .map((x) => (x as num).toDouble() * u)
        .toList();
    radius = corners.first;
    if (entry['phase'] != 0 ||
        !{1.0, 2.0}.contains(dpr) ||
        width != 320 * dpr ||
        height != 224 * dpr ||
        center != const Offset(160, 112) ||
        size != const Size(220, 120) ||
        radius != 59.5 ||
        corners.any((x) => x != radius)) {
      throw StateError('Unexpected pinned geometry');
    }
  }
  final Map entry;
  late final double dpr, radius;
  late final int width, height;
  late final Offset center;
  late final Size size;
  Rect bounds(int phase) => Rect.fromCenter(
    center: center + Offset(16 * math.sin(phase * math.pi / 60), 0),
    width: size.width,
    height: size.height,
  );
  double distance(int x, int y, Rect r) {
    final p = Offset((x + .5) / dpr, (y + .5) / dpr) - r.center;
    final dx = p.dx.abs() - r.width / 2 + radius,
        dy = p.dy.abs() - r.height / 2 + radius;
    return math.sqrt(
          math.pow(math.max(dx, 0), 2) + math.pow(math.max(dy, 0), 2),
        ) +
        math.min(math.max(dx, dy), 0) -
        radius;
  }
}

// Independent integer verification of the pinned source driver.
Uint8List expected(Geometry f, int shift) {
  final data = Uint8List(f.width * f.height * 4), d = f.dpr.round();
  for (var py = 0; py < f.height; py++) {
    final y = py ~/ d;
    for (var px = 0; px < f.width; px++) {
      final x = (px ~/ d + shift) % 320, tile = (x ~/ 40 + y ~/ 32) % 2;
      var r = 30 + x * 170 ~/ 319 + 35 * tile,
          g = 35 + y * 155 ~/ 223 + 25 * (1 - tile),
          b = 210 - x * 125 ~/ 319 + 25 * tile;
      if (x % 32 < 2 || y % 28 < 2) {
        r = 244;
        g = 240;
        b = 224;
      }
      if (x >= 112 && x < 136) {
        r = 220;
        g = 40;
        b = 75;
      }
      if (x >= 192 && x < 216) {
        r = 35;
        g = 185;
        b = 140;
      }
      if (y >= 146 && y < 164) {
        r = 35;
        g = 45;
        b = 95;
      }
      final i = 4 * (py * f.width + px);
      data[i] = r;
      data[i + 1] = g;
      data[i + 2] = b;
      data[i + 3] = 255;
    }
  }
  return data;
}

Future<Uint8List> rgba(ui.Image image) async {
  final b = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes);
}

class SourcePainter extends CustomPainter {
  SourcePainter(this.image, this.shift, this.dpr);
  final ui.Image image;
  final int shift;
  final double dpr;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;
    final s = shift.toDouble() * dpr,
        w = image.width.toDouble(),
        h = image.height.toDouble();
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(s, 0, w - s, h),
      Rect.fromLTWH(0, 0, (w - s) / dpr, h / dpr),
      p,
    );
    if (s > 0)
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, s, h),
        Rect.fromLTWH((w - s) / dpr, 0, s / dpr, h / dpr),
        p,
      );
  }

  @override
  bool shouldRepaint(SourcePainter old) =>
      old.image != image || old.shift != shift || old.dpr != dpr;
}

Map<String, Object?> stats(Iterable<int> numbers) {
  final n = numbers.toList()..sort();
  if (n.isEmpty) return {'count': 0};
  int q(double p) => n[(n.length * p).ceil() - 1];
  return {
    'count': n.length,
    'p50': q(.5),
    'p95': q(.95),
    'p99': q(.99),
    'max': n.last,
  };
}

class Runner extends StatefulWidget {
  const Runner(this.config, this.adapter, {super.key});
  final Config config;
  final Adapter adapter;
  @override
  State<Runner> createState() => _RunnerState();
}

// Passive probes inside the existing boundaries. They do not schedule frames,
// and cannot observe independently retained descendant layers or GPU work.
class _PaintProbe extends SingleChildRenderObjectWidget {
  const _PaintProbe({required this.onPaint, required Widget child})
    : super(child: child);
  final VoidCallback onPaint;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPaintProbe(onPaint);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPaintProbe renderObject,
  ) {
    renderObject.onPaint = onPaint;
  }
}

class _RenderPaintProbe extends RenderProxyBox {
  _RenderPaintProbe(this.onPaint);
  VoidCallback onPaint;

  @override
  void paint(PaintingContext context, Offset offset) {
    onPaint();
    super.paint(context, offset);
  }
}

class _RunnerState extends State<Runner> {
  final sourceKey = GlobalKey(), stageKey = GlobalKey();
  final report = <String, Object?>{
    'status': 'starting',
    'rankingAllowed': false,
  };
  final scheduler = SchedulerBinding.instance;
  Geometry? geometry;
  ui.Image? image;
  int sourcePhase = 0, lensPhase = 0;
  bool sourceScroll = false;
  int driverSteps = 0, forcedFrames = 0, readbacks = 0;
  int stageBuilds = 0, stagePaints = 0, sourcePaints = 0;
  Size? windowSize;
  Config get c => widget.config;
  Adapter get adapter => widget.adapter;
  Geometry get f => geometry!;
  int get shift => sourceScroll ? (sourcePhase * 2) % 320 : 0;
  Map<String, int> staticObservation() => {
    'driverSteps': driverSteps,
    'forcedFrames': forcedFrames,
    'readbacks': readbacks,
    'stageBuilds': stageBuilds,
    'stagePaints': stagePaints,
    'sourcePaints': sourcePaints,
    'sourcePhase': sourcePhase,
    'lensPhase': lensPhase,
    'shift': shift,
    'sourceScroll': sourceScroll ? 1 : 0,
    'frameworkVsyncUs': scheduler.currentSystemFrameTimeStamp.inMicroseconds,
  };
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => run());
  }

  void checkView() {
    final v = View.of(context);
    if (v.devicePixelRatio != f.dpr ||
        v.physicalSize.width < f.width ||
        v.physicalSize.height < f.height ||
        (windowSize != null && v.physicalSize != windowSize)) {
      throw StateError('Actual window DPR/size incompatible or changed');
    }
    windowSize = v.physicalSize;
  }

  Future<Map<String, Object?>> step(
    int src,
    int lens, {
    required bool scroll,
  }) async {
    checkView();
    if (!c.moving) driverSteps++;
    final before = adapter.diagnostics();
    final publishedPhase = before['publishedAtBuiltSourcePhase'];
    final estimatedAge =
        scroll && src > 0 && publishedPhase is int && publishedPhase <= src
        ? src - publishedPhase
        : null;
    final sw = Stopwatch()..start();
    setState(() {
      sourcePhase = src;
      lensPhase = lens;
      sourceScroll = scroll;
    });
    final submitted = sw.elapsedMicroseconds;
    await scheduler.endOfFrame;
    return {
      'sourcePhase': src,
      'lensPhase': lens,
      'shift': shift,
      'submitUs': submitted,
      'cycleUs': sw.elapsedMicroseconds,
      'vsyncUs': scheduler.currentSystemFrameTimeStamp.inMicroseconds,
      'preStepPublicationPhaseAgeEstimate': estimatedAge,
      'before': before,
      'after': adapter.diagnostics(),
    };
  }

  Future<void> nextFrame() async {
    if (!c.moving) forcedFrames++;
    scheduler.scheduleFrame();
    await scheduler.endOfFrame;
  }

  Future<void> settle() async {
    // Outside measurements. Allow asynchronous capture publication.
    for (var i = 0; i < 12; i++) {
      await nextFrame();
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await nextFrame();
  }

  Future<Uint8List> capture(GlobalKey key, String? name) async {
    if (c.idle) readbacks++;
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final snap = await boundary.toImage(pixelRatio: f.dpr);
    try {
      if (snap.width != f.width || snap.height != f.height)
        throw StateError('Wrong capture size');
      final bytes = await rgba(snap);
      if (name != null) {
        final png = (await snap.toByteData(format: ui.ImageByteFormat.png))!;
        await File('${c.output.path}/$name.png').writeAsBytes(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
      }
      return bytes;
    } finally {
      snap.dispose();
    }
  }

  // Compare RGB in a conservative interior band; keep raw images for external gates.
  double mae(Uint8List a, Uint8List b, Rect lens) {
    var sum = 0, count = 0;
    for (var y = 0; y < f.height; y++)
      for (var x = 0; x < f.width; x++) {
        if (f.distance(x, y, lens) > -3) continue;
        final i = 4 * (y * f.width + x);
        for (var k = 0; k < 3; k++) {
          sum += (a[i + k] - b[i + k]).abs();
          count++;
        }
      }
    return sum / count;
  }

  Future<Map<String, Object?>> preflight(int phase) async {
    await step(phase, c.moving ? phase : 0, scroll: c.scroll);
    await settle();
    final source = await capture(sourceKey, 'phase-$phase-source');
    final composite = await capture(stageKey, 'phase-$phase-composite');
    final exact = listEquals(source, expected(f, shift));
    final activity = mae(source, composite, f.bounds(lensPhase));
    if (!exact) throw StateError('Source pixels differ at phase $phase');
    if (adapter.expectsEffect && activity < .01)
      throw StateError('No visible effect at $phase');
    if (!adapter.expectsEffect && !listEquals(source, composite))
      throw StateError('No-glass baseline changed pixels');
    if (adapter.confirmedOptics == false)
      throw StateError('Competitor reported no optical draws');
    return {
      'phase': phase,
      'sourceExact': exact,
      'interiorRgbMaeFromSource': activity,
      'confirmedOptics': adapter.confirmedOptics,
      'diagnostics': adapter.diagnostics(),
    };
  }

  Future<Map<String, Object?>> freshnessProbe() async {
    // Fixed geometry, exact source step (34 logical pixels). Compare the first
    // committed readback and later readbacks with settled old/new templates.
    // Each readback itself can take multiple frames; report observed timestamps.
    await step(0, 0, scroll: true);
    await settle();
    final old = await capture(stageKey, 'freshness-old');
    final oldProxy = await adapter.sourceProbe(f);
    await step(17, 0, scroll: true);
    await settle();
    final current = await capture(stageKey, 'freshness-current');
    final currentProxy = await adapter.sourceProbe(f);
    final separation = mae(old, current, f.bounds(0));
    await step(0, 0, scroll: true);
    await settle();
    final repeatOld = await capture(stageKey, null);
    final noise = mae(old, repeatOld, f.bounds(0));
    final beforeChangeProxy = await adapter.sourceProbe(f);
    final rows = <Map<String, Object?>>[];
    final first = await step(17, 0, scroll: true);
    final origin = first['vsyncUs'] as int;
    for (var i = 0; i < 8; i++) {
      if (i > 0) await nextFrame();
      final stamp = scheduler.currentSystemFrameTimeStamp.inMicroseconds;
      final d = adapter.diagnostics();
      final proxyFuture = adapter.sourceProbe(f);
      final snap = await capture(stageKey, 'freshness-sample-$i');
      final proxy = await proxyFuture;
      final oldDistance = mae(old, snap, f.bounds(0));
      final newDistance = mae(current, snap, f.bounds(0));
      final tolerance = math.max(.5, noise * 3);
      final label = separation <= tolerance * 2
          ? 'indeterminate'
          : newDistance + tolerance < oldDistance
          ? 'closerCurrent'
          : oldDistance + tolerance < newDistance
          ? 'closerOld'
          : 'indeterminate';
      rows.add({
        'readbackIndex': i,
        'frameworkVsyncSinceStepUs': stamp - origin,
        'oldMae': oldDistance,
        'currentMae': newDistance,
        'classification': label,
        'diagnosticsBeforeReadback': d,
        'proxyAtReadbackStart': proxy,
      });
    }
    return {
      'sourceStepLogicalPixels': 34,
      'templateSeparationMae': separation,
      'repeatOldNoiseMae': noise,
      'samples': rows,
      'oldProxy': oldProxy,
      'currentProxy': currentProxy,
      'proxyBeforeChange': beforeChangeProxy,
      'firstStepDiagnostics': first,
      'firstCurrentReadbackIndex': rows.indexWhere(
        (r) => r['classification'] == 'closerCurrent',
      ),
      'note': 'Readback index is not exact display-frame age; capture may span frames. Live path requires additional optical-specific proof. Unchanged lens interior can include visible live backdrop under stale optical layer.',
    };
  }

  Future<void> save() async {
    await File('${c.output.path}/report.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(report));
  }

  Future<void> run() async {
    try {
      final manifest = jsonDecode(await c.manifest.readAsString()) as Map;
      final upstream = manifest['upstream'] as Map;
      if (upstream['commit'] != upstreamPin ||
          upstream['fragmentSha256'] != fragmentPin)
        throw StateError('Pin mismatch');
      geometry = Geometry(
        (manifest['captures'] as List).cast<Map>().singleWhere(
          (e) => e['id'] == c.fixture,
        ),
      );
      checkView();
      final source = f.entry['source'] as Map;
      final codec = await ui.instantiateImageCodec(
        await File('${c.manifest.parent.path}/${source['file']}').readAsBytes(),
      );
      try {
        image = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (image!.width != f.width ||
          image!.height != f.height ||
          !listEquals(await rgba(image!), expected(f, 0)))
        throw StateError('Pinned source mismatch');
      report.addAll({
        'adapter': adapter.id,
        'configuration': adapter.configuration,
        'fixture': c.fixture,
        'scenario': 'B01 single surface / B13 native desktop subset',
        'freshness': c.freshness,
        'motion': c.motion,
        'workload': c.workload,
        'fixtureEntry': f.entry,
        'upstream': upstream,
        'profile': kProfileMode,
        'sdk': Platform.version,
        'os': Platform.operatingSystemVersion,
        'shaderFilterSupported': ui.ImageFilter.isShaderFilterSupported,
        'pid': pid,
        'exe': Platform.resolvedExecutable,
        'windowPhysical': [windowSize!.width, windowSize!.height],
        'refreshHz': View.of(context).display.refreshRate.isFinite
            ? View.of(context).display.refreshRate
            : null,
        'measurementSeconds': c.seconds,
        'warmupSeconds': c.warmup,
      });
      setState(() {});
      await nextFrame();
      report['preflight'] = [
        for (final p in [0, 17, 30, 90]) await preflight(p),
      ];
      report['freshnessProbe'] = await freshnessProbe();
      if (c.idle) {
        await measureStatic();
        await save();
        exit(0);
      }
      final warm = Stopwatch()..start();
      var phase = 0;
      while (warm.elapsed < Duration(seconds: c.warmup)) {
        await step(phase, c.moving ? phase : 0, scroll: c.scroll);
        phase++;
      }
      await step(0, 0, scroll: c.scroll);
      final initial = adapter.diagnostics();
      final raw = <Map<String, int>>[], cycles = <Map<String, Object?>>[];
      void timing(List<ui.FrameTiming> batch) {
        for (final t in batch)
          raw.add({
            'vsyncUs': t.timestampInMicroseconds(ui.FramePhase.vsyncStart),
            'buildUs': t.buildDuration.inMicroseconds,
            'rasterUs': t.rasterDuration.inMicroseconds,
            'totalUs': t.totalSpan.inMicroseconds,
          });
      }

      final begin = scheduler.currentSystemFrameTimeStamp.inMicroseconds;
      final rss = ProcessInfo.currentRss;
      scheduler.addTimingsCallback(timing);
      final trial = Stopwatch()..start();
      int end = begin;
      try {
        phase = 0;
        while (trial.elapsed < Duration(seconds: c.seconds)) {
          cycles.add(await step(phase, c.moving ? phase : 0, scroll: c.scroll));
          phase++;
        }
        trial.stop();
        end = scheduler.currentSystemFrameTimeStamp.inMicroseconds;
        report['diagnosticsEnd'] = adapter.diagnostics();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      } finally {
        scheduler.removeTimingsCallback(timing);
      }
      final selected = raw
          .where((r) => r['vsyncUs']! > begin && r['vsyncUs']! <= end)
          .toList();
      if (cycles.isEmpty || selected.isEmpty)
        throw StateError('Missing timed frame evidence');
      report.addAll({
        'status': 'completed',
        'diagnosticsStart': initial,
        'elapsedUs': trial.elapsedMicroseconds,
        'cycles': cycles,
        'frameTimingRaw': raw,
        'frameTimingWindow': selected,
        'windowAfterUs': begin,
        'windowThroughUs': end,
        'committedPhasesPerSecond':
            cycles.length * 1e6 / trial.elapsedMicroseconds,
        'rssStart': rss,
        'rssEnd': ProcessInfo.currentRss,
        'summary': {
          'cycleUs': stats(cycles.map((x) => x['cycleUs'] as int)),
          'submitUs': stats(cycles.map((x) => x['submitUs'] as int)),
          'preStepPublicationPhaseAgeEstimate': stats(
            cycles
                .map((x) => x['preStepPublicationPhaseAgeEstimate'])
                .whereType<int>(),
          ),
          for (final k in ['buildUs', 'rasterUs', 'totalUs'])
            k: stats(selected.map((x) => x[k]!)),
        },
        'timingNote': 'Framework cycle and engine timing, not GPU execution or presentation FPS; no readback during timing. No quality equivalence established.',
        'publicationAgeNote': 'Estimate in submitted source phases from the publication visible before submission; valid only for g1455 scroll samples with monotonically increasing phases. Actual atlas snapshots corroborate controlled states, not every timed draw.',
      });
      await save();
      exit(0);
    } catch (e, s) {
      report.addAll({'status': 'failed', 'error': '$e', 'stack': '$s'});
      await save();
      stderr.writeln('$e\n$s');
      exit(1);
    }
  }

  Future<void> measureStatic() async {
    // Restore the exact retained phase zero after the untimed source-step
    // probe. No readback, frame request, setState, or endOfFrame in either
    // measured window. A competitor's own autonomous work remains visible.
    await step(0, 0, scroll: false);
    await settle();
    final startSource = await capture(sourceKey, 'static-start-source');
    final startComposite = await capture(stageKey, 'static-start-composite');
    if (!listEquals(startSource, expected(f, 0))) {
      throw StateError('Static initial source differs from phase zero');
    }
    final activity = mae(startSource, startComposite, f.bounds(0));
    if ((adapter.expectsEffect && activity < .01) ||
        (!adapter.expectsEffect && !listEquals(startSource, startComposite)) ||
        adapter.confirmedOptics == false) {
      throw StateError('Retained phase-zero optical preflight failed');
    }
    final endpointOptics = adapter.confirmedOptics;
    // One monotonic observation clock covers warmup, measurement and
    // delivery drain. A timing callback is passive; it requests no frame.
    final clock = Stopwatch()..start();
    final raw = <Map<String, int>>[];
    final batches = <Map<String, int>>[];
    void timing(List<ui.FrameTiming> batch) {
      final first = raw.length;
      final arrival = clock.elapsedMicroseconds;
      for (final t in batch) {
        raw.add({
          'vsyncUs': t.timestampInMicroseconds(ui.FramePhase.vsyncStart),
          'buildUs': t.buildDuration.inMicroseconds,
          'rasterUs': t.rasterDuration.inMicroseconds,
          'totalUs': t.totalSpan.inMicroseconds,
        });
      }
      batches.add({
        'arrivalUs': arrival,
        'firstRow': first,
        'rowCount': raw.length - first,
      });
    }

    scheduler.addTimingsCallback(timing);
    late final Map<String, int> warmupStart, warmupEnd, measurementStart;
    late final Map<String, int> resourcesStart, resourcesEnd;
    late final Map<String, Object?> initial;
    late final int warmStartUs, warmEndUs, measureStartUs, measureEndUs, drainEndUs;
    late final Map<String, int> measurementEnd;
    try {
      warmupStart = staticObservation();
      warmStartUs = clock.elapsedMicroseconds;
      await Future<void>.delayed(Duration(seconds: c.warmup));
      warmEndUs = clock.elapsedMicroseconds;
      warmupEnd = staticObservation();
      checkView();
      initial = adapter.diagnostics();
      resourcesStart = {
        'rssBytes': ProcessInfo.currentRss,
        'peakRssBytes': ProcessInfo.maxRss,
      };
      measurementStart = staticObservation();
      measureStartUs = clock.elapsedMicroseconds;
      await Future<void>.delayed(Duration(seconds: c.seconds));
      measureEndUs = clock.elapsedMicroseconds;
      measurementEnd = staticObservation();
      resourcesEnd = {
        'rssBytes': ProcessInfo.currentRss,
        'peakRssBytes': ProcessInfo.maxRss,
      };
      report['diagnosticsEnd'] = adapter.diagnostics();
      // Permit pending engine timings to arrive without requesting a frame.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      drainEndUs = clock.elapsedMicroseconds;
    } finally {
      scheduler.removeTimingsCallback(timing);
    }
    checkView();
    final begin = measurementStart['frameworkVsyncUs']!;
    final end = measurementEnd['frameworkVsyncUs']!;
    final selected = raw
        .where((r) => r['vsyncUs']! > begin && r['vsyncUs']! <= end)
        .toList();
    if (end < begin || (end > begin && selected.isEmpty)) {
      throw StateError('Missing timed frame evidence for observed new vsync');
    }
    for (final key in ['driverSteps', 'forcedFrames', 'readbacks']) {
      if (warmupStart[key] != warmupEnd[key] ||
          measurementStart[key] != measurementEnd[key]) {
        throw StateError('Unexpected driver work in static window: $key');
      }
    }
    final endSource = await capture(sourceKey, 'static-end-source');
    final endComposite = await capture(stageKey, 'static-end-composite');
    final sourceExactAfter = listEquals(endSource, expected(f, 0));
    if (!sourceExactAfter) {
      throw StateError('Static final source differs from phase zero');
    }
    report.addAll({
      'status': 'completed',
      'diagnosticsStart': initial,
      'elapsedUs': measureEndUs - measureStartUs,
      'cycles': <Map<String, Object?>>[],
      'frameTimingRaw': raw,
      'frameTimingWindow': selected,
      'windowAfterUs': begin,
      'windowThroughUs': end,
      'committedPhasesPerSecond': 0.0,
      'rssStart': resourcesStart['rssBytes'],
      'rssEnd': resourcesEnd['rssBytes'],
      'idleResourceReadings': {
        'start': resourcesStart,
        'end': resourcesEnd,
        'cpuTimeUs': null,
        'gpuTimeUs': null,
      },
      'idleTimingObservation': {
        'warmupStartUs': warmStartUs,
        'warmupEndUs': warmEndUs,
        'measurementStartUs': measureStartUs,
        'measurementEndUs': measureEndUs,
        'drainEndUs': drainEndUs,
        'callbackBatches': batches,
        'clock': 'fixtureMonotonicStopwatchUs',
      },
      'staticObservation': {
        'warmupStart': warmupStart,
        'warmupEnd': warmupEnd,
        'measurementStart': measurementStart,
        'measurementEnd': measurementEnd,
        'warmupElapsedUs': warmEndUs - warmStartUs,
        'startCompositeInteriorRgbMae': activity,
        'startConfirmedOptics': endpointOptics,
        'sourceExactBefore': true,
        'sourceExactAfter': sourceExactAfter,
        'compositeBytesEqual': listEquals(startComposite, endComposite),
      },
      'summary': {
        'cycleUs': stats(const <int>[]),
        'submitUs': stats(const <int>[]),
        'preStepPublicationPhaseAgeEstimate': stats(const <int>[]),
        for (final k in ['buildUs', 'rasterUs', 'totalUs'])
          k: stats(selected.map((x) => x[k]!)),
      },
      'timingNote': 'Timer-only retained static observation. No driver frame submissions or in-window readbacks. Engine timings, passive probe counts and retained endpoint pixels do not measure GPU execution, presentation, or independently retained layer paints.',
      'publicationAgeNote': 'No changing-content requirement for retained phase zero; no presented source age inferred.',
    });
  }

  @override
  Widget build(BuildContext context) {
    if (image == null) return const SizedBox.expand();
    if (!c.moving) stageBuilds++;
    Widget sourcePaint = CustomPaint(
      painter: SourcePainter(image!, shift, f.dpr),
      size: stageSize,
    );
    if (!c.moving) {
      sourcePaint = _PaintProbe(
        onPaint: () => sourcePaints++,
        child: sourcePaint,
      );
    }
    final source = RepaintBoundary(key: sourceKey, child: sourcePaint);
    Widget scene = adapter.scene(
      FixtureFrame(
        source,
        sourceKey,
        f.bounds(lensPhase),
        f.radius,
        f.dpr,
        sourceScroll,
        sourcePhase,
      ),
    );
    if (!c.moving) {
      scene = _PaintProbe(onPaint: () => stagePaints++, child: scene);
    }
    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(
        size: stageSize,
        child: RepaintBoundary(key: stageKey, child: scene),
      ),
    );
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }
}
