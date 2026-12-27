import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

bool _equal(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<Map<String, Object>> _comparePhase(
  List<String> paths,
  List<Map<String, dynamic>> records,
  int phase,
) async {
  final baseline = records.first;
  for (final record in records) {
    if (record['passed'] != true ||
        [
          'phase',
          'width',
          'height',
          'sourceWidth',
          'sourceHeight',
          'sourcePhase',
          'sourceRevision',
        ].any((key) => record[key] != baseline[key])) {
      throw StateError('Invalid or unmatched preflight phase $phase');
    }
  }
  final prefixes = [
    for (final path in paths)
      phase == 30 ? '$path.preflight' : '$path.preflight-$phase',
  ];
  final raw = [
    for (final prefix in prefixes) await File('$prefix.rgba').readAsBytes(),
  ];
  final bases = [
    for (final prefix in prefixes)
      await File('$prefix-baseline.rgba').readAsBytes(),
  ];
  final sources = [
    for (final prefix in prefixes)
      await File('$prefix-source.rgba').readAsBytes(),
  ];
  final w = baseline['width'] as int, h = baseline['height'] as int;
  final sw = baseline['sourceWidth'] as int,
      sh = baseline['sourceHeight'] as int;
  if (w <= 0 ||
      h <= 0 ||
      sw <= 0 ||
      sh <= 0 ||
      [...raw, ...bases].any((b) => b.length != w * h * 4) ||
      sources.any((b) => b.length != sw * sh * 4)) {
    throw StateError('Raw preflight extent mismatch at phase $phase');
  }
  if (!_equal(sources[0], sources[1]) ||
      !_equal(sources[0], sources[2]) ||
      !_equal(bases[0], bases[1]) ||
      !_equal(bases[0], bases[2]) ||
      !_equal(raw[0], bases[0])) {
    throw StateError(
      'Actual source or no-effect composition differs at phase $phase',
    );
  }
  final histogram = List<int>.filled(256, 0);
  var changed = 0, sum = 0, alphaMax = 0;
  for (var i = 0; i < raw[0].length; i += 4) {
    var delta = 0;
    for (var c = 0; c < 3; c++) {
      delta = math.max(delta, (raw[1][i + c] - raw[0][i + c]).abs());
      delta = math.max(delta, (raw[2][i + c] - raw[0][i + c]).abs());
    }
    alphaMax = math.max(alphaMax, (raw[1][i + 3] - raw[2][i + 3]).abs());
    if (delta <= 2) continue;
    changed++;
    for (var c = 0; c < 3; c++) {
      final e = (raw[1][i + c] - raw[2][i + c]).abs();
      histogram[e]++;
      sum += e;
    }
  }
  if (changed == 0) {
    throw StateError('No optical pixels changed at phase $phase');
  }
  var p95 = 0, seen = 0;
  for (; p95 < histogram.length; p95++) {
    seen += histogram[p95];
    if (seen >= changed * 3 * .95) break;
  }
  final mae = sum / (changed * 3);
  return {
    'phase': phase,
    'actualSourcePixelsIdentical': true,
    'changedPixels': changed,
    'rgbMae': mae,
    'rgbP95': p95,
    'alphaMax': alphaMax,
    'passed': mae <= 3 && p95 <= 10 && alphaMax <= 1,
  };
}

Future<void> main(List<String> args) async {
  try {
    if (args.length != 3) {
      throw ArgumentError('Expected baseline.json explicit.json gpu.json');
    }
    final reports = [
      for (final path in args)
        jsonDecode(await File(path).readAsString()) as Map<String, dynamic>,
    ];
    final baseline = reports.first;
    final transport = reports.last['mode'];
    if (transport != 'gpu' && transport != 'atlas') {
      throw StateError('Expected an explicit GPU transport report');
    }
    final modes = ['baseline', 'explicit', transport];
    for (var i = 0; i < reports.length; i++) {
      final r = reports[i];
      if (r['mode'] != modes[i] ||
          r['status'] != 'completed' ||
          r['profile'] != true ||
          r['quality'] == 'auto' ||
          r['scene']['widgetDiagnostic'] != false ||
          [
            'case',
            'quality',
            'display',
            'scene',
            'material',
            'measurementSeconds',
            'warmupSeconds',
          ].any((key) => jsonEncode(r[key]) != jsonEncode(baseline[key]))) {
        throw StateError(
          'Reports are not a completed fixed-quality matched cohort',
        );
      }
      final phases = (r['preflights'] as List).map((p) => p['phase']).toList();
      if (jsonEncode(phases) != '[30,91]') {
        throw StateError('Missing ordered preflight phases');
      }
      final moving = r['scene']['scrolling'] == true;
      for (final preflight in r['preflights'] as List) {
        if (preflight['sourcePhase'] != (moving ? preflight['phase'] : 0) ||
            (preflight['sourceRevision'] as int) < 1) {
          throw StateError('Preflight source phase does not match scene');
        }
      }
    }
    if (reports[2]['gpuSetupUs'] == null ||
        reports[2]['summary']['gpuRenderUs']['max'] <= 0) {
      throw StateError('GPU report has no genuine GPU timing evidence');
    }
    // Both phases must pass; a retained source must actually be retained and
    // a moving source must visibly change. No all-phase freshness claim.
    final early = await File('${args.first}.preflight-source.rgba')
        .readAsBytes();
    final late = await File('${args.first}.preflight-91-source.rgba')
        .readAsBytes();
    if (_equal(early, late) == (baseline['scene']['scrolling'] == true)) {
      throw StateError(
        'Captured source freshness disagrees with the scene policy',
      );
    }
    final phases = [
      for (final (index, phase) in [30, 91].indexed)
        await _comparePhase(args, [
          for (final report in reports)
            report['preflights'][index] as Map<String, dynamic>,
        ], phase),
    ];
    final passed = phases.every((p) => p['passed'] == true);
    stdout.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'case': baseline['case'],
        'quality': baseline['quality'],
        'transport': transport,
        'phases': phases,
        'passed': passed,
        'note': 'Two sampled phases, independent explicit source optics; not all-frame or upstream fidelity proof.',
      }),
    );
    if (!passed) exitCode = 1;
  } catch (error) {
    stdout.writeln(jsonEncode({'passed': false, 'error': '$error'}));
    exitCode = 1;
  }
}
