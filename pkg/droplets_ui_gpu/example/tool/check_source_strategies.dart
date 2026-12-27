import 'dart:convert';
import 'dart:io';

List<int> _pixels(int seed) => [
  for (var i = 0; i < 32; i++) (seed + i * 7) & 0xff,
];

Map<String, dynamic> _report(String caseName, String sourcePolicy) => {
  'schema': 1,
  'mode': 'explicit',
  'case': caseName,
  'quality': 'reference',
  'profile': true,
  'status': 'completed',
  'display': {'dpr': 2, 'width': 1280, 'height': 720, 'refreshHz': 60},
  'scene': {
    'width': 2,
    'height': 1,
    'surfaces': 4,
    'scrolling': true,
    'animatedLenses': true,
    'sourcePolicy': sourcePolicy,
    'overlap': false,
    'resizing': false,
    'overlapPolicy': 'independent explicit source, ordinary stack order',
    'widgetDiagnostic': false,
    'pixelSnappedGeometry': true,
  },
  'material': {'tintArgb': '28ffffff', 'blurSigma': 3, 'optics': 'default'},
  'measurementSeconds': 2,
  'warmupSeconds': 1,
  'preflights': [
    for (final phase in [30, 91])
      {
        'phase': phase,
        'width': 4,
        'height': 2,
        'sourceWidth': 4,
        'sourceHeight': 2,
        'sourcePhase': phase,
        'sourceRevision': phase == 30 ? 2 : 3,
        'passed': true,
        'rgbaFile': '/nonexistent/$caseName-$phase.rgba',
        'baselineRgbaFile': '/nonexistent/$caseName-$phase-baseline.rgba',
        'sourceRgbaFile': '/nonexistent/$caseName-$phase-source.rgba',
      },
  ],
};

class _Fixture {
  _Fixture(this.directory)
    : multi = _report('multi', 'matched committed capture'),
      direct = _report('direct', 'crop from retained background'),
      zeroCopy = _report('zeroCopy', 'retained backing with viewport clamp') {
    for (final label in ['multi', 'direct', 'zeroCopy']) {
      for (final phase in [30, 91]) {
        bytes[sidecarPath(label, phase, 'output')] = _pixels(50 + phase);
        bytes[sidecarPath(label, phase, 'baseline')] = _pixels(20 + phase);
        bytes[sidecarPath(label, phase, 'source')] = _pixels(
          phase == 30 ? 11 : 97,
        );
      }
    }
  }

  final Directory directory;
  final Map<String, dynamic> multi;
  final Map<String, dynamic> direct;
  final Map<String, dynamic> zeroCopy;
  final Map<String, List<int>> bytes = {};

  String jsonPath(String label) => '${directory.path}/$label.json';

  String prefix(String label, int phase) {
    final path = jsonPath(label);
    return phase == 30 ? '$path.preflight' : '$path.preflight-$phase';
  }

  String sidecarPath(String label, int phase, String kind) {
    final prefix = this.prefix(label, phase);
    return switch (kind) {
      'output' => '$prefix.rgba',
      'baseline' => '$prefix-baseline.rgba',
      'source' => '$prefix-source.rgba',
      _ => throw ArgumentError(kind),
    };
  }

  List<int> sidecar(String label, int phase, String kind) =>
      bytes[sidecarPath(label, phase, kind)]!;

  void save() {
    for (final entry in bytes.entries) {
      File(entry.key).writeAsBytesSync(entry.value);
    }
    File(jsonPath('multi')).writeAsStringSync(jsonEncode(multi));
    File(jsonPath('direct')).writeAsStringSync(jsonEncode(direct));
    File(jsonPath('zeroCopy')).writeAsStringSync(jsonEncode(zeroCopy));
  }
}

Future<void> main() async {
  final directory = Directory.systemTemp.createTempSync(
    'liquid-source-strategies-',
  );
  final comparator = File.fromUri(Platform.script).parent.uri
      .resolve('compare_source_strategies.dart')
      .toFilePath();
  try {
    Future<void> check(
      String label,
      bool shouldPass,
      void Function(_Fixture fixture) mutate, {
      String candidate = 'direct',
    }) async {
      final caseDirectory = Directory(
        '${directory.path}/${label.replaceAll(RegExp(r'[^a-z0-9]+'), '_')}',
      )..createSync(recursive: true);
      final fixture = _Fixture(caseDirectory);
      mutate(fixture);
      fixture.save();
      final result = await Process.run(Platform.resolvedExecutable, [
        comparator,
        fixture.jsonPath('multi'),
        fixture.jsonPath(candidate),
      ]);
      final stdoutText = '${result.stdout}';
      final ok = result.exitCode == 0;
      Object? parsed;
      try {
        parsed = jsonDecode(stdoutText);
      } catch (_) {}
      if (ok != shouldPass ||
          parsed is! Map<String, dynamic> ||
          parsed['passed'] != shouldPass) {
        throw StateError(
          '$label: unexpected comparator exit ${result.exitCode}\n'
          'stdout:\n$stdoutText\nstderr:\n${result.stderr}',
        );
      }
      stdout.writeln('$label: ${shouldPass ? 'passed' : 'rejected'}');
    }

    await check(
      'matched multi and direct with relative sidecars',
      true,
      (_) {},
    );

    await check('matched pipelined', true, (f) {
      f.direct['case'] = 'pipelined';
      (f.direct['scene'] as Map)['sourcePolicy'] =
          'capture list prepared during previous composition';
    });
    await check('matched zeroCopy within output tolerance', true, (f) {
      f.sidecar('zeroCopy', 30, 'output')[0] += 1;
      f.sidecar('zeroCopy', 91, 'output')[1] += 1;
    }, candidate: 'zeroCopy');
    await check('reject zeroCopy output MAE above tolerance', false, (f) {
      f.sidecar('zeroCopy', 30, 'output')[0] ^= 0x7f;
    }, candidate: 'zeroCopy');
    await check('reject zeroCopy output RGB p95 above tolerance', false, (f) {
      f.sidecar('zeroCopy', 30, 'output')[0] += 2;
      f.sidecar('zeroCopy', 30, 'output')[1] += 2;
    }, candidate: 'zeroCopy');
    await check('reject zeroCopy output alpha difference', false, (f) {
      f.sidecar('zeroCopy', 30, 'output')[3] += 1;
    }, candidate: 'zeroCopy');
    await check('reject zeroCopy with wrong source policy', false, (f) {
      (f.zeroCopy['scene'] as Map<String, dynamic>)['sourcePolicy'] =
          'crop from retained background';
    }, candidate: 'zeroCopy');
    await check('reject incorrect source policy', false, (f) {
      f.direct['case'] = 'pipelined';
    });
    await check('reject non-completed direct run', false, (f) {
      f.direct['status'] = 'failed';
    });
    await check('reject wrong direct case name', false, (f) {
      f.direct['case'] = 'multi';
    });
    await check('reject mismatched mode', false, (f) {
      f.direct['mode'] = 'gpu';
    });
    await check('reject auto quality', false, (f) {
      f.direct['quality'] = 'auto';
    });
    await check('reject mismatched quality', false, (f) {
      f.direct['quality'] = 'efficient';
    });
    await check('reject mismatched logical width', false, (f) {
      (f.direct['scene'] as Map<String, dynamic>)['width'] = 3;
    });
    await check('reject mismatched logical height', false, (f) {
      (f.direct['scene'] as Map<String, dynamic>)['height'] = 2;
    });
    await check('reject mismatched DPR', false, (f) {
      (f.direct['display'] as Map<String, dynamic>)['dpr'] = 3;
    });
    await check('reject scene field difference', false, (f) {
      (f.direct['scene'] as Map<String, dynamic>)['surfaces'] = 2;
    });
    await check('reject missing sourcePolicy', false, (f) {
      (f.direct['scene'] as Map<String, dynamic>).remove('sourcePolicy');
    });
    await check('reject missing preflights', false, (f) {
      f.direct.remove('preflights');
    });
    await check('reject reordered preflight phases', false, (f) {
      final phases = f.direct['preflights'] as List;
      phases.add(phases.removeAt(0));
    });
    await check('reject failed preflight', false, (f) {
      ((f.direct['preflights'] as List)[0] as Map<String, dynamic>)['passed'] =
          false;
    });
    await check('reject wrong sourcePhase metadata', false, (f) {
      ((f.direct['preflights'] as List)[1]
              as Map<String, dynamic>)['sourcePhase'] =
          30;
    });
    await check('reject stale sourceRevision across phases', false, (f) {
      ((f.direct['preflights'] as List)[1]
              as Map<String, dynamic>)['sourceRevision'] =
          2;
    });
    await check('reject source RGBA mismatch at phase 30', false, (f) {
      f.sidecar('direct', 30, 'source')[0] ^= 1;
    });
    await check('reject no-effect RGBA mismatch at phase 91', false, (f) {
      f.sidecar('direct', 91, 'baseline')[5] ^= 1;
    });
    await check('reject output RGBA mismatch at phase 30', false, (f) {
      f.sidecar('direct', 30, 'output')[3] ^= 1;
    });
    await check('reject output RGBA extent mismatch', false, (f) {
      f.bytes[f.sidecarPath('direct', 30, 'output')]!.removeLast();
    });
    await check('reject source RGBA extent mismatch', false, (f) {
      f.bytes[f.sidecarPath('direct', 91, 'source')]!.removeLast();
    });
    await check('reject missing sidecar even with embedded paths', false, (f) {
      f.bytes.remove(f.sidecarPath('direct', 30, 'baseline'));
    });
    await check('reject stale source across phases', false, (f) {
      f.bytes[f.sidecarPath('direct', 91, 'source')] = [
        ...f.sidecar('direct', 30, 'source'),
      ];
      f.bytes[f.sidecarPath('multi', 91, 'source')] = [
        ...f.sidecar('multi', 30, 'source'),
      ];
    });
    await check('reject mismatched material', false, (f) {
      (f.direct['material'] as Map<String, dynamic>)['blurSigma'] = 4;
    });
  } finally {
    directory.deleteSync(recursive: true);
  }
}
