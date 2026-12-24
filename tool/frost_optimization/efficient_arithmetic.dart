// Opt-in source experiment. Keep the pinned float32 factors separate to
// preserve (sigma * radius) * direction and sequential weight accumulation.
// The independent arithmetic_screen.py defines the host float32 model and
// can verify these literals. No host transcendental calculation is needed
// when regenerating shader sources.
const _factors = <(String, String, String, String)>[
  ('0.360843897', '0.000814751664', '0.999999642', '0.936969876'),
  ('0.625000000', '-0.676091075', '-0.736818075', '0.822577536'),
  ('0.806871533', '0.996241927', '0.0866138861', '0.722151101'),
  ('0.954703212', '-0.793104470', '0.609085619', '0.633985579'),
  ('1.08253169', '0.173379242', '-0.984855115', '0.556583881'),
  ('1.19678390', '0.537415504', '0.843317628', '0.488631874'),
  ('1.30104125', '-0.965926528', '-0.258816421', '0.428976059'),
  ('1.39754248', '0.887072623', '-0.461629838', '0.376603454'),
  ('1.48779750', '-0.342273414', '0.939600408', '0.330624908'),
  ('1.57288218', '-0.382309049', '-0.924034536', '0.290259719'),
  ('1.65359449', '0.906079054', '0.423108399', '0.254822671'),
  ('1.73054671', '-0.953920186', '0.300060511', '0.223711953'),
  ('1.80421948', '0.500701547', '-0.865619957', '0.196399584'),
  ('1.87500000', '0.215517864', '0.976499915', '0.172421619'),
  ('1.94320393', '-0.818532288', '-0.574460506', '0.151371107'),
  ('2.00909400', '0.991602778', '-0.129321158', '0.132890567'),
  ('2.07289052', '-0.643821955', '0.765175343', '0.116666310'),
  ('2.13478136', '-0.0421340987', '-0.999111950', '0.102422819'),
  ('2.19492769', '0.705958724', '0.708253026', '0.0899183005'),
  ('2.25346947', '-0.998969972', '-0.0453756154', '0.0789403915'),
  ('2.31052852', '0.767260253', '-0.641335845', '0.0693027303'),
  ('2.36621165', '-0.132537842', '0.991177917', '0.0608417653'),
  ('2.42061472', '-0.571801662', '-0.820391893', '0.0534137152'),
  ('2.47382140', '0.975795507', '0.218685105', '0.0468925610'),
];
const _orderedTotal = '7.33737993';

const _signature =
    'vec4 lensFrost(vec2 p, float sigma, float taps, float devicePx, float phase) {\n';
const _marker = '  // Opt-in efficient frost: separate float32 factors.\n';

String _insertion({bool live = false}) {
  final sampler = live ? 'sampleAt(liveMap, at)' : 'sampleAt(at)';
  final output = StringBuffer(_marker)
    ..writeln('  if (taps == 12.0 && phase == 0.37) {')
    ..writeln('    vec4 result = vec4(0.0);');
  for (final (r, c, s, w) in _factors) {
    output
      ..writeln('    {')
      ..writeln('      vec2 at = p + (sigma * $r) * vec2($c, $s);')
      ..writeln('      vec4 color = $sampler;')
      ..writeln('      result += color * $w;')
      ..writeln('    }');
  }
  output
    ..writeln('    return result / $_orderedTotal;')
    ..writeln('  }');
  return output.toString();
}

/// Only the exact rotated kernel can accept this insertion. Fail closed if
/// the original arithmetic or caller selection changes.
String insertEfficientFrostArithmetic(String source) {
  const fallback = '''  vec4 result = vec4(0.0);
  float total = 0.0;
  float lod = max(log2(sigma * 0.8 / devicePx) - 0.5, 0.0);
  // Keep the historical quality values: 12=efficient,24=balanced,32=reference.
  // Efficient: 24 direct samples. Balanced: 24 paired rotated samples (48 reads).
  // Reference: 32 four-sample mip-footprint approximations (up to 128 reads).
  float count = taps >= 32.0 ? 32.0 : 24.0;
  float wide = (taps >= 24.0 && taps < 32.0 && lod > 0.01)
      ? (exp2(lod) - 1.0) * devicePx * 0.5
      : 0.0;
  for (int i = 0; i < 32; i++) {
    if (float(i) < count) {
      float f = float(i) + 0.5;
      float r = sqrt(f / count) * 2.5;
      float a = f * 2.39996323 + phase;
      float w = exp(-0.5 * r * r);
      float ca = cos(a);
      float sa = sin(a);
      vec2 at = p + sigma * r * vec2(ca, sa);
      vec4 color;
      if (taps >= 32.0) {
        color = lensSample(at, lod, devicePx);
      } else if (wide > 0.0) {
        vec2 offset = wide * vec2(-sa, ca);
        color = (sampleAt(at + offset) + sampleAt(at - offset)) * 0.5;
      } else {
        color = sampleAt(at);
      }
      result += color * w;
      total += w;
    }
  }
  return result / max(total, 0.0001);
}
''';
  if (_factors.length != 24 ||
      (_signature + fallback).allMatches(source).length != 1 ||
      !source.contains('taps < 24.0 ? 0.37 : 0.0') ||
      source.contains(_marker)) {
    throw StateError('Unexpected efficient frost arithmetic generation seam');
  }
  return source.replaceFirst(_signature, _signature + _insertion());
}

/// Cohesion must restore its exact legacy kernel before reverting the
/// rotation guard. A damaged or stale experiment must fail, not be ignored.
String stripEfficientFrostArithmetic(String source, {bool live = false}) {
  if (!source.contains(_marker)) return source;
  final insertion = _insertion(live: live);
  if (_marker.allMatches(source).length != 1 ||
      insertion.allMatches(source).length != 1) {
    throw StateError('Unexpected efficient frost arithmetic insertion');
  }
  return source.replaceFirst(insertion, '');
}

