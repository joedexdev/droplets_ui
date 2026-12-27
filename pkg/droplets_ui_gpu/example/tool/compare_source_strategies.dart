import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

Never _invalid(String message) => throw StateError(message);

Map<String, dynamic> _object(Object? value, String name) {
  if (value is! Map<String, dynamic>) _invalid('Missing or invalid $name');
  return value;
}

List<Object?> _list(Object? value, String name) {
  if (value is! List) _invalid('Missing or invalid $name');
  return List<Object?>.from(value);
}

String _nonEmptyString(Object? value, String name) {
  if (value is! String || value.isEmpty) {
    _invalid('Missing or invalid $name');
  }
  return value;
}

int _intAtLeast(Object? value, int minimum, String name) {
  if (value is! int || value < minimum) _invalid('Missing or invalid $name');
  return value;
}

int _positiveInt(Object? value, String name) => _intAtLeast(value, 1, name);

num _positiveNumber(Object? value, String name) {
  if (value is! num || !value.isFinite || value <= 0) {
    _invalid('Missing or invalid $name');
  }
  return value;
}

bool _jsonEqual(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_jsonEqual(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_jsonEqual(a[key], b[key])) return false;
    }
    return true;
  }
  return a == b;
}

bool _bytesEqual(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

({bool identical, double rgbMae, int rgbP95, int alphaMax}) _compareOutput(
  Uint8List control,
  Uint8List candidate,
) {
  final histogram = List<int>.filled(256, 0);
  var sum = 0;
  var samples = 0;
  var alphaMax = 0;
  for (var i = 0; i < control.length; i += 4) {
    for (var c = 0; c < 3; c++) {
      final delta = (control[i + c] - candidate[i + c]).abs();
      sum += delta;
      histogram[delta]++;
      samples++;
    }
    final alphaDelta = (control[i + 3] - candidate[i + 3]).abs();
    if (alphaDelta > alphaMax) alphaMax = alphaDelta;
  }
  var p95 = 0;
  var seen = 0;
  for (; p95 < histogram.length; p95++) {
    seen += histogram[p95];
    if (seen >= samples * .95) break;
  }
  return (
    identical: _bytesEqual(control, candidate),
    rgbMae: samples == 0 ? 0 : sum / samples,
    rgbP95: p95,
    alphaMax: alphaMax,
  );
}

const _policies = {
  'multi': 'matched committed capture',
  'direct': 'crop from retained background',
  'pipelined': 'capture list prepared during previous composition',
  'zeroCopy': 'retained backing with viewport clamp',
};

typedef _Report = ({
  String label,
  String mode,
  String quality,
  num dpr,
  Map<String, dynamic> scene,
  Map<String, dynamic> material,
  int width,
  int height,
});

Future<_Report> _load(String path, {bool control = false}) async {
  final report = _object(jsonDecode(await File(path).readAsString()), 'report');
  final label = _nonEmptyString(report['case'], 'case');
  if (!_policies.containsKey(label) || control != (label == 'multi')) {
    _invalid('Unexpected source strategy $label');
  }
  final mode = _nonEmptyString(report['mode'], 'mode');
  final quality = _nonEmptyString(report['quality'], 'quality');
  if (report['status'] != 'completed' ||
      report['profile'] != true ||
      !const {'baseline', 'explicit', 'gpu', 'atlas'}.contains(mode) ||
      !const {'efficient', 'balanced', 'high', 'reference'}.contains(quality)) {
    _invalid('Expected completed fixed-quality Profile run for $label');
  }
  final scene = _object(report['scene'], 'scene');
  final policy = scene.remove('sourcePolicy');
  if (policy != _policies[label] ||
      scene['scrolling'] != true ||
      scene['widgetDiagnostic'] != false) {
    _invalid('Unexpected scene or source policy for $label');
  }
  final dpr = _positiveNumber(
    _object(report['display'], 'display')['dpr'],
    'dpr',
  );
  final width = _positiveNumber(scene['width'], 'width') * dpr;
  final height = _positiveNumber(scene['height'], 'height') * dpr;
  final entries = _list(report['preflights'], 'preflights');
  if (entries.length != 2) _invalid('Expected two preflights');
  var revision = 0;
  for (final (index, phase) in const [30, 91].indexed) {
    final e = _object(entries[index], 'phase $phase');
    if (e['passed'] != true ||
        e['phase'] != phase ||
        e['sourcePhase'] != phase) {
      _invalid('Invalid $label preflight for phase $phase');
    }
    revision = _intAtLeast(e['sourceRevision'], revision + 1, 'sourceRevision');
    if (_positiveInt(e['width'], 'width') != width ||
        _positiveInt(e['height'], 'height') != height ||
        _positiveInt(e['sourceWidth'], 'sourceWidth') != width ||
        _positiveInt(e['sourceHeight'], 'sourceHeight') != height) {
      _invalid('Unexpected physical extent for $label at phase $phase');
    }
  }
  return (
    label: label,
    mode: mode,
    quality: quality,
    dpr: dpr,
    material: _object(report['material'], 'material'),
    scene: scene,
    width: width.toInt(),
    height: height.toInt(),
  );
}

Future<void> main(List<String> args) async {
  try {
    if (args.length != 2) {
      throw ArgumentError(
        'Expected multi.json and either direct.json or pipelined.json',
      );
    }
    final a = await _load(args.first, control: true);
    final b = await _load(args.last);
    if (a.mode != b.mode ||
        a.quality != b.quality ||
        a.dpr != b.dpr ||
        !_jsonEqual(a.material, b.material) ||
        !_jsonEqual(a.scene, b.scene)) {
      _invalid('Incompatible source strategy reports');
    }
    final phases = <Map<String, Object>>[];
    Uint8List? previousSource;
    final tolerance = b.label == 'zeroCopy';
    for (final phase in const [30, 91]) {
      // Only trust files next to the supplied JSON, even after relocation.
      final prefix = phase == 30 ? '.preflight' : '.preflight-$phase';
      Uint8List? controlOutput;
      Uint8List? candidateOutput;
      for (final suffix in ['-source', '-baseline', '']) {
        final name = '$prefix$suffix.rgba';
        final control = await File('${args.first}$name').readAsBytes();
        final candidate = await File('${args.last}$name').readAsBytes();
        if (control.length != a.width * a.height * 4 ||
            candidate.length != control.length) {
          _invalid('Invalid or different $name for ${b.label}');
        }
        if (suffix.isEmpty) {
          controlOutput = control;
          candidateOutput = candidate;
          if (!tolerance && !_bytesEqual(control, candidate)) {
            _invalid('Invalid or different $name for ${b.label}');
          }
          continue;
        }
        if (!_bytesEqual(control, candidate)) {
          _invalid('Invalid or different $name for ${b.label}');
        }
        if (suffix == '-source') {
          if (previousSource != null && _bytesEqual(previousSource, control)) {
            _invalid('Stale source across sampled phases');
          }
          previousSource = control;
        }
      }
      final metrics = _compareOutput(controlOutput!, candidateOutput!);
      final outputPassed = tolerance
          ? metrics.rgbMae <= 1.0 &&
                metrics.rgbP95 <= 1 &&
                metrics.alphaMax == 0
          : metrics.identical;
      phases.add({
        'phase': phase,
        'width': a.width,
        'height': a.height,
        'sourceIdentical': true,
        'noEffectIdentical': true,
        'outputIdentical': metrics.identical,
        'outputRgbMae': metrics.rgbMae,
        'outputRgbP95': metrics.rgbP95,
        'outputAlphaMax': metrics.alphaMax,
        'sourceFresh': true,
        'passed': outputPassed,
      });
    }
    final passed = phases.every((phase) => phase['passed'] == true);
    stdout.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'cases': [a.label, b.label],
        'mode': a.mode,
        'quality': a.quality,
        'dpr': a.dpr,
        'phases': phases,
        'passed': passed,
        'note':
            'Byte equality and freshness cover only the two sampled phases.',
      }),
    );
    if (!passed) exitCode = 1;
  } catch (error) {
    stdout.writeln(jsonEncode({'passed': false, 'error': '$error'}));
    exitCode = 1;
  }
}
