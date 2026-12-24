#include <flutter/runtime_effect.glsl>
uniform vec2 uInputSize;
uniform float uMode;
uniform sampler2D uInput;
out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  if (uMode < 0.5) {
    fragColor = texture(uInput, p / uInputSize);
  } else if (uMode < 1.5) {
    fragColor = vec4(p / uInputSize, 0.0, 1.0);
  } else {
    fragColor = vec4(uInputSize / 1024.0, 0.0, 1.0);
  }
}
