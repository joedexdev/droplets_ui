// Explicit snapshot Gather field, derived from bilalgursen/liquid-glass
// glass-gather.ts:118-186, pinned 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 (MIT).
// No automatic live backdrop, arbitrary page capture, or custom mip chain.
#include <flutter/runtime_effect.glsl>

uniform vec2 uViewport;  // logical output size, 0..1
uniform vec4 uSource;    // normalized full-viewport source region, 2..5
uniform vec4 uCropUv;    // normalized crop min/max texel centers, 6..9
uniform vec2 uOrigin;    // logical output point, 10..11
uniform vec4 uField;     // span, reach, scale, crest width, 12..15
uniform vec4 uFrame;     // gather, haze, front, ring, 16..19
uniform float uHaze;     // base haze radius, 20
uniform vec4 uKeep;      // center and half size, 21..24
uniform float uKeepR;    // circular corner radius, 25
uniform sampler2D uPage;
out vec4 fragColor;

vec4 page(vec2 p) {
  vec2 uv = uSource.xy + p / uViewport * uSource.zw;
  return texture(uPage, clamp(uv, uCropUv.xy, uCropUv.zw));
}

// Same 16 sample centers as the upstream golden-angle spiral, precomputed to
// avoid 45 transcendental evaluations per fragment.
vec4 soft(vec2 p, float r) {
  if (r < 0.4) return page(p);
  vec4 acc = page(p);
  acc += page(p + vec2(-0.18434406,  0.16887059) * r);
  acc += page(p + vec2( 0.03099242, -0.35219238) * r);
  acc += page(p + vec2( 0.25836073,  0.34749062) * r);
  acc += page(p + vec2(-0.49451361, -0.07386670) * r);
  acc += page(p + vec2( 0.47122575, -0.30074290) * r);
  acc += page(p + vec2(-0.14568265,  0.59479119) * r);
  acc += page(p + vec2(-0.35190814, -0.56005416) * r);
  acc += page(p + vec2( 0.70371170,  0.06920867) * r);
  acc += page(p + vec2(-0.62908926,  0.40834630) * r);
  acc += page(p + vec2( 0.14229224, -0.77765861) * r);
  acc += page(p + vec2( 0.49100991,  0.66813866) * r);
  acc += page(p + vec2(-0.86557128, -0.02804190) * r);
  acc += page(p + vec2( 0.72041145, -0.54176318) * r);
  acc += page(p + vec2(-0.08823577,  0.93124349) * r);
  acc += page(p + vec2(-0.65947260, -0.70894000) * r);
  return acc * 0.0625;
}

void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 d = px - uOrigin;
  float dist = length(d);
  vec2 dir = dist > 0.001 ? d / dist : vec2(0.0);
  float within = 1.0 - smoothstep(0.6 * uField.y, uField.y, dist);

  float near = exp(-dist / (0.45 * uField.x));
  vec2 move = d * uFrame.x * 0.16 * near;
  float blur = uFrame.y * uHaze * uField.z * near * near *
      smoothstep(48.0, 48.0 + 0.22 * uField.x, dist);

  float u = (dist - uFrame.z) / uField.w;
  float crest = exp(-u * u);
  float troughU = (u + 2.6) / 1.4;
  float trough = exp(-troughU * troughU);
  move -= dir * (crest * 22.0 - trough * 8.0) * uFrame.w * uField.z;
  float wakeU = (u * 0.5 + 0.2) / 0.9;
  blur += 14.0 * uField.z * uFrame.w * exp(-wakeU * wakeU);
  move *= within;
  blur *= within;

  float shown = smoothstep(0.2, 1.2, length(move) + blur);
  if (uKeep.z > 0.0) {
    vec2 q = abs(px - uKeep.xy) - uKeep.zw + uKeepR;
    shown *= smoothstep(-0.5, 0.5,
        length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - uKeepR);
  }
  if (shown <= 0.0) {
    fragColor = vec4(0.0);
  } else {
    vec2 sp = px + move;
    vec4 col = soft(sp, blur);
    float split = crest * uFrame.w * 2.0 * uField.z * within;
    if (split > 0.3) {
      col.r = page(sp + dir * split).r;
      col.b = page(sp - dir * split).b;
    }
    // The original canvas fills an opaque page before snapshotting it.
    // Flutter explicit sources may be translucent: retain their alpha and
    // constrain the split channels to valid premultiplied RGB.
    col.rgb = clamp(col.rgb, vec3(0.0), vec3(col.a));
    fragColor = col * shown;
  }
}
