import 'dart:io';

import 'generate_shaders.dart' show restoreUnrotatedEdgeFrost;

/// Derive a bounded multi-shape overlay from the specialized shared edge
/// programs. Run after generate_shaders.dart. The original merged ABI remains
/// independent. No duplicated refraction/frost/lighting formulas.
void main(List<String> args) {
  final common = File('shaders/optics.glsl')
      .readAsStringSync()
      .replaceAll('\r\n', '\n');
  for (final mode in ['clear', 'frost', 'tinted']) {
    var edge = File(
      'pkg/droplets_ui/shaders/surface_edge_${mode == 'clear' ? 'clear_reflection' : mode}.frag',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    if (mode == 'frost') {
      edge = restoreUnrotatedEdgeFrost(edge, common);
    }
    final start = edge.indexOf('float lensDistance(');
    final end = edge.indexOf('// The historical experiment');
    if (start < 0 || end <= start)
      throw StateError('Missing shared edge model');
    var model = edge.substring(start, end);
    String seam(String from, String to) {
      final i = model.indexOf(from);
      if (i < 0 || model.indexOf(from, i + from.length) >= 0) {
        throw StateError('Unexpected cohesion seam: $from');
      }
      return model.replaceRange(i, i + from.length, to);
    }

    model = seam(
      'float lensHeight(',
      '''// Ordered polynomial smooth-min, pinned upstream engine.ts:1020–1038.
// All primitives share one continuous optical field. A circle is a square
// rounded rect with all radii equal to its half extent.
float unionPair(float a, float b, float k) {
  if (k <= 0.0) return min(a,b);
  float h = clamp(0.5 + 0.5 * (b-a)/k, 0.0, 1.0);
  return mix(b,a,h)-k*h*(1.0-h);
}
float shapeDistance(vec2 p, vec4 body, vec4 radii) {
  return lensDistance(p-body.xy, body.zw, radii);
}
float cohesionDistance(vec2 p) {
  float d = shapeDistance(p,uShape0,uRadii0);
  if (uGroup.x > 1.5) d = unionPair(d,shapeDistance(p,uShape1,uRadii1),uGroup.y);
  if (uGroup.x > 2.5) d = unionPair(d,shapeDistance(p,uShape2,uRadii2),uGroup.y);
  if (uGroup.x > 3.5) d = unionPair(d,shapeDistance(p,uShape3,uRadii3),uGroup.y);
  if (uGroup.x > 4.5) d = unionPair(d,shapeDistance(p,uShape4,uRadii4),uGroup.y);
  return d;
}
float lensHeight(''',
    );
    model = seam(
      'float d = lensDistance(local, halfSize, corners);',
      'float d = cohesionDistance(p);',
    );
    model = seam(
      'float dx = lensDistance(local + vec2(e, 0.0), halfSize, corners);',
      'float dx = cohesionDistance(p + vec2(e, 0.0));',
    );
    model = seam(
      'float dy = lensDistance(local + vec2(0.0, e), halfSize, corners);',
      'float dy = cohesionDistance(p + vec2(0.0, e));',
    );
    model = seam(
      '''float aa = max(devicePx, 0.001);
  vec4 base = d >= -aa ? sampleAt(p) : vec4(0.0);
  vec4 result = base;''',
      '''// Approximate fwidth with the physical 2x2 quad (portable SkSL).
  vec2 stepPx = (vec2(1.0)-2.0*mod(floor(p/devicePx),2.0))*devicePx;
  float aa = max(abs(cohesionDistance(p+vec2(stepPx.x,0.0))-d)
      + abs(cohesionDistance(p+vec2(0.0,stepPx.y))-d),0.0001);
  // Same caster as the bounded merged overlay; zero shadow or interior skips
  // the additional shape evaluations. Never copy the source outside the field.
  vec4 outsideCol = vec4(0.0);
  if (uShadow.x > 0.0 && d > -aa) {
    float vertical = smoothstep(-0.1, 0.9, local.y / halfSize.y) * 0.92 + 0.08;
    // Flags: bit 0 starts at the contour, bit 1 supplies full caster bounds.
    float outside = mix(smoothstep(-4.0 * unit, 14.0 * unit, d), 1.0, mod(uShadow.w,2.0));
    float near = 1.0 - smoothstep(-6.0 * unit, uShadow.y,
        cohesionDistance(p - vec2(0.0, uShadow.z)));
    float far = 1.0 - smoothstep(-10.0 * unit, uShadow.y * 1.5,
        cohesionDistance(p - vec2(0.0, uShadow.z * 1.6)));
    float border = min(min(p.x,p.y),min(uOutputSize.x-p.x,uOutputSize.y-p.y));
    float sh = clamp((near+far)*uShadow.x*vertical*outside,0.0,0.85)
        * (uShadow.w >= 2.0 ? 1.0 : smoothstep(0.0,14.0*devicePx,border));
    outsideCol.a = 1.0-pow(1.0-sh,1.0/2.2);
  }
  vec4 result = outsideCol;''',
    );
    model = seam(
      'float band = max(50.4 * unit * 0.35 * bandScale, aa);',
      '''// Unlike an independent body-only field, every bridge refracts along
    // the actual common silhouette and bevel. No nearest-shape switches.
    float band = max(bevel * 0.35 * bandScale, 0.0001);''',
    );
    final fieldCornerStart = model.indexOf('      vec4 fieldCorners =');
    final fieldCornerEnd = model.indexOf(
      '\n    }\n    float edge =',
      fieldCornerStart,
    );
    if (fieldCornerStart < 0 || fieldCornerEnd < 0) {
      throw StateError('Missing cohesion fieldCorners seam');
    }
    model = model.replaceRange(fieldCornerStart, fieldCornerEnd, '');
    model = seam(
      'float ly = local.y / max(30.0 * unit, 0.001);',
      'float ly = local.y / max(max(halfSize.y * 0.85, 30.0 * unit), 0.001);',
    );
    model = seam(
      '''      rimColor = mix(rimColor, bounce * 0.6, left * 0.85);
      glass.rgb += glass.a * rimColor * (rimLine * studio * 0.55 + fresnel * right * 0.02) * light;''',
      '''      float rimDir = studio;
      float front = right;
      float back = left;
      if (uDetail.w > 0.001) {
        float cosine = dot(dir, uDetail.yz);
        float facing = clamp(cosine, 0.0, 1.0);
        float away = clamp(-cosine, 0.0, 1.0);
        float aimed = facing * facing * 1.15 + away * away * 0.55;
        float lean = clamp(uDetail.w, 0.0, 1.0) * 0.72;
        rimDir = mix(studio, aimed, lean);
        front = mix(right, facing, lean);
        back = mix(left, away, lean);
      }
      rimColor = mix(rimColor, bounce * 0.6, back * 0.85);
      glass.rgb += glass.a * rimColor * (rimLine * rimDir * 0.55 + fresnel * front * 0.02) * light;''',
    );
    model = seam(
      'result = d < -aa ? glass : mix(base, glass, 1.0 - smoothstep(-aa, aa, d));',
      'result = d < -aa ? glass : mix(outsideCol, glass, 1.0 - smoothstep(-aa, aa, d));',
    );
    // The clear program supports independently lit and tinted members. Reuse the same
    // Press lights retain their own origins across the joined field.
    final moving = mode == 'clear';
    if (moving) {
      // Keep own-color top lighting mechanically identical to the single body.
      final own = File('pkg/droplets_ui/shaders/surface_edge_tinted.frag')
          .readAsStringSync();
      final topStart = own.indexOf('    if (light > 0.0) {\n      float ny');
      final topEnd = own.indexOf('\n    float up =', topStart);
      if (topStart < 0 || topEnd < 0) {
        throw StateError('Missing own-color top lighting');
      }
      final ownTop = own
          .substring(topStart, topEnd)
          .replaceAll('glass.rgb', 'look.rgb');
      model = seam(
        '    glass = vec4(glass.rgb * (1.0 - tint.a) + tint.rgb * tint.a,',
        '''    bool needMemberDistances = uMemberTint[0].a >= 0.0;
    if (!needMemberDistances) {
      for (int i=0; i<5; i++) {
        if (float(i) >= uGroup.x) break;
        if (uMemberGlow[i].w > 0.0 || uMemberWhite[i].w > 0.0) {
          needMemberDistances = true;
          break;
        }
      }
    }
    float distances[5];
    distances[0] = 0.0;
    distances[1] = 0.0;
    distances[2] = 0.0;
    distances[3] = 0.0;
    distances[4] = 0.0;
    if (needMemberDistances) {
      distances[0] = shapeDistance(p,uShape0,uRadii0);
      if (uGroup.x > 1.5) distances[1] = shapeDistance(p,uShape1,uRadii1);
      if (uGroup.x > 2.5) distances[2] = shapeDistance(p,uShape2,uRadii2);
      if (uGroup.x > 3.5) distances[3] = shapeDistance(p,uShape3,uRadii3);
      if (uGroup.x > 4.5) distances[4] = shapeDistance(p,uShape4,uRadii4);
    }
    if (uMemberTint[0].a >= 0.0) {
      float nearest = distances[0];
      for (int i=1; i<5; i++) {
        if (float(i) < uGroup.x) nearest = min(nearest, distances[i]);
      }
      bool hasPage = false;
      vec4 page = vec4(0.0);
      vec4 looks = vec4(0.0);
      vec4 tints = vec4(0.0);
      float weights = 0.0;
      for (int i=0; i<5; i++) {
        if (float(i) >= uGroup.x) break;
        float weight = 1.0-smoothstep(0.0,max(uGroup.y,0.001),distances[i]-nearest);
        vec4 member = uMemberTint[i];
        vec4 look;
        if (uMemberLook[i].x > 0.5) {
          if (inInterior) {
            look = vec4(member.rgb*member.a,member.a);
          } else {
            if (!hasPage) {
              page = sampleAt(p);
              hasPage = true;
            }
            look = mix(page,vec4(member.rgb*member.a,member.a),1.0-edge*0.2);
          }
$ownTop
        } else {
          look = vec4(glass.rgb*(1.0-member.a)+member.rgb*member.a,
              glass.a+member.a*(1.0-glass.a));
        }
        looks += look * weight;
        tints += member * weight;
        weights += weight;
      }
      glass = looks / max(weights,0.001);
      tint = tints / max(weights,0.001);
      detail.w *= 1.0-tint.a;
    } else {
      glass = vec4(glass.rgb * (1.0 - tint.a) + tint.rgb * tint.a,''',
      );
      model = seam(
        'glass.a * (1.0 - tint.a) + tint.a);',
        'glass.a * (1.0 - tint.a) + tint.a);\n    }',
      );
      const clampColor = '    glass.rgb = clamp(glass.rgb, 0.0, glass.a);';
      model = seam(clampColor, '''    for (int i=0; i<5; i++) {
      if (float(i) >= uGroup.x) break;
      vec4 glow = uMemberGlow[i];
      vec4 white = uMemberWhite[i];
      if (glow.w <= 0.0 && white.w <= 0.0) continue;
      float spill = mix(0.07,1.0,1.0-smoothstep(0.0,max(uGroup.y,0.001),distances[i]-d));
      if (glow.w > 0.0 && glass.a > 0.0) {
        vec2 gd = (local-glow.xy)/max(glow.z,unit);
        float amount = spill*glow.w*exp(-dot(gd,gd));
        float luminance = max(dot(glass.rgb/glass.a,vec3(.2126,.7152,.0722)),.0001);
        glass.rgb *= pow(luminance,-amount/(1.0+amount));
      }
      if (white.w > 0.0) {
        float level = spill*white.w*max(1.0-length(local-white.xy)/max(white.z,.001),0.0);
        glass.rgb = mix(glass.rgb,vec3(glass.a),min(level,1.0));
      }
    }
$clampColor''');
    }
    // Match the pinned popup line on the final smooth union. Distances
    // here are logical pixels, so no design-unit conversion is needed.
    const clampGlass = '    glass.rgb = clamp(glass.rgb, 0.0, glass.a);';
    model = seam(clampGlass, '''    if (uRimWidth > 0.0 && uRim.a > 0.0) {
      float coverage = smoothstep(-uRimWidth-aa, -uRimWidth+aa, d);
      glass.rgb = mix(glass.rgb, uRim.rgb * glass.a, coverage * uRim.a);
    }
$clampGlass''');
    final generated =
        '''// Generated by tool/generate_cohesion_shader.dart. Fixed $mode edge.
#include <flutter/runtime_effect.glsl>
uniform vec2 uOutputSize;
uniform vec4 uSource;
uniform vec4 uFrame;
uniform vec4 uGroup; // count, smoothness, frost sigma, frost quality
uniform vec4 uShape0;
uniform vec4 uRadii0;
uniform vec4 uShape1;
uniform vec4 uRadii1;
uniform vec4 uShape2;
uniform vec4 uRadii2;
uniform vec4 uShape3;
uniform vec4 uRadii3;
uniform vec4 uShape4;
uniform vec4 uRadii4;
uniform vec4 uOptics;
uniform vec4 uTint;
uniform vec4 uLook; // saturation, light, DPR, frost mix
uniform vec4 uShadow;
uniform vec4 uTuning; // bend curve, bend depth, clear center/edge blur
uniform vec4 uDetail; // frost edge multiplier, cursorDir.xy, cursorMix
${moving ? '''uniform vec4 uMemberTint[5];
uniform vec4 uMemberGlow[5];
uniform vec4 uMemberWhite[5];
uniform vec4 uMemberLook[5]; // own-color flag, reserved
''' : ''}uniform vec4 uRim;
uniform float uRimWidth;
uniform sampler2D uInput;
out vec4 fragColor;
vec4 sampleAt(vec2 p) {
  return texture(uInput,clamp(uSource.xy+p/uOutputSize*uSource.zw,vec2(0.0),vec2(1.0)));
}
$model
void main() {
  vec2 halfSize = uFrame.zw;
  float unit = max(halfSize.y/60.0,0.001);
  float bevel = uOptics.w > 0.0 ? uOptics.w : 50.4*unit;
  fragColor = shadeLensProfile(FlutterFragCoord().xy,uFrame.xy,halfSize,vec4(0.0),
      bevel,44.0*unit*uOptics.x,uOptics.y,uOptics.z,uGroup.z,uLook.x,uTint,
      uLook.y,unit,1.0/max(uLook.z,0.001),uTuning.x,uTuning.y,uLook.w,uGroup.w,
      vec4(0.0,0.0,1.0,0.0),vec4(uTuning.zw,uDetail.x,${mode == 'clear' ? '(uMemberTint[0].a >= 0.0 ? 1.0-uTint.a : 0.0)' : '0.0'}),vec4(0.0));
}
''';
    final target = File('pkg/droplets_ui/shaders/cohesion_edge_$mode.frag');
    void emit(File file, String source) {
      if (args.contains('--check')) {
        if (!file.existsSync() ||
            file.readAsStringSync().replaceAll('\r\n', '\n') != source) {
          stderr.writeln('Out of date: ${file.path}');
          exitCode = 1;
        }
      } else {
        file.writeAsStringSync(source);
      }
    }

    emit(target, generated);
    if (mode == 'frost') {
      // Cached shared Gaussian prefilter variant for default frostEdge=1.
      // The float ABI stays byte-for-byte appended; only a second sampler is
      // added. Unsupported frostEdge/frostMix/tint/reflection/press cases keep
      // using cohesion_edge_frost.frag.
      var prefiltered = generated.replaceFirst(
        'uniform sampler2D uInput;',
        'uniform sampler2D uInput;\nuniform sampler2D uBlurred;',
      );
      const sampleAtFunction = '''vec4 sampleAt(vec2 p) {
  return texture(uInput,clamp(uSource.xy+p/uOutputSize*uSource.zw,vec2(0.0),vec2(1.0)));
}
''';
      if (!prefiltered.contains(sampleAtFunction)) {
        throw StateError('Missing cohesion sampleAt seam');
      }
      prefiltered = prefiltered.replaceFirst(
        sampleAtFunction,
        '''$sampleAtFunction
vec4 sampleBlurredAt(vec2 p) {
  return texture(uBlurred,clamp(uSource.xy+p/uOutputSize*uSource.zw,vec2(0.0),vec2(1.0)));
}
''',
      );
      const frostCall = '''        float scaledSigma = sigma * mix(1.0, detail.z, edge > 0.0 ? pow(edge, 1.3) : 0.0);
        vec4 frosted = lensFrost(at + bend, scaledSigma, taps, devicePx);
        glass = frostMix >= 0.9999 ? frosted : mix(sharp, frosted, frostMix);''';
      const prefilteredCall =
          '''        vec4 frosted = sampleBlurredAt(at + bend);
        glass = frostMix >= 0.9999 ? frosted : mix(sharp, frosted, frostMix);''';
      if (!prefiltered.contains(frostCall)) {
        throw StateError('Missing cohesion frost tap seam');
      }
      prefiltered = prefiltered.replaceFirst(frostCall, prefilteredCall);
      final frostStart = prefiltered.indexOf('vec4 lensFrost(');
      final splitStart = prefiltered.indexOf('vec4 lensSplit(', frostStart);
      if (frostStart < 0 || splitStart <= frostStart) {
        throw StateError('Missing cohesion lensFrost seam');
      }
      prefiltered = prefiltered.replaceRange(frostStart, splitStart, '');
      prefiltered = prefiltered.replaceFirst(
        '// Generated by tool/generate_cohesion_shader.dart. Fixed frost edge.',
        '// Generated by tool/generate_cohesion_shader.dart. Fixed frost edge, cached prefiltered frost.',
      );
      emit(
        File('pkg/droplets_ui/shaders/cohesion_edge_frost_prefiltered.frag'),
        prefiltered,
      );
    }
  }
}
