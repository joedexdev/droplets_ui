# Pinned original optical and control audit

Upstream revision: `54339a38f2c8df4fd52243ece1e813cc4eeeaa86` (MIT). The source locations below refer to that exact revision. The capture tool executes the committed `engine.ts` GLSL without rewriting it. See `tool/reference_capture/README.md` for evidence and limitations.

## Main engine

| Feature | Reference definition (`src/components/liquid-glass/engine.ts`) |
|---|---|
| Geometry | 1011–1088: independent corner radii, rounded-box SDF, smooth minimum `mix(a,b,h)-k*h*(1-h)`, optional droplet, blob and up to four neighboring shapes. Separate enlarged-corner refraction field preserves smooth directions on squarer glass. |
| Height and gradient | 1089–1095, 1322–1329: `t=pow(clamp(-dist/bevel,0,1),1/1.4)`, `h=sqrt(1-(1-t)^2)`; forward differences of height and SDF at `1.25*scale`; normal `normalize(vec3(-grad*42*scale,1))`. |
| Edge bend | 1398–1431: `edge=1-smoothstep(0,bevel*edgeBand,-dist)`; `bend=-dir*refract*pow(edge,bendCurve)`; magnified local point `local/(1+mag*h)`. Separate field SDF replaces direction and edge when `uBand>0`. |
| Dispersion | 1004–1009, 1411–1413: RGB sample offsets `bend*(1+split)`, `bend`, `bend*(1-split)`, with `split=disp*0.35`. Mip `max(mix(blurCenter,blurEdge,pow(edge,1.3))+blurShift,0)`. |
| Bezel mode | 1332–1380: depth fraction `x=clamp(-dist/bezelWidth,0,1)`, pull `amount*(1-sqrt((2-x)*x))`, separate zoom and seven weighted spectral samples. Skip split below 0.2 device pixels; optional three separately centered frost kernels for RGB. |
| Radial mode | 1096–1125, 1381–1397: center-directed pull `pow(clamp(1-abs(dist)/(minHalf*edgeBand/0.35),0,1),bendCurve)`, shape-edge fade and axis-dependent viewport-relative amplitude. Frost bends each tap and excludes taps outside glass. |
| Frost | 987–1003, 1126–1136: 32 golden-angle taps, radius `sqrt((i+0.5)/32)*2.5*sigma`, angle `(i+0.5)*2.39996323`, weights `exp(-0.5*r*r/(sigma*sigma))`, mip `max(log2(sigma*0.8*unit)-0.5,0)`. Large-glass frost prepass fades in away from the rim. |
| Tint and saturation | 1380–1450: Rec.709 luminance, saturation after sampling, gamma-adjusted top dimming, then frost/tint blend. Solid tinted glass has separate surface-color interpolation. |
| Shadows and mask | 1254–1285: directional tight/ambient shadow, two distance thresholds, gamma-correct alpha, boundary fade, derivative-based edge antialiasing. |
| Inner shading | 1480–1492: directional near-edge band, left-side deep band and asymmetric Gaussian ring. Linear darkening is converted to display values with exponent `1/2.2`. |
| Rim, light and reflection | 1494–1562: Fresnel exponent 6, narrow rim line, fixed studio light blended 40% toward cursor, colored bounce from surrounding texture; reflected surroundings compared against the area under the glass to avoid reflecting its own background. |
| Press, caustic, overlays | 1564–1600: luminance-power glow, distance-linear white press light, warm lower caustic, border and outline, optional bezel shine, premultiplied foreground compositing. |
| Cohesion | 1148–1252, 1287–1305, 1451–1478: shape union plus interpolated neighboring material, lighting, tint and shadow parameters; overlapping canvases crossfade around shared boundary; glow propagates across bridges. Simple stacked glass is a separate behavior. |

Main uniform mapping is in `engine.ts` 2552–2657 and `glass-layer.tsx` 895–967, 1148–1157. Ordinary layers use logical height / 120 as their design unit; device unit is design unit × DPR. Default rest/pressed bevel is 50.4/62 and refraction 44/37, default dispersion 0.12, center/edge mip values 0.35/2.2, magnification 0, bend curve 1.6, depth multiplier 0.35. Mip offset is `log2(deviceUnit/2.27)`. The light terms are 0.55 rim, 0.08 caustic, 0.1 inner, 0.3 top reflection, 0.02 top base (times strength); Fresnel is 0.02. The standard layer's default tint is 0.6 and its Gaussian blur is 0. Its shadow opacity is `0.12*lerp(0.55,1,press)`, softness `34*lerp(0.6,1,press)`, offset `22*lerp(0.5,1,press)`.

## Representative controls

- `glass-button.tsx` 64–90: ordinary clear GlassLayer, default pill; label/icon stay in separate foreground. Default size is 40 CSS px high, with 32/48/64 CSS px alternatives. The shader-level fixtures use a 120 CSS px high pill to simplify unit equivalence, not the button's default screen size.
- `glass-card.tsx` 35–69, 108–114: radial profile, amplitude 6.5% of viewport, curve 12, depth multiplier 0.7, frost sigma 3 CSS px, saturation 1.5, dispersion and lighting off; white tint 0.85 or dark `#282828` tint 0.62, dark white inner border 0.95 CSS px at 45% and black outer outline 0.1 CSS px at 17%. CSS shadow is independent from the shader.
- `glass-lens.tsx` 330–396: moving selected-option lens uses its own evolving geometry and unit, frost/clarity and foreground labels. Refraction `lerp(6,37,pc)*OPTICS*lerp(0.06,1,pc)`, magnification 0.12×press, dispersion 0.12×press, blur center/edge approach 4 as frost increases. It is not the ordinary button preset.
- `controls/glass/runtime.ts` 1–10, 120–320: Switch, Checkbox/Radio and RangeSlider use a second WebGL2 lens shader and explicit Canvas2D back/front content. The core height, bend, RGB dispersion and inner shading are shared mathematically, but the shader has a std140 uniform block, stretch/shift, center-to-edge frosting colors and fixed colored rim bounce. This is a distinct calibration target even when sharing optical equations.
- `controls/glass/physics.ts` 5–39, 92–149: analytic damped springs with settle thresholds, press omega 16/zeta 0.6, hover X 17/0.42 and Y 12/0.34. `pressedLens` clamps geometric overshoot to [-0.12,1.15], press for materials to [0,1]; frost decreases as press rises, refract changes from 6 to 37 and is reduced by frost, dispersion/lighting increase with clarity; shadows vanish with full frost. Rest and pressed size differ by control.
- `controls/glass/refractionMap.ts` 35–87: separate CPU-generated encoded displacement map for rounded, rectangle, circle or ellipse; center-directed pull with exponent 8 and per-axis basis size. Do not mistake this map for the main WebGL edge-bend implementation.

## Evidence boundary

The thirteen fixtures in `reference/captures/manifest.json` directly exercise the pinned main shader's edge, frost, radial, bezel, overlap, press, smooth droplet union and reflection branches. They include matching isolated edge inputs at DPR 1 and 2 and an isolated frost/tint input without shadow. They do not certify actual DOM capture, UI foreground labels, alternate control shader output, CSS shadow, cross-canvas cohesion or spring trace equivalence. Their matching input PNGs and fully specified draw inputs make them a usable first optical benchmark. Software SwiftShader is the recorded renderer; elapsed capture time is not a performance comparison.
