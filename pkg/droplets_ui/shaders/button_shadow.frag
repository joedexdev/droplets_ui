// Isolated single-body exterior shadow, derived from engine.ts:1254–1262
// at 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 (MIT).
// The body optics remain in their existing, separately verified shaders.
#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform vec2 uCenter;
uniform vec2 uHalf;
uniform vec4 uCorners;
uniform float uUnit;
uniform float uPress;
uniform float uDpr;
out vec4 fragColor;

float distanceToBody(vec2 p) {
  float r = p.x < 0.0 ? (p.y < 0.0 ? uCorners.x : uCorners.w)
                     : (p.y < 0.0 ? uCorners.y : uCorners.z);
  r = clamp(r, 0.0, min(uHalf.x,uHalf.y));
  vec2 q = abs(p) - uHalf + r;
  return length(max(q,0.0)) + min(max(q.x,q.y),0.0) - r;
}
void main() {
  vec2 px = FlutterFragCoord().xy;
  vec2 local = px-uCenter;
  float dist = distanceToBody(local);
  // A separate foreground exterior pass cannot change the body source.
  // Body interiors remain exactly transparent even for transparent inputs.
  if (dist <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  float pc = clamp(uPress,0.0,1.0);
  float amount = 0.12 * mix(0.55,1.0,pc);
  float soft = 34.0 * mix(0.6,1.0,pc) * uUnit;
  float offset = 22.0 * mix(0.5,1.0,pc) * uUnit;
  float vFade = smoothstep(-0.1,0.9,local.y/uHalf.y)*0.92+0.08;
  float outside = smoothstep(-4.0*uUnit,14.0*uUnit,dist);
  float nearShade = 1.0-smoothstep(-6.0*uUnit,soft,
    distanceToBody(local-vec2(0.0,offset)));
  float farShade = 1.0-smoothstep(-10.0*uUnit,soft*1.5,
    distanceToBody(local-vec2(0.0,offset*1.6)));
  float border = min(min(px.x,px.y),min(uSize.x-px.x,uSize.y-px.y));
  float sh = clamp((nearShade+farShade)*amount*vFade*outside,0.0,0.85)*
    smoothstep(0.0,14.0,border*uDpr);
  float a = 1.0-pow(clamp(1.0-sh,0.0,1.0),1.0/2.2);
  // The reference blends body and outside in one shader. Use its exterior
  // coverage in this separate pass, without painting interior pixels.
  a *= smoothstep(-1.0/uDpr,1.0/uDpr,dist);
  fragColor = vec4(0.0,0.0,0.0,a);
}
