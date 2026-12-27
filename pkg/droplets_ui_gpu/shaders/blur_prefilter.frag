#version 450

layout(location = 0) in vec2 vUv;
layout(location = 0) out vec4 fragColor;

uniform BlurParams {
  vec4 sampleData[50];
  vec4 uvTransform;
  vec4 uvClamp;
  vec4 meta;
} params;

uniform sampler2D uTex;

void main() {
  vec2 baseUv = params.uvTransform.xy + vUv * params.uvTransform.zw;
  int count = int(params.meta.x + 0.5);
  vec4 total = vec4(0.0);
  for (int i = 0; i < 50; i++) {
    if (i >= count) break;
    vec2 uv = clamp(baseUv + params.sampleData[i].xy, params.uvClamp.xy, params.uvClamp.zw);
    total += params.sampleData[i].z * textureLod(uTex, uv, 0.0);
  }
  fragColor = total;
}
