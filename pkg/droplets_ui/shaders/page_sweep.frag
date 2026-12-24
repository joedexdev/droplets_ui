// Explicit snapshot wave optics; derived from bilalgursen/liquid-glass MIT,
// pinned 54339a38f2c8df4fd52243ece1e813cc4eeeaa86.
// glass-wave-renderer.ts:130-160,170-192,215-268,278-403.
// Adapted from Distortion Waves 0.1.0, libraries.dev/waves.
// MIT License. Copyright (c) 2026 Jakub Antalik.
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
// associated documentation files (the "Software"), to deal in the Software without restriction,
// including without limitation the rights to use, copy, modify, merge, publish, distribute,
// sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in all copies or
// substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
// NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
// NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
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
uniform vec3 uDecor;     // reference mode, backing width/height, 30-32
uniform vec4 uRim;       // clear radius, hair clear radius, rim, softness, 33-36
uniform float uHairW;    // scaled design hairline width, 37
// Scalar/vector uniforms, rather than dynamically indexed uniform arrays,
// for Flutter runtime-effect portability. All stops are already in OKLab.
uniform vec3 uPal0;
uniform vec3 uPal1;
uniform vec3 uPal2;
uniform vec3 uPal3;
uniform vec3 uPal4;
uniform vec3 uPal5;
uniform vec3 uPal6;
uniform vec3 uAhead;
uniform vec3 uBehind;
uniform vec3 uLump0;
uniform vec3 uLump1;
uniform vec3 uLump2;
uniform vec3 uLump3;
uniform vec3 uLump4;
uniform vec3 uLump5;
uniform vec3 uLump6;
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

// glass-wave-renderer.ts:215–268,332–403. Sweep specializes cornerRadius=0.
const float PI = 3.14159265;
vec3 palStop(float i) {
  if (i < .5) return uPal0;
  if (i < 1.5) return uPal1;
  if (i < 2.5) return uPal2;
  if (i < 3.5) return uPal3;
  if (i < 4.5) return uPal4;
  if (i < 5.5) return uPal5;
  return uPal6;
}

vec3 paletteAt(float u) {
  float x = fract(u) * 7.;
  // Float-only indexing is equivalent on [0,7) and avoids an unsupported
  // integer min overload in the SkSL runtime-effect compiler.
  float i = min(floor(x), 6.);
  float m = fract(x);
  return mix(palStop(i), palStop(i > 5.5 ? 0. : i + 1.), m*m*(3.-2.*m));
}

vec3 oklabToSRGB(vec3 c) {
  float l = c.x + .3963377774*c.y + .2158037573*c.z;
  float m = c.x - .1055613458*c.y - .0638541728*c.z;
  float s = c.x - .0894841775*c.y - 1.2914855480*c.z;
  l = l*l*l; m = m*m*m; s = s*s*s;
  vec3 lin = clamp(vec3(
    4.0767416621*l - 3.3077115913*m + .2309699292*s,
    -1.2684380046*l + 2.6097574011*m - .3413193965*s,
    -.0041960863*l - .7034186147*m + 1.7076147010*s
  ),0.,1.);
  return mix(12.92*lin,1.055*pow(lin,vec3(1./2.4))-.055,
      step(vec3(.0031308),lin));
}

// Clockwise, starting at top midpoint. On an exact nearest-edge tie the
// horizontal edge wins, as in the pinned perimeterAt with radius=0.
float perimeterAt(vec2 c, vec2 h, float perimeter) {
  bool side = abs(c.x) > h.x ? true :
      (abs(c.y) > h.y ? false : (h.x-abs(c.x)) < (h.y-abs(c.y)));
  if (side) return c.x >= 0. ? h.x+c.y+h.y : 3.*h.x+3.*h.y-c.y;
  return c.y < 0. ? (c.x >= 0. ? c.x : perimeter+c.x) :
      2.*h.x+2.*h.y-c.x;
}

float lumpAt(float s, float perimeter, vec3 lump) {
  float ds = s - lump.x;
  ds -= perimeter*floor(ds/perimeter+.5);
  float k = ds/max(lump.y,.0001);
  return lump.z*exp(-k*k);
}

float rimThickness(float s, float perimeter) {
  float total = .08;
  total += lumpAt(s, perimeter, uLump0);
  total += lumpAt(s, perimeter, uLump1);
  total += lumpAt(s, perimeter, uLump2);
  total += lumpAt(s, perimeter, uLump3);
  total += lumpAt(s, perimeter, uLump4);
  total += lumpAt(s, perimeter, uLump5);
  total += lumpAt(s, perimeter, uLump6);
  return max(total/1.0498,.04);
}

float gauss(float x) { return exp(-x*x); }
float dither(vec2 p) {
  return fract(52.9829189*fract(dot(p,vec2(.06711056,.00583715))))-.5;
}

vec4 referenceDecoration(vec4 optical, vec2 p, vec2 dims, vec2 q,
    float dist, float g, float t, float turn, float along, float inset,
    float lead, float band) {
  // The reference dither is in mirrored backing-pixel coordinates, bottom
  // up (gl_FragCoord), not design-space or caller logical coordinates.
  vec2 px = p/dims*uDecor.yz;
  px.y = uDecor.z-px.y;
  float noise = dither(px)/255.;
  vec2 c = p-dims*.5;
  float rimA = 0., hairA = 0., shimmer = .5;
  bool nearEdge = uRim.z > 0. &&
      inset < max(14.*2.2*2.9,uHairW*.5+.75);
  if (nearEdge) {
    float perimeter = 2.*(dims.x+dims.y);
    float edge = perimeterAt(c,dims*.5,perimeter);
    float thickness = rimThickness(edge,perimeter);
    float reached = 1.-smoothstep(-lead*.7,lead*.5,dist);
    float kept = smoothstep(-uRim.w,uRim.w,dist+(uFront.z-uRim.x)/g);
    shimmer = .5+.5*sin(t*3.4-edge/perimeter*4.*PI);
    rimA = gauss(inset/(14.*thickness))*reached*kept*uRim.z*
        mix(1.,.7+.3*shimmer,.6);
    float line = 1.-smoothstep(uHairW*.5,uHairW*.5+.75,inset);
    float hairKept = smoothstep(-uRim.w,uRim.w,dist+(uFront.z-uRim.y)/g);
    hairA = line*reached*hairKept*uRim.z*.9*
        mix(.5,1.,smoothstep(.1,1.5,thickness))*mix(1.,.55+.45*shimmer,.6);
  }
  float a = 1.-(1.-band)*(1.-rimA);
  float total = 1.-(1.-a)*(1.-hairA);
  if (total <= .0005) {
    return vec4(clamp(optical.rgb+noise*optical.a,0.,optical.a),optical.a);
  }
  bool ring = uSpace.w > .5;
  float flow = .62+(ring?turn/(2.*PI):along*.2)+t*.13+dist*.0015+
      (ring?0.:.05*sin(q.y*.009+t));
  vec3 lab = paletteAt(flow);
  lab = mix(lab,uAhead,.5*gauss((dist-30.)/50.));
  lab = mix(lab,uBehind,.5*gauss((dist+84.)/72.));
  lab.yz *= 1.22;
  lab = mix(lab,vec3(.99,0.,0.),.7*gauss((dist+8.)/26.));
  float around = dot(c,c)>0.?atan(c.y/dims.y,c.x/dims.x):0.;
  vec3 rimLab = paletteAt(around/(2.*PI)+t*(.12+.25*.6)+inset*.0012);
  rimLab.yz *= 1.1;
  lab = mix(lab,rimLab,rimA/(rimA+band+1e-4));
  vec3 rgb = oklabToSRGB(lab);
  if (hairA>0.) {
    vec3 hair = mix(oklabToSRGB(rimLab),vec3(1.),.95*(.5+.5*shimmer));
    rgb = (rgb*a*(1.-hairA)+hair*hairA)/total;
  }
  noise *= 2.;
  float over = clamp(total+noise,0.,1.);
  return optical*(1.-over)+vec4(clamp(rgb+noise,0.,1.)*over,over);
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
    // With an explicitly transparent legacy band, an unchanged opaque
    // sample is an identity operation over the matching page snapshots.
    // Avoid an unnecessary fractional source-over blend in that case.
    // Require equality on BOTH sides because the old-page cut is drawn
    // independently; differently coloured pages must retain ownership.
    if (uDecor.x <= .5 && uBand.a <= 0. && own < 1. && optical.a >= 1.) {
      vec2 uv = uvAt(p);
      vec4 next = texture(uNewSharp, uv);
      if (all(lessThanEqual(abs(optical-next), vec4(.000001)))) {
        vec4 previous = two ? texture(uOldSharp, uv) : next;
        if (all(lessThanEqual(abs(optical-previous), vec4(.000001)))) {
          own = 0.;
        }
      }
    }
    optical *= own;
  }
  // Preserve the explicit single-tint contract; the reference path uses
  // full-strength spatial band alpha and adds independent decorations.
  float lead = uSpace.w > .5 ? 78. : 130.;
  float tail = uSpace.w > .5 ? 180. : 300.;
  vec2 dims = uSize / uSpace.x;
  float inset = min(min(p.x, dims.x - p.x), min(p.y, dims.y - p.y));
  along = q.x * .0068;
  float lobes = uSpace.w > .5
      ? .5 + .5 * sin(2. * turn + t * 1.4) * cos(turn - t * .7 + 1.2)
      : .5 + .5 * sin(along * 1.3 + t * 1.4) * cos(along * .6 - t * .7 + 1.2);
  float band = 0.;
  bool reference = uDecor.x > .5;
  if (uMotion.y > 0. && dist < lead && (reference || uBand.a > 0.)) {
    if (dist >= 0.) {
      float k = 1. - dist / lead;
      band = k*k*k*(k*(k*6.-15.)+10.);
    } else {
      band = pow(1.-clamp(-dist/(tail*mix(.6,1.3,lobes)),0.,1.),2.3);
    }
    band *= uMotion.y * (uSpace.w > .5 ? .6 : .92) *
        mix(.6,1.,exp(-inset/140.)) * held * (reference ? 1. : uBand.a);
  }
  fragColor = reference
      ? referenceDecoration(optical,p,dims,q,dist,g,t,turn,along,inset,lead,band)
      : optical * (1. - band) + vec4(uBand.rgb * band, band);
}
