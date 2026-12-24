// Run the same executable workload on both Git revisions with `dart compile
// exe tool/benchmark_springs.dart -o <file>` and compare the JSON output.
// This measures CPU spring integration only, not frame or raster timing.
import 'dart:convert';
import 'dart:io';

import '../pkg/liquid_ui/lib/src/physics/liquid_motion.dart';

const _stateCount = 256;
const _frames = 20000;
const _specifications = [
  LiquidSpringSpec.press,
  LiquidSpringSpec.hoverX,
  LiquidSpringSpec.slide,
  LiquidSpringSpec.switchDrag,
];

Map<String, Object> _run(int activeCount, int frames) {
  final states = List.generate(
    _stateCount,
    (index) => LiquidSpringState((index % 7) / 6),
  );
  final stationaryTargets = states.map((state) => state.x).toList();
  var movingSteps = 0;
  final watch = Stopwatch()..start();
  for (var frame = 0; frame < frames; frame++) {
    final movingTarget = (frame ~/ 12).isEven ? 0.0 : 1.0;
    for (var index = 0; index < states.length; index++) {
      if (states[index].step(
        index < activeCount ? movingTarget : stationaryTargets[index],
        _specifications[index % _specifications.length],
        1 / 120,
      )) {
        movingSteps++;
      }
    }
  }
  watch.stop();
  return {
    'elapsedUs': watch.elapsedMicroseconds,
    'steps': frames * _stateCount,
    'movingSteps': movingSteps,
    'positionSum': states.fold<double>(0, (sum, state) => sum + state.x),
    'velocitySum': states.fold<double>(0, (sum, state) => sum + state.velocity),
  };
}

void main() {
  final samples = <String, List<Map<String, Object>>>{
    'settled': [],
    'mixed': [],
    'active': [],
  };
  const modes = {'settled': 0, 'mixed': 64, 'active': _stateCount};
  for (final count in modes.values) {
    _run(count, 1000);
  }
  for (var trial = 0; trial < 5; trial++) {
    for (final entry
        in (trial.isEven ? modes.entries : modes.entries.toList().reversed)) {
      samples[entry.key]!.add(_run(entry.value, _frames));
    }
  }
  stdout.writeln(jsonEncode({'sdk': Platform.version, 'samples': samples}));
}
