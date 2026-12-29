#version 460 core
#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform float uGamma;
uniform sampler2D uSource;
out vec4 fragColor;
void main() {
  vec4 c = texture(uSource, FlutterFragCoord().xy / uSize);
  vec3 straight = c.a > 0.00001 ? clamp(c.rgb / c.a, 0.0, 1.0) : vec3(0.0);
  fragColor = vec4(pow(straight, vec3(uGamma)) * c.a, c.a);
}
