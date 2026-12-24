// Profile the same grid on both sides of the button migration. Drive the
// public hover state without input dispatch. Keep the backdrop static.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/diagnostics.dart';

const _pairs = bool.fromEnvironment('COHESION_PROFILE');

void main() {
  if (!kProfileMode) throw StateError('Use a native profile build');
  runApp(
    WidgetsApp(
      color: const Color(0xfff0f0fa),
      builder: (_, _) => const _Grid(),
    ),
  );
}

class _Grid extends StatefulWidget {
  const _Grid();
  @override
  State<_Grid> createState() => _GridState();
}

class _GridState extends State<_Grid> with SingleTickerProviderStateMixin {
  final _states = List.generate(64, (_) => WidgetStatesController());
  final _scene = LiquidSceneController();
  int _count = 1;
  bool _cohere = false;
  final _row = GlobalKey();

  int get _joined {
    final row = _row.currentContext;
    return row == null ? 0 : LiquidRenderDiagnostics.joinedBodiesOf(row);
  }

  void _update() {
    final hover = _clock.value < .5;
    for (var i = 0; i < _count; i++) {
      _states[i].update(WidgetState.hovered, hover);
    }
  }

  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    _clock.addListener(_update);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final view = View.of(context);
    final size = view.physicalSize / view.devicePixelRatio;
    if (size.width < 620 || size.height < 440) {
      stderr.writeln('Window too small for the grid');
      exit(1);
    }
    final hz = view.display.refreshRate;
    final samples = <Map<String, Object>>[];
    for (final count
        in _pairs ? [2, -2, -2, 2, 4, -4, -4, 4] : [1, 8, 32, 64]) {
      _cohere = count > 0 && _pairs;
      setState(() => _count = count.abs());
      // Enter each sample at the same animation phase. Check the rest
      // geometry before the first hover so warmup cannot hide a fallback.
      if (_pairs) {
        _clock.value = .75;
        await Future<void>.delayed(const Duration(seconds: 1));
        final idle = _joined;
        stdout.writeln(
          'COHESION count=$count idle=$idle captures=${_scene.captureCount}',
        );
      }
      _clock.repeat();
      await Future<void>.delayed(const Duration(seconds: 2));
      final startCaptures = _scene.captureCount;
      // Inspect the same draw witness used by native integration tests.
      final joined = _joined;
      if (_pairs && joined != (_cohere ? _count : 0)) {
        stderr.writeln(
          'Unexpected joined count $joined for $count, warm captures $startCaptures',
        );
        exit(1);
      }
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
      frames.removeWhere(
        (t) =>
            t.timestampInMicroseconds(ui.FramePhase.vsyncStart) <= start ||
            t.timestampInMicroseconds(ui.FramePhase.vsyncStart) > end,
      );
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
        'surfaces': _count,
        'joinedAtWarmup': joined,
        'windowUs': end - start,
        'warmCaptureCount': startCaptures,
        'newCaptures': _scene.captureCount - startCaptures,
        'buildP50Us': build[(.50 * frames.length).ceil() - 1],
        'rasterP50Us': raster[(.50 * frames.length).ceil() - 1],
        'buildP99Us': build[(.99 * frames.length).ceil() - 1],
        for (final budget in [60, 90, 120])
          'over${budget}Hz': frames
              .where(
                (f) =>
                    f.buildDuration.inMicroseconds * budget > 1000000 ||
                    f.rasterDuration.inMicroseconds * budget > 1000000,
              )
              .length,
        'frames': frames.length,
        'buildP95Us': build[p95],
        'rasterP95Us': raster[p95],
        'rasterP99Us': raster[(.99 * frames.length).ceil() - 1],
        'rasterOverBudget': raster.where((t) => t * hz > 1000000).length,
      });
    }
    stdout.writeln(
      'GRID_RESULT ${jsonEncode({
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
    child: SizedBox(
      width: 608,
      height: 432,
      child: LiquidScene(
        controller: _scene,
        buttonCohesion: _cohere,
        background: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xff93c5fd), Color(0xfffbcfe8)],
            ),
          ),
        ),
        child: _pairs
            ? Center(
                child: Row(
                  key: _row,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    for (var i = 0; i < _count; i++)
                      SizedBox(
                        width: 80,
                        height: 48,
                        child: LiquidButton(
                          statesController: _states[i],
                          onPressed: () {},
                          child: Text('$i'),
                        ),
                      ),
                  ],
                ),
              )
            : Wrap(
                spacing: 4,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < _count; i++)
                    SizedBox(
                      width: 72,
                      height: 48,
                      child: LiquidButton(
                        statesController: _states[i],
                        onPressed: () {},
                        child: Text('$i'),
                      ),
                    ),
                ],
              ),
      ),
    ),
  );

  @override
  void dispose() {
    _clock.dispose();
    for (final state in _states) {
      state.dispose();
    }
    _scene.dispose();
    super.dispose();
  }
}
