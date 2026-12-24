// Focused native Profile workload; not a sustained RC1 acceptance benchmark.
// The same fixture drives real Flutter range recognizers on both revisions.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:liquid_ui/liquid_ui.dart';
// Report internal lens positions on failed preflight without exposing a public test API.
// ignore: implementation_imports
import 'package:liquid_ui/src/controls/liquid_reference_track.dart';
import 'package:material_ui/material_ui.dart';

void main(List<String> args) {
  if (!kProfileMode || args.length != 2) exit(2);
  final count = int.parse(args[0]);
  if (count != 1 && count != 8) exit(2);
  runApp(MaterialApp(home: _Workload(count, File(args[1]))));
}

class _Workload extends StatefulWidget {
  const _Workload(this.count, this.output);
  final int count;
  final File output;

  @override
  State<_Workload> createState() => _WorkloadState();
}

class _WorkloadState extends State<_Workload> {
  late final _keys = List.generate(widget.count, (_) => GlobalKey());
  final _clock = Stopwatch()..start();
  int _pointer = 0, _requests = 0, _starts = 0, _ends = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Wrap(
        spacing: 24,
        runSpacing: 24,
        children: [
          for (final key in _keys)
            SizedBox(
              width: 240,
              child: LiquidRangeSlider(
                key: key,
                values: const RangeValues(.25, .75),
                onChanged: (_) => _requests++,
                onChangeStart: (_) => _starts++,
                onChangeEnd: (_) => _ends++,
              ),
            ),
        ],
      ),
    ),
  );

  Future<void> _cycle({bool preflight = false}) async {
    final active = <(int, Offset, Offset)>[];
    for (final key in _keys) {
      final box = key.currentContext!.findRenderObject()! as RenderBox;
      final start = box.localToGlobal(Offset(box.size.width * .25, box.size.height / 2));
      final pointer = ++_pointer;
      final end = start + const Offset(25, 0);
      GestureBinding.instance.handlePointerEvent(PointerDownEvent(
        pointer: pointer, position: start, timeStamp: _clock.elapsed,
        kind: PointerDeviceKind.touch, buttons: kPrimaryButton,
      ));
      active.add((pointer, start, end));
    }
    // Allow the platform gesture recognizers to observe distinct down/move
    // phases, like the native integration test rather than one event burst.
    await Future<void>.delayed(const Duration(milliseconds: 32));
    for (final (pointer, start, end) in active) {
      GestureBinding.instance.handlePointerEvent(PointerMoveEvent(
        pointer: pointer, position: end, delta: end - start,
        timeStamp: _clock.elapsed, kind: PointerDeviceKind.touch,
        buttons: kPrimaryButton,
      ));
    }
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (preflight) {
      var explicitPainters = 0;
      final details = <String>[];
      for (var attempt = 0; attempt < 20; attempt++) {
        explicitPainters = 0;
        details.clear();
        void visit(Element element) {
          final widget = element.widget;
          if (widget is CustomPaint && widget.painter.runtimeType.toString() == '_ExplicitPainter') {
            explicitPainters++;
          }
          if (widget is ReferenceRangeGlass) details.add('press=${widget.start.press}/${widget.end.press}');
          if (widget is LiquidSurface) details.add('source=${widget.source?.isValid}');
          if (widget is CustomPaint && widget.painter != null) details.add(widget.painter.runtimeType.toString());
          element.visitChildren(visit);
        }
        (context as Element).visitChildren(visit);
        if (explicitPainters >= widget.count) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (explicitPainters < widget.count || _starts < widget.count || _requests < widget.count) {
        throw StateError('Missing native gestures or explicit optical painters: $explicitPainters/$_starts/$_requests: $details');
      }
    }
    for (final (pointer, _, position) in active) {
      GestureBinding.instance.handlePointerEvent(PointerUpEvent(
        pointer: pointer, position: position, timeStamp: _clock.elapsed,
        kind: PointerDeviceKind.touch,
      ));
    }
    await Future<void>.delayed(const Duration(milliseconds: 750));
  }

  Future<void> _run() async {
    final report = <String, Object?>{'controls': widget.count, 'sdk': Platform.version, 'profile': kProfileMode};
    final frames = <Map<String, int>>[];
    void timings(List<ui.FrameTiming> batch) {
      for (final frame in batch) {
        frames.add({
          'vsyncUs': frame.timestampInMicroseconds(ui.FramePhase.vsyncStart),
          'buildUs': frame.buildDuration.inMicroseconds,
          'rasterUs': frame.rasterDuration.inMicroseconds,
          'totalUs': frame.totalSpan.inMicroseconds,
        });
      }
    }
    try {
      final view = View.of(context);
      report['display'] = {'dpr': view.devicePixelRatio, 'width': view.physicalSize.width, 'height': view.physicalSize.height, 'refreshHz': view.display.refreshRate};
      await Future<void>.delayed(const Duration(seconds: 1));
      await _cycle(preflight: true);
      await _cycle();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      report['preflight'] = 'explicit shader and native start/change callbacks observed';
      final startCount = _starts, endCount = _ends, requestCount = _requests;
      SchedulerBinding.instance.addTimingsCallback(timings);
      final watch = Stopwatch()..start();
      final rss = [ProcessInfo.currentRss];
      for (var cycle = 0; cycle < 6; cycle++) {
        await _cycle();
        rss.add(ProcessInfo.currentRss);
      }
      watch.stop();
      report['elapsedUs'] = watch.elapsedMicroseconds;
      report['rssBytes'] = rss;
      report['starts'] = _starts - startCount;
      report['ends'] = _ends - endCount;
      report['requests'] = _requests - requestCount;
      if (_starts - startCount != widget.count * 6 || _ends - endCount != widget.count * 6) {
        throw StateError('Incomplete native interaction workload');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      report['frames'] = List.of(frames);
      frames.clear();
      await Future<void>.delayed(const Duration(seconds: 2));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      report['idleFrames'] = frames.length;
      report['status'] = 'completed';
    } catch (error, stack) {
      report['status'] = 'failed';
      report['error'] = '$error\n$stack';
    } finally {
      SchedulerBinding.instance.removeTimingsCallback(timings);
      await widget.output.writeAsString(jsonEncode(report), flush: true);
      exit(report['status'] == 'completed' ? 0 : 1);
    }
  }
}
