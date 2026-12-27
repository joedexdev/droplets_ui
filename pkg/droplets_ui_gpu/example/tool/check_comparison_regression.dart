import 'dart:convert';
import 'dart:io';

/// Small synthetic comparator contract test, not GPU or benchmark evidence.
Future<void> main() async {
  final directory = Directory.systemTemp.createTempSync('liquid-gpu-cohort-');
  final comparator = File.fromUri(Platform.script).parent.uri
      .resolve('compare_production_benchmark.dart')
      .toFilePath();
  final paths = [
    for (final mode in ['baseline', 'explicit', 'gpu'])
      '${directory.path}/$mode.json',
  ];
  final reports = <Map<String, Object?>>[];
  try {
    for (final (i, mode) in ['baseline', 'explicit', 'gpu'].indexed) {
      final records = <Map<String, Object?>>[];
      final path = paths[i];
      for (final phase in [30, 91]) {
        final prefix = phase == 30
            ? '$path.preflight'
            : '$path.preflight-$phase';
        final source = [phase, 30, 100, 255, 80, 50, 20, 255];
        final optical = [...source];
        if (i != 0) optical[0] += 20;
        File('$prefix-source.rgba').writeAsBytesSync(source);
        File('$prefix-baseline.rgba').writeAsBytesSync(source);
        File('$prefix.rgba').writeAsBytesSync(optical);
        records.add({
          'passed': true,
          'phase': phase,
          'width': 2,
          'height': 1,
          'sourceWidth': 2,
          'sourceHeight': 1,
          'sourcePhase': phase,
          'sourceRevision': phase == 30 ? 2 : 3,
        });
      }
      reports.add({
        'mode': mode,
        'status': 'completed',
        'profile': true,
        'quality': 'efficient',
        'case': 'overlap',
        'display': {'dpr': 1},
        'scene': {'scrolling': true, 'widgetDiagnostic': false},
        'material': {'blurSigma': 3},
        'measurementSeconds': 2,
        'warmupSeconds': 1,
        'gpuSetupUs': 100,
        'summary': {
          'gpuRenderUs': {'max': 1},
        },
        'preflights': records,
      });
    }
    void save() {
      for (var i = 0; i < paths.length; i++) {
        File(paths[i]).writeAsStringSync(jsonEncode(reports[i]));
      }
    }

    Future<void> check(bool passed, String label) async {
      save();
      final result = await Process.run(Platform.resolvedExecutable, [
        comparator,
        ...paths,
      ]);
      if ((result.exitCode == 0) != passed) {
        throw StateError(
          '$label: unexpected comparator exit ${result.exitCode}\n${result.stdout}\n${result.stderr}',
        );
      }
      stdout.writeln('$label: passed');
    }

    await check(true, 'two exact source phases and matched optical output');
    reports[2]['mode'] = 'widget';
    await check(false, 'reject a diagnostic widget as an explicit transport');
    reports[2]['mode'] = 'atlas';
    await check(true, 'two matched phases with a single-pass atlas');
    final later = File('${paths[2]}.preflight-91-source.rgba');
    final original = later.readAsBytesSync();
    later.writeAsBytesSync([...original]..[0] = 42);
    await check(false, 'reject second-phase stale source');
    later.writeAsBytesSync(original);
    final preflight =
        (reports[2]['preflights'] as List<Map<String, Object?>>)[1];
    preflight['sourcePhase'] = 30;
    await check(false, 'reject wrong source phase metadata');
    preflight['sourcePhase'] = 91;
    final effect = File('${paths[2]}.preflight-91.rgba');
    final old = effect.readAsBytesSync();
    effect.writeAsBytesSync([...old]..[0] = 0);
    await check(false, 'reject second-phase optical mismatch');
    effect.writeAsBytesSync(old);
    for (final report in reports) {
      report['quality'] = 'auto';
    }
    await check(false, 'reject auto as fixed-quality comparison');
  } finally {
    directory.deleteSync(recursive: true);
  }
}
