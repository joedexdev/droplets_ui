// Desktop Profile harness derived from pref-experiment-01 (f604090).
// Keep synthetic input, optical validity and frame timing separate.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:droplets_ui/diagnostics.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'catalog_page.dart';

final _count = int.parse(Platform.environment['RANGE_COUNT'] ?? '8');
final _mode = Platform.environment['RANGE_MODE'] ?? 'shared';
final _seconds = int.parse(Platform.environment['RANGE_SECONDS'] ?? '30');
final _boundary = Platform.environment['RANGE_BOUNDARY'] == '1';

void main() {
  if (!kProfileMode ||
      ![1, 8].contains(_count) ||
      !['shared', 'distinct', 'moving'].contains(_mode) ||
      _seconds < 1 ||
      _seconds > 120) {
    throw ArgumentError(
      'Expected Profile, 1/8 ranges, shared/distinct/moving, 1–120 seconds',
    );
  }
  runApp(
    WidgetsApp(
      color: const Color(0xfffafafa),
      pageRouteBuilder: catalogRouteFactory,
      home: const _Workload(),
    ),
  );
}

class _Workload extends StatefulWidget {
  const _Workload();
  @override
  State<_Workload> createState() => _WorkloadState();
}

class _WorkloadState extends State<_Workload> {
  final _keys = List.generate(_count, (_) => GlobalKey());
  final _starts = List.filled(_count, 0);
  final _ends = List.filled(_count, 0);
  final _requests = List.filled(_count, 0);
  final _clock = Stopwatch()..start();
  int _pointer = 0;
  late final _values = List.generate(
    _count,
    (i) => ValueNotifier(
      DropletRangeValues(.25, .75 + (_mode == 'shared' ? 0 : i * .02)),
    ),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Widget _control(int i) {
    final child = SizedBox(
      width: 240,
      child: ValueListenableBuilder(
        valueListenable: _values[i],
        builder: (_, value, _) => DropletRangeSlider(
          key: _keys[i],
          values: value,
          onChanged: (next) {
            _requests[i]++;
            if (_mode == 'moving') _values[i].value = next;
          },
          onChangeStart: (_) => _starts[i]++,
          onChangeEnd: (_) => _ends[i]++,
        ),
      ),
    );
    return _boundary ? RepaintBoundary(child: child) : child;
  }

  @override
  Widget build(BuildContext context) => CatalogPage(
    background: const Color(0xfffef7ff),
    body: Center(
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        children: [for (var i = 0; i < _count; i++) _control(i)],
      ),
    ),
  );

  Future<void> _cycle({bool inspect = false}) async {
    final active = <(int, Offset)>[];
    for (final key in _keys) {
      final box = key.currentContext!.findRenderObject()! as RenderBox;
      final start = box.localToGlobal(
        Offset(box.size.width * .25, box.size.height / 2),
      );
      final pointer = ++_pointer;
      GestureBinding.instance.handlePointerEvent(
        PointerDownEvent(
          pointer: pointer,
          position: start,
          timeStamp: _clock.elapsed,
          kind: PointerDeviceKind.touch,
          buttons: kPrimaryButton,
        ),
      );
      active.add((pointer, start));
    }
    await Future<void>.delayed(const Duration(milliseconds: 32));
    var dx = 0.0;
    for (var step = 0; step < 20; step++) {
      final next = step < 10 ? 25.0 + 3 * step : 5.2 * (19 - step);
      for (final (pointer, start) in active) {
        GestureBinding.instance.handlePointerEvent(
          PointerMoveEvent(
            pointer: pointer,
            position: start + Offset(next, 0),
            delta: Offset(next - dx, 0),
            timeStamp: _clock.elapsed,
            kind: PointerDeviceKind.touch,
            buttons: kPrimaryButton,
          ),
        );
      }
      dx = next;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (inspect && step == 9) _checkSources();
    }
    for (final (pointer, start) in active) {
      GestureBinding.instance.handlePointerEvent(
        PointerUpEvent(
          pointer: pointer,
          position: start,
          timeStamp: _clock.elapsed,
          kind: PointerDeviceKind.touch,
        ),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }

  void _checkSources() {
    for (final key in _keys) {
      var valid = false;
      void visit(Element e) {
        final w = e.widget;
        if (w is DropletSurface &&
            w.renderer == DropletRenderMode.explicit &&
            w.source?.isValid == true) {
          valid = true;
        }
        e.visitChildren(visit);
      }

      (key.currentContext! as Element).visitChildren(visit);
      if (!valid) throw StateError('Missing pressed optical source at $key');
    }
  }

  void _checkCounters() {
    if (!DropletRenderDiagnostics.enabled) return;
    final counts = DropletRenderDiagnostics.snapshot()['counts']! as Map;
    if (counts['explicitFallback'] != 0 ||
        counts['trackMissingSource'] != 0 ||
        (counts['explicitBind'] as int) < _count ||
        counts['trackImageCreated'] != counts['trackImageReleased']) {
      throw StateError('Incomplete optical rendering: $counts');
    }
  }

  Future<void> _run() async {
    final report = <String, Object?>{
      'controls': _count,
      'mode': _mode,
      'boundary': _boundary,
      'sdk': Platform.version,
      'diagnostics': DropletRenderDiagnostics.enabled,
    };
    final frames = <List<int>>[];
    void timings(List<ui.FrameTiming> batch) {
      for (final t in batch) {
        frames.add([
          t.timestampInMicroseconds(ui.FramePhase.vsyncStart),
          t.buildDuration.inMicroseconds,
          t.rasterDuration.inMicroseconds,
          t.totalSpan.inMicroseconds,
        ]);
      }
    }

    try {
      final view = View.of(context);
      await DropletSurface.precache(
        DropletMaterial.clear,
        explicitSource: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      report['display'] = [
        view.physicalSize.width,
        view.physicalSize.height,
        view.devicePixelRatio,
        view.display.refreshRate,
      ];
      final warm = Stopwatch()..start();
      do {
        await _cycle(inspect: true);
      } while (warm.elapsed.inSeconds < 5);
      // The 800 ms between gestures can be shorter than the final spring
      // tail. Drain before resetting counters so no image spans the reset.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      _checkCounters();
      report['warmupUs'] = warm.elapsedMicroseconds;
      for (final list in [_starts, _ends, _requests]) {
        list.fillRange(0, _count, 0);
      }
      DropletRenderDiagnostics.reset();
      SchedulerBinding.instance.addTimingsCallback(timings);
      final watch = Stopwatch()..start();
      var cycles = 0;
      do {
        await _cycle();
        cycles++;
      } while (watch.elapsed.inSeconds < _seconds);
      final elapsedUs = watch.elapsedMicroseconds;
      // Include late callbacks and final releases in the same sample.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      report.addAll({
        'elapsedUs': elapsedUs,
        'cycles': cycles,
        'starts': _starts,
        'ends': _ends,
        'requests': _requests,
        'render': DropletRenderDiagnostics.snapshot(),
      });
      for (var i = 0; i < _count; i++) {
        if (_starts[i] != cycles ||
            _ends[i] != cycles ||
            _requests[i] < cycles) {
          throw StateError('Incomplete interaction on range $i');
        }
      }
      _checkCounters();
      if (frames.isEmpty) throw StateError('No frame timings');
      report['frames'] = frames.toList();
      frames.clear();
      await Future<void>.delayed(const Duration(seconds: 1));
      report['idleFrames'] = frames.length;
      if (frames.isNotEmpty) throw StateError('Unexpected idle frames');
      report['status'] = 'completed';
    } catch (error, stack) {
      report['status'] = 'failed';
      report['error'] = '$error\n$stack';
    } finally {
      SchedulerBinding.instance.removeTimingsCallback(timings);
      stdout.writeln('RANGE_RESULT ${jsonEncode(report)}');
      await stdout.flush();
      exit(report['status'] == 'completed' ? 0 : 1);
    }
  }

  @override
  void dispose() {
    for (final value in _values) {
      value.dispose();
    }
    super.dispose();
  }
}
