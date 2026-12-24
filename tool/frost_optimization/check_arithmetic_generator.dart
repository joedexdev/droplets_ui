import 'dart:io';

import '../generate_shaders.dart';
import 'efficient_arithmetic.dart';

/// Source-only check. Run from repository root after the frozen batch ends.
/// No asset writes or compiler invocations.
void main(List<String> args) {
  if (args.isNotEmpty && (args.length != 1 || args.single != '--candidate-active')) {
    throw ArgumentError('Expected no arguments or --candidate-active');
  }
  final common = File('shaders/optics.glsl')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');
  final baseline = generateShaderSources(common);
  final candidate = generateShaderSources(common, efficientArithmetic: true);
  final repeated = generateShaderSources(common, efficientArithmetic: true);
  const changed = {
    'pkg/liquidglass_ui/shaders/surface.frag',
    'pkg/liquidglass_ui/shaders/surface_edge_frost.frag',
    'pkg/liquidglass_ui/shaders/surface_edge_frost_live.frag',
    'pkg/liquidglass_ui/shaders/surface_edge_frost_press.frag',
    'pkg/liquidglass_ui/shaders/surface_edge_frost_press_live.frag',
    'pkg/liquidglass_ui/shaders/surface_edge_frost_press_reflection.frag',
    'pkg/liquidglass_ui/shaders/surface_edge_frost_reflection.frag',
  };
  if (baseline.length != candidate.length || candidate.length != repeated.length) {
    throw StateError('Generated path set changed');
  }
  for (final MapEntry(key: path, value: original) in baseline.entries) {
    final next = candidate[path];
    if (next == null || next != repeated[path]) {
      throw StateError('Missing or nondeterministic source: $path');
    }
    if ((next != original) != changed.contains(path)) {
      throw StateError('Unexpected candidate delta: $path');
    }
    final live = path.endsWith('_live.frag');
    if (stripEfficientFrostArithmetic(next, live: live) != original) {
      throw StateError('Candidate modified original fallback: $path');
    }
    if (changed.contains(path)) {
      final marker = '  // Opt-in efficient frost: separate float32 factors.\n';
      final start = next.indexOf(marker);
      final end = next.indexOf('  float total = 0.0;', start);
      final fast = next.substring(start, end);
      final sampler = live ? 'sampleAt(liveMap, at)' : 'sampleAt(at)';
      if (sampler.allMatches(fast).length != 24 ||
          'result += color * '.allMatches(fast).length != 24 ||
          !fast.contains('if (taps == 12.0 && phase == 0.37)') ||
          !fast.contains('return result / 7.33737993;')) {
        throw StateError('Unexpected efficient tap structure: $path');
      }
    }
    final expected = args.contains('--candidate-active') ? next : original;
    final actual = File(path).readAsStringSync().replaceAll('\r\n', '\n');
    if (actual != expected) {
      throw StateError('Asset differs from selected generation mode: $path');
    }
  }
  if (!changed.every(candidate.containsKey)) {
    throw StateError('Expected candidate output missing');
  }
  const edge = 'pkg/liquidglass_ui/shaders/surface_edge_frost.frag';
  if (restoreUnrotatedEdgeFrost(candidate[edge]!, common) !=
      restoreUnrotatedEdgeFrost(baseline[edge]!, common)) {
    throw StateError('Cohesion legacy source changed');
  }
  stdout.writeln('Deterministic candidate and legacy source checks passed.');
}
