// Sweep prefilter: pinned Distortion Waves 0.1.0 renderer.ts:51–79,633–667.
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
#include <flutter/runtime_effect.glsl>

uniform vec4 uSizes; // output width/height, input width/height
uniform vec4 uParams; // mode (0 mip, 1 copy, 2 Gaussian), LOD mix, sigma, axis (0 X, 1 Y)
uniform sampler2D uLow;
uniform sampler2D uHigh;
out vec4 fragColor;

// Deterministic area-box reduction: exactly 2x2 on even dimensions.
// GL generateMipmap leaves its filtering algorithm implementation-dependent.
// For odd dimensions this gives every input texel its actual area weight,
// rather than silently dropping a trailing row/column.
// floor-halving ensures at most three texels overlap on each axis.
vec4 reduceMip(vec2 pixel) {
  vec2 lo = pixel * uSizes.zw / uSizes.xy;
  vec2 hi = (pixel + 1.) * uSizes.zw / uSizes.xy;
  vec2 first = floor(lo);
  vec4 sum = vec4(0.);
  float weight = 0.;
  for (int y = 0; y < 3; y++) {
    for (int x = 0; x < 3; x++) {
      vec2 i = first + vec2(float(x), float(y));
      vec2 span = max(min(hi, i + 1.) - max(lo, i), vec2(0.));
      float w = span.x * span.y;
      if (w <= 0.) continue;
      vec2 uv = (clamp(i, vec2(0.), uSizes.zw - 1.) + .5) / uSizes.zw;
      sum += texture(uLow, uv) * w;
      weight += w;
    }
  }
  return sum / max(weight, .000001);
}

// COPY_FRAG: explicit two adjacent levels and trilinear interpolation.
// Samplers in this pass are bilinear, with clamp-to-edge.
vec4 copyMip(vec2 uv) {
  vec4 a = texture(uLow, uv);
  if (uParams.y <= 0.) return a;
  return mix(a, texture(uHigh, uv), uParams.y);
}

// BLUR_FRAG: normalized discrete Gaussian, same truncation, symmetric pair
// accumulation, and sigma floor as the pinned WebGL source.
vec4 gaussian(vec2 uv) {
  float sigma = max(uParams.z, .01);
  float radius = ceil(sigma * 3.);
  float invTwoSigmaSq = -0.5 / (sigma * sigma);
  vec2 stepUv = (uParams.w < .5 ? vec2(1., 0.) : vec2(0., 1.)) / uSizes.xy;
  vec2 edge = .5 / uSizes.xy;
  vec4 acc = texture(uLow, clamp(uv, edge, 1. - edge));
  float wsum = 1.;
  for (int tap = 1; tap <= 48; tap++) {
    float i = float(tap);
    if (i > radius) break;
    float w = exp(i * i * invTwoSigmaSq);
    vec2 delta = stepUv * i;
    acc += (texture(uLow, clamp(uv + delta, edge, 1. - edge)) +
            texture(uLow, clamp(uv - delta, edge, 1. - edge))) * w;
    wsum += 2. * w;
  }
  return acc / wsum;
}

void main() {
  vec2 pixel = floor(FlutterFragCoord().xy);
  vec2 uv = (pixel + .5) / uSizes.xy;
  if (uParams.x < .5) {
    fragColor = reduceMip(pixel);
  } else if (uParams.x < 1.5) {
    fragColor = copyMip(uv);
  } else {
    fragColor = gaussian(uv);
  }
}
