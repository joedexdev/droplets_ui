// Hybrid tab track, derived from glass-lens.tsx and engine.ts (MIT),
// bilalgursen/liquid-glass at 64e81488. Logical px, premultiplied label image.
// The moving pill, refraction, landing light and exterior shadow share one draw.
#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform vec2 uCenter;
uniform vec2 uHalf;
uniform vec4 uMotion; // unit, clear amount, logical device pixel, track radius
uniform vec3 uTrack;
uniform vec3 uSurface;
uniform vec4 uPill;
uniform vec2 uGlow; // radius, amount
uniform vec2 uRoom; // canvas padding above and below the track
uniform sampler2D uLabels;
out vec4 fragColor;

float rounded(vec2 p, vec2 extent, float radius) {
  vec2 q = abs(p) - extent + radius;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}
float body(vec2 p) {
  return rounded(p, uHalf, min(uHalf.x, uHalf.y));
}
float heightAt(float d, float bevel) {
  float t = pow(clamp(-d / bevel, 0.0, 1.0), 1.0 / 1.4);
  return sqrt(max(0.0, t * (2.0 - t)));
}
vec3 readTrack(vec2 p) {
  vec2 at = uCenter + p;
  vec2 extent = uSize * 0.5;
  float d = rounded(at - extent, extent, min(uMotion.w, min(extent.x, extent.y)));
  float aa = uMotion.z * 0.5;
  vec3 base = mix(uTrack, uSurface, smoothstep(-aa, aa, d));
  // Paint the clearing highlight UNDER the ink. A tint on top of the
  // combined image would darken the letters as well as the track.
  float pill = (1.0 - uMotion.y) * (1.0 - smoothstep(-aa, aa, body(p)));
  base = mix(base, uPill.rgb, pill * uPill.a);
  vec2 uv = at / uSize;
  vec4 ink = texture(uLabels, clamp(uv, vec2(0.0), vec2(1.0)));
  if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return base;
  return ink.rgb + (1.0 - ink.a) * base;
}
vec3 sampleTrack(vec2 p, float r) {
  if (r <= 0.0) return readTrack(p);
  return 0.25 * (readTrack(p + vec2(-r, -r)) + readTrack(p + vec2(r, -r))
               + readTrack(p + vec2(-r, r)) + readTrack(p + vec2(r, r)));
}

void main() {
  vec2 xy = FlutterFragCoord().xy;
  vec2 p = xy - uCenter;
  float unit = uMotion.x;
  float pc = uMotion.y;
  float px = uMotion.z;
  float d = body(p);
  float ny = p.y / uHalf.y;
  float shadow = 0.0;
  if (d > -px && pc > 0.0) {
    // The reference uses two offset distance fields, not a Gaussian filter.
    float soft = 30.6 * unit * mix(0.6, 1.0, pc);
    float off = 19.8 * unit * mix(0.5, 1.0, pc);
    float a = 1.0 - smoothstep(-6.0 * unit, soft, body(p - vec2(0.0, off)));
    float b = 1.0 - smoothstep(-10.0 * unit, soft * 1.5, body(p - vec2(0.0, off * 1.6)));
    float fade = 0.08 + 0.92 * smoothstep(-0.1, 0.9, ny);
    float border = min(min(xy.x + 16.0, uSize.x + 16.0 - xy.x),
                       min(xy.y + uRoom.x, uSize.y + uRoom.y - xy.y));
    float shade = (a + b) * 0.12 * pc * mix(0.55, 1.0, pc) * fade
                * smoothstep(-4.0 * unit, 14.0 * unit, d)
                * smoothstep(0.0, 14.0 * px, border);
    shadow = 1.0 - pow(1.0 - clamp(shade, 0.0, 0.85), 1.0 / 2.2);
  }
  vec4 outside = vec4(0.0, 0.0, 0.0, shadow);
  vec4 result = outside;
  if (d < px) {
    float bevel = mix(33.6, 55.8, pc) * unit;
    float e = 1.25 * unit;
    float dx = body(p + vec2(e, 0.0));
    float dy = body(p + vec2(0.0, e));
    vec2 dir = normalize(vec2(dx - d, dy - d) + vec2(1e-6));
    float h = heightAt(d, bevel);
    float edge = 1.0 - smoothstep(0.0, bevel * 0.35, -d);
    float bendAmount = mix(6.0, 37.0, pc) * 0.9 * mix(0.06, 1.0, pc);
    vec2 bend = -dir * unit * bendAmount * pow(edge, 1.6);
    vec2 at = p / (1.0 + 0.12 * pc * h);
    // Preserve the shared explicit renderer's four-tap footprint for positive
    // LOD. The tab design unit is the unswollen height divided by 80.
    float lod = mix(0.35, 2.2, pow(edge, 1.3)) * pc + log2(max(unit / px / 2.27, 0.001));
    float r = lod > 0.01 ? 0.5 * px * (exp2(lod) - 1.0) : 0.0;
    vec3 glass = sampleTrack(at + bend, r);
    if (edge > 0.0 && pc > 0.0) {
      vec2 split = bend * (0.12 * 0.35 * pc);
      glass.r = sampleTrack(at + bend + split, r).r;
      glass.b = sampleTrack(at + bend - split, r).b;
    }

    float top = ((1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - p.x / uHalf.x * 0.12) * 0.18 + 0.02) * pc;
    float up = max(-dir.y, 0.0);
    float down = max(dir.y, 0.0);
    float left = max(-dir.x, 0.0);
    float right = max(dir.x, 0.0);
    float k = 1.0 - smoothstep(-0.19 * bevel, -0.024 * bevel, d)
                     * (up + 0.6 * left + 0.3 * right + 0.15 * down) * 0.22 * pc;
    k *= 1.0 - smoothstep(-0.73 * bevel, -0.13 * bevel, d) * left * 0.2 * pc;
    float ring = (d + 0.45 * bevel) / (0.26 * bevel);
    k *= 1.0 - exp(-ring * ring) * (0.9 * right + 0.5 * up + 0.4 * left + 0.3 * down) * 0.15 * pc;
    glass *= pow(max(vec3(0.0), k * (1.0 - top * vec3(1.0, 1.0, 0.72))), vec3(1.0 / 2.2));
    vec2 grad = vec2(heightAt(dx, bevel) - h, heightAt(dy, bevel) - h) * (42.0 / 1.25);
    float fresnel = pow(1.0 - inversesqrt(1.0 + dot(grad, grad)), 6.0);
    float rim = max(px * 1.1, unit);
    float line = 1.0 - smoothstep(0.0, rim * 1.6, abs(d + rim * 1.8));
    float ly = p.y / (30.0 * unit);
    float studio = right * right * exp(-ly * ly) * 0.9 + 0.2 * down * down + 0.55 * left * left;
    glass += (1.0 - 0.34 * left) * (line * studio * 0.55 + fresnel * right * 0.02) * pc;

    if (uGlow.y > 0.0) {
      vec2 delta = p / max(uGlow.x, 0.001);
      float glow = uGlow.y * exp(-dot(delta, delta));
      float luma = max(dot(glass, vec3(0.2126, 0.7152, 0.0722)), 0.0001);
      glass *= pow(luma, -glow / (1.0 + glow));
    }
    glass += vec3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, 1.0 - h) * down * 0.08 * pc;
    result = mix(outside, vec4(clamp(glass, 0.0, 1.0), 1.0), 1.0 - smoothstep(-px, px, d));
  }
  fragColor = result;
}
