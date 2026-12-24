// Explicit snapshot wave optics; derived from bilalgursen/liquid-glass MIT,
// pinned 54339a38f2c8df4fd52243ece1e813cc4eeeaa86.
// glass-wave-renderer.ts:130-160,170-192,278-319,341-355.
// AT_ONCE: separate Gather supplies gravity. No arbitrary-live backdrop.
#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;      // logical viewport, 0-1
uniform vec4 uSpace;     // design scale, flipX, flipY, ring, 2-5
uniform vec4 uFront;     // design origin, radius, spine, 6-9
uniform vec4 uShape;     // tilt, squash, time, swell, 10-13
uniform vec4 uMotion;    // energy, glow, hold, launched, 14-17
uniform vec4 uLens;      // amplitude, lensWidth, aberration, blur, 18-21
uniform vec4 uLook;      // blurAhead, blurBehind, release, twoSources, 22-25
uniform vec4 uBand;      // straight RGB, alpha multiplier, 26-29
uniform sampler2D uOldSharp;
uniform sampler2D uOldNear;
uniform sampler2D uOldFar;
uniform sampler2D uNewSharp;
uniform sampler2D uNewNear;
uniform sampler2D uNewFar;
out vec4 fragColor;

vec2 uvAt(vec2 p) {
  vec2 dims = uSize / uSpace.x;
  vec2 edge = min(vec2(0.5), dims * 0.5);
  vec2 uv = clamp(p, edge, dims - edge) / dims;
  if (uSpace.y > 0.5) uv.x = 1.0 - uv.x;
  if (uSpace.z > 0.5) uv.y = 1.0 - uv.y;
  return uv;
}

vec4 readSide(vec2 p, float tn, float tf, bool oldSide) {
  vec2 uv = uvAt(p);
  vec4 c;
  if (oldSide) {
    c = texture(uOldSharp, uv);
    if (tn > 0.0) c = mix(c, texture(uOldNear, uv), tn);
    if (tf > 0.0) c = mix(c, texture(uOldFar, uv), tf);
  } else {
    c = texture(uNewSharp, uv);
    if (tn > 0.0) c = mix(c, texture(uNewNear, uv), tn);
    if (tf > 0.0) c = mix(c, texture(uNewFar, uv), tf);
  }
  return c;
}

vec4 lensed(vec2 p, vec2 split, float tn, float tf, bool oldSide) {
  if (dot(split, split) < 0.0625) return readSide(p, tn, tf, oldSide);
  vec4 a = readSide(p - split, tn, tf, oldSide);
  vec4 b = readSide(p - split * 0.5, tn, tf, oldSide);
  vec4 c = readSide(p, tn, tf, oldSide);
  vec4 d = readSide(p + split * 0.5, tn, tf, oldSide);
  vec4 e = readSide(p + split, tn, tf, oldSide);
  vec3 rgb = a.rgb * vec3(.571, 0., 0.) +
      b.rgb * vec3(.343, .206, 0.) +
      c.rgb * vec3(.086, .588, .086) +
      d.rgb * vec3(0., .206, .343) +
      e.rgb * vec3(0., 0., .571);
  // Opaque composited pages match upstream. If a caller supplies alpha,
  // keep legal premultiplied values, rather than creating opaque holes.
  return vec4(clamp(rgb, vec3(0.), vec3(c.a)), c.a);
}

void main() {
  vec2 p = FlutterFragCoord().xy;
  if (uSpace.y > 0.5) p.x = uSize.x - p.x;
  if (uSpace.z > 0.5) p.y = uSize.y - p.y;
  p /= uSpace.x;
  vec2 raw = p - uFront.xy;
  float cs = cos(uShape.x), sn = sin(uShape.x);
  vec2 q = vec2(cs * raw.x + sn * raw.y, -sn * raw.x + cs * raw.y);
  float mx = q.x * uShape.y;
  vec2 v = vec2(max(abs(mx) - uFront.w, 0.), q.y);
  float l = max(length(v), .001);
  vec2 grad = vec2(v.x * sign(q.x) * uShape.y, v.y) / l;
  float g = max(length(grad), .001);
  // atan(0,0) is undefined on some GLSL targets. At the origin the
  // direction is zero and the held ring is not displaced.
  float turn = dot(q,q) > 0.0 ? atan(q.y, q.x) : 0.0;
  float along = mx * .0058;
  float t = uShape.z;
  float bend = uSpace.w > .5
      ? .62 * sin(2. * turn + t * 1.1) + .38 * sin(3. * turn - t * 1.5 + 1.7)
      : .62 * sin(along + t * 1.1) + .38 * sin(along * 2.1 - t * 1.5 + 1.7);
  float dist = (l - uFront.z) / g + uShape.w * bend;
  vec2 n = grad / g;
  n = vec2(cs * n.x - sn * n.y, sn * n.x + cs * n.y);
  float held = uMotion.z > 0.0
      ? smoothstep(uMotion.z * .9, uMotion.z * 1.8, length(raw)) : 1.;
  float u = dist / (uLens.y * (dist > 0. ? .85 : 1.5));
  vec2 swollen = n * uMotion.x * uLens.x * exp(-u * u) * held;
  vec2 s = p - swollen;
  vec2 split = swollen * uLens.z;
  float bu = dist / (dist > 0. ? uLook.x : uLook.y);
  float radius = uMotion.x * uLens.w * exp(-bu * bu) * held;
  float tn = smoothstep(0., 7., radius);
  float tf = smoothstep(0., max(uLens.w - 7., .001), radius - 7.);
  float cover = uMotion.w > .5 ? smoothstep(-60., 60., dist) : 1.;
  float own = max(max(smoothstep(.03, .4, length(swollen)),
                      smoothstep(.03, .4, length(split))),
                  smoothstep(0., .6, radius));
  bool two = uLook.w > .5;
  if (two) {
    float kept = uLook.z > 0.
        ? smoothstep(-uLook.z - 40., -uLook.z, dist) : 1.;
    own = max(own, (1. - smoothstep(.9, 1., cover)) * kept);
  }
  vec4 optical = vec4(0.);
  if (own > 0.) {
    if (!two) {
      optical = lensed(s, split, tn, tf, false);
    } else if (cover >= 1.) {
      optical = lensed(s, split, tn, tf, true);
    } else if (cover <= 0.) {
      optical = lensed(s, split, tn, tf, false);
    } else {
      optical = mix(lensed(s, split, tn, tf, false),
                    lensed(s, split, tn, tf, true), cover);
    }
    optical *= own;
  }
  // The upstream band alpha field is retained. The chromatic palette,
  // edge rim/hairline, dither and particles are intentionally separate
  // unimplemented parity gates. This version has one explicit band tint.
  float lead = uSpace.w > .5 ? 78. : 130.;
  float tail = uSpace.w > .5 ? 180. : 300.;
  vec2 dims = uSize / uSpace.x;
  float inset = min(min(p.x, dims.x - p.x), min(p.y, dims.y - p.y));
  along = q.x * .0068;
  float lobes = uSpace.w > .5
      ? .5 + .5 * sin(2. * turn + t * 1.4) * cos(turn - t * .7 + 1.2)
      : .5 + .5 * sin(along * 1.3 + t * 1.4) * cos(along * .6 - t * .7 + 1.2);
  float band = 0.;
  if (uMotion.y > 0. && dist < lead && uBand.a > 0.) {
    if (dist >= 0.) {
      float k = 1. - dist / lead;
      band = k*k*k*(k*(k*6.-15.)+10.);
    } else {
      band = pow(1.-clamp(-dist/(tail*mix(.6,1.3,lobes)),0.,1.),2.3);
    }
    band *= uMotion.y * (uSpace.w > .5 ? .6 : .92) *
        mix(.6,1.,exp(-inset/140.)) * held * uBand.a;
  }
  fragColor = optical * (1. - band) + vec4(uBand.rgb * band, band);
}
