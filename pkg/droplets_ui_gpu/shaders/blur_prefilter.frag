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

vec3 encodePower(vec3 c, float e) {
  return vec3(
    c.r > 0.0 ? pow(c.r, e) : 0.0,
    c.g > 0.0 ? pow(c.g, e) : 0.0,
    c.b > 0.0 ? pow(c.b, e) : 0.0
  );
}

void main() {
  vec2 baseUv = params.uvTransform.xy + vUv * params.uvTransform.zw;
  int count = int(params.meta.x + 0.5);
  float gamma = params.meta.y;
  bool encode = gamma > 0.0 && abs(gamma - 1.0) > 0.001;
  vec4 total = vec4(0.0);
  if (encode) {
    for (int i = 0; i < 50; i++) {
      if (i >= count) break;
      vec2 uv = clamp(baseUv + params.sampleData[i].xy, params.uvClamp.xy, params.uvClamp.zw);
      vec4 c = textureLod(uTex, uv, 0.0);
      vec3 straight = c.a > 0.00001 ? clamp(c.rgb / c.a, 0.0, 1.0) : vec3(0.0);
      total += params.sampleData[i].z * vec4(encodePower(straight, gamma) * c.a, c.a);
    }
  } else {
    for (int i = 0; i < 50; i++) {
      if (i >= count) break;
      vec2 uv = clamp(baseUv + params.sampleData[i].xy, params.uvClamp.xy, params.uvClamp.zw);
      total += params.sampleData[i].z * textureLod(uTex, uv, 0.0);
    }
  }
  fragColor = total;
}
