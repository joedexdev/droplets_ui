import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

/// Run with three individual reports from the same case, display and trial:
/// dart tool/compare_production_benchmark.dart baseline.json explicit.json live.json
/// The retained (static background) scene path is also comparable here.
Future<void> main(List<String> args) async {
  if (args.length != 3) {
    stderr.writeln(
      'Expected baseline.json explicit.json live-or-retained-scene.json',
    );
    exitCode = 2;
    return;
  }
  final reports = [
    for (final path in args)
      jsonDecode(await File(path).readAsString()) as Map<String, dynamic>,
  ];
  final baseline = reports[0];
  if (baseline['quality'] == 'auto') {
    throw StateError(
      'Adaptive quality trials are diagnostic: fixed-tier optical equivalence is required for a speed ranking',
    );
  }
  final retainedScene =
      reports[2]['mode'] == 'scene' && baseline['case'] == 'retained';
  Map<String, dynamic> sceneSignature(Map<String, dynamic> report) {
    final scene = Map<String, dynamic>.from(report['scene'] as Map);
    if (retainedScene && scene['scrolling'] == false) {
      scene.remove('sourcePolicy');
    }
    return scene;
  }

  if (reports[0]['mode'] != 'baseline' ||
      reports[1]['mode'] != 'explicit' ||
      (reports[2]['mode'] != 'live' && !retainedScene) ||
      reports.any(
        (r) =>
            r['status'] != 'completed' ||
            r['case'] != baseline['case'] ||
            jsonEncode(r['display']) != jsonEncode(baseline['display']) ||
            jsonEncode(sceneSignature(r)) !=
                jsonEncode(sceneSignature(baseline)) ||
            jsonEncode(r['material']) != jsonEncode(baseline['material']) ||
            r['quality'] != baseline['quality'] ||
            r['preflight']['passed'] != true ||
            r['preflight']['phase'] != baseline['preflight']['phase'] ||
            r['preflight']['width'] != baseline['preflight']['width'] ||
            r['preflight']['height'] != baseline['preflight']['height'],
      )) {
    throw StateError('Reports are incomplete or not a matched cohort');
  }
  List<Map<String, dynamic>> phases(Map<String, dynamic> report) => [
    for (final phase
        in (report['preflightPhases'] as List? ?? [report['preflight']]))
      Map<String, dynamic>.from(phase as Map),
  ];
  final phaseLists = reports.map(phases).toList();
  final basePhases = phaseLists.first;
  final phaseNumbers = basePhases.map((p) => p['phase'] as int).toList();
  if (phaseNumbers.isEmpty ||
      phaseNumbers.toSet().length != phaseNumbers.length ||
      phaseLists.any(
        (list) =>
            list.length != basePhases.length ||
            List.generate(list.length, (i) => i).any(
              (i) =>
                  list[i]['phase'] != basePhases[i]['phase'] ||
                  list[i]['width'] != basePhases[i]['width'] ||
                  list[i]['height'] != basePhases[i]['height'] ||
                  list[i]['passed'] != true,
            ),
      )) {
    throw StateError('Preflight phases are incomplete or unmatched');
  }
  final phaseResults = <Map<String, Object?>>[];
  for (final phase in basePhases) {
    final n = phase['phase'] as int;
    final suffix = n == 30 ? 'preflight' : 'phase-$n';
    final pixels = [
      for (final path in args) await File('$path.$suffix.rgba').readAsBytes(),
    ];
    final width = phase['width'] as int;
    final height = phase['height'] as int;
    if (pixels.any((p) => p.length != width * height * 4)) {
      throw StateError('Wrong raw pixel size at phase $n');
    }
    phaseResults.add({'phase': n, ...comparePixels(pixels)});
  }
  final maxMae = phaseResults
      .map((p) => p['rgbMae'] as double)
      .reduce(math.max);
  final maxP95 = phaseResults.map((p) => p['rgbP95'] as int).reduce(math.max);
  final passed = phaseResults.every((p) => p['matchedPixelGate'] == true);
  stdout.writeln(
    const JsonEncoder.withIndent('  ').convert({
      'case': baseline['case'],
      'comparison': reports[2]['mode'],
      'changedPixels': phaseResults.firstWhere(
        (p) => p['phase'] == 30,
        orElse: () => phaseResults.first,
      )['changedPixels'],
      'rgbMae': maxMae,
      'rgbP95': maxP95,
      'matchedPixelGate': passed,
      'phases': phaseResults,
      'note': 'Worst MAE and p95 across captured preflight phases. Changed region from either optical result vs baseline, threshold 2; only compare speed after reviewing this gate.',
    }),
  );
  if (!passed) exitCode = 1;
}

Map<String, Object> comparePixels(List<List<int>> pixels) {
  var changed = 0;
  var total = 0;
  final histogram = List<int>.filled(256, 0);
  for (var pos = 0; pos < pixels.first.length; pos += 4) {
    var delta = 0;
    for (var c = 0; c < 3; c++) {
      delta = math.max(delta, (pixels[0][pos + c] - pixels[1][pos + c]).abs());
      delta = math.max(delta, (pixels[0][pos + c] - pixels[2][pos + c]).abs());
    }
    if (delta <= 2) continue;
    changed++;
    for (var c = 0; c < 3; c++) {
      final error = (pixels[1][pos + c] - pixels[2][pos + c]).abs();
      total += error;
      histogram[error]++;
    }
  }
  if (changed == 0) throw StateError('No changed optical pixels');
  var p95 = 0;
  var seen = 0;
  for (; p95 < histogram.length; p95++) {
    seen += histogram[p95];
    if (seen >= changed * 3 * .95) break;
  }
  final mae = total / (changed * 3);
  return {
    'changedPixels': changed,
    'rgbMae': mae,
    'rgbP95': p95,
    'matchedPixelGate': mae <= 3 && p95 <= 10,
  };
}
