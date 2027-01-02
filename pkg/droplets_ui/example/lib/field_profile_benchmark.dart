// Isolate the shader cost of extending eight moving field shadows. No editor,
// scene capture, route or platform keyboard participates in this benchmark.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/widgets.dart';

const _size = Size(240, 48);
const _material = DropletMaterial(
  tint: Color(0xbdffffff),
  blurSigma: 3.5,
  optics: DropletOptics(saturation: 2, light: .75, thickness: 20.16),
);

Future<void> main() async {
  if (!kProfileMode) throw StateError('Run this target in profile mode');
  WidgetsFlutterBinding.ensureInitialized();
  await DropletCohesionSurface.precache(_material);
  final recorder = ui.PictureRecorder();
  final bounds = Offset.zero & _size;
  Canvas(recorder).drawRect(
    bounds,
    Paint()
      ..shader = ui.Gradient.linear(bounds.topLeft, bounds.bottomRight, const [
        Color(0xff2073ea),
        Color(0xffffb642),
      ]),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(240, 48);
  picture.dispose();
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: _Fields(DropletImageSource(image)),
    ),
  );
}

class _Fields extends StatefulWidget {
  const _Fields(this.source);
  final DropletImageSource source;
  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  bool _extended = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final view = View.of(context);
    final size = view.physicalSize / view.devicePixelRatio;
    if (size.width < 620 || size.height < 440) {
      stderr.writeln('Window too small for all eight fields');
      exit(1);
    }
    final refreshRate = view.display.refreshRate;
    final hz = refreshRate.isFinite && refreshRate > 0 ? refreshRate : 60.0;
    final samples = <Map<String, Object>>[];
    // Reverse pair order to expose thermal or background load differences.
    for (final extended in [false, true, true, false, false, true]) {
      setState(() => _extended = extended);
      _clock.repeat();
      await Future<void>.delayed(const Duration(seconds: 2));
      final frames = <ui.FrameTiming>[];
      void record(List<ui.FrameTiming> batch) => frames.addAll(batch);
      SchedulerBinding.instance.addTimingsCallback(record);
      final start =
          SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
      await Future<void>.delayed(const Duration(seconds: 6));
      final end =
          SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
      _clock.stop();
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      SchedulerBinding.instance.removeTimingsCallback(record);
      frames.removeWhere((t) {
        final vsync = t.timestampInMicroseconds(ui.FramePhase.vsyncStart);
        return vsync <= start || vsync > end;
      });
      if (frames.length < 100) {
        stderr.writeln('Too few visible frames');
        exit(1);
      }
      final raster = frames.map((t) => t.rasterDuration.inMicroseconds).toList()
        ..sort();
      final build = frames.map((t) => t.buildDuration.inMicroseconds).toList()
        ..sort();
      final p95 = (.95 * frames.length).ceil() - 1;
      samples.add({
        'extended': extended,
        'frames': frames.length,
        'buildP95Us': build[p95],
        'rasterP95Us': raster[p95],
        'rasterP99Us': raster[(.99 * frames.length).ceil() - 1],
        'rasterOverBudget': raster.where((t) => t * hz > 1000000).length,
      });
    }
    stdout.writeln(
      'FIELD_RESULT ${jsonEncode({
        'sdk': Platform.version,
        'os': Platform.operatingSystem,
        'size': [size.width, size.height],
        'dpr': view.devicePixelRatio,
        'hz': hz,
        'samples': samples,
      })}',
    );
    await stdout.flush();
    exit(0);
  }

  @override
  Widget build(BuildContext context) => Center(
    child: AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final width = 210 + 30 * math.cos(_clock.value * math.pi * 2);
        final geometry = DropletCohesionGeometry(
          shapes: [
            DropletCohesionShape.roundedRect(
              Rect.fromLTWH(0, 0, width, 48),
              corners: BorderRadius.circular(24),
            ),
            DropletCohesionShape.circle(
              center: const Offset(216, 24),
              radius: 24,
            ),
          ],
          smoothness: 10,
          opticalFrame: Offset.zero & _size,
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 4; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var j = 0; j < 2; j++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 16,
                      ),
                      child: DropletCohesionSurface(
                        geometry: geometry,
                        material: _material,
                        source: widget.source,
                        outputSize: _size,
                        extendShadow: _extended,
                        shadow: const DropletMergedShadow(
                          opacity: .11484,
                          softness: 34.0272,
                          offset: 8.008,
                          flush: true,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    ),
  );

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }
}
