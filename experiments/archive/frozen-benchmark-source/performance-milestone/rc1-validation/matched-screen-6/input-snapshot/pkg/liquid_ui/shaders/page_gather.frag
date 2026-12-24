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

// Same 16 sample centers as the upstream golden-angle spiral. Runtime
// effects have no caller-owned mip chain; direct bilinear taps are a
// bounded approximation of upstream textureLod, not mip parity.
vec4 soft(vec2 p, float r) {
  if (r < 0.4) return page(p);
  vec4 acc = page(p);
  for (int i = 1; i < 16; i++) {
    float fi = float(i);
    float a = fi * 2.39996;
    acc += page(p + vec2(cos(a), sin(a)) * sqrt(fi / 16.0) * r);
  }
  return acc / 16.0;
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
