# ADR 0001 — Select execution paths through experiments

Status: interim accepted for the current production edge-profile path, 2026-12-08.

The PRD's original runtime shader production default becomes a hypothesis.
Flutter GPU must be evaluated at each relevant optimization boundary. Use
one optics, geometry and motion model, with thin platform adapters. A web
build must never import the native GPU package.

The installed Flutter 3.50 SDK exposes Texture.fromImage and Texture.asImage.
Its documentation says that a compatible GPU-backed ui.Image may be wrapped
without a pixel copy, but the onscreen target is unavailable. Test the actual
engine and device, including the source capture cost, not just the GPU pass.

The first comparison uses a synthetic 512x288 fixture, a no-effect baseline,
an explicit FragmentShader and an engine-bound ImageFilter. The GPU probe
validates import/export and offscreen command execution separately. The
matched optical test subsequently rendered the same GLSL and fixture via
both adapters: RGB MAE 0 and p95 0 in the measured region on Windows.
No timing comparison or upstream parity claim is valid yet. Do not select
a default based on these probes alone.

Promote a GPU execution adapter if it consistently passes equivalent-quality,
freshness, latency and resource tests and improves representative workloads.
Keep the simplest correct runtime shader path for devices without Flutter GPU.

The first 30 profile trials on the Windows Vega 8 host showed a GPU advantage
on retained single-lens workloads but no consistent advantage on fresh or
overlapping scenes. Both offscreen paths had large latency tails and high RSS.
The package therefore uses a direct explicit shader draw or supported compositor
filter, rather than requiring offscreen GPU image export per surface. The
isolated GPU experiment remains useful for later resource/batching experiments;
the current benchmark does not establish the direct production path's speed.

Subsequent direct production tests (`docs/performance.md`) used fresh isolated
Profile processes and the actual public surface API. A retained 640x360 four-
surface reference-quality cohort completed three 30 s trials per path.
Shared scene and explicit preflight pixels matched exactly; both kept about
60 committed phases/s, while shared scene had a higher median raster p95
(10.962 versus 8.531 ms). Retained scene is a coordination option, not an
automatic speed promotion. Live-vs-explicit scrolling preflight failed
equivalence (MAE 9.93, p95 60); do not rank them by timing alone. Eight static runtime shader variants replaced routine loading of the large
combined shader after native stalls. Retain the portable runtime foundation and
evaluate the isolated full-production GPU adapter separately.

## 2026-12-10 Addendum — Prefiltered Frost & Specialized Runtime Shaders Confirmed

Status: **Accepted for production (`package:liquid_ui`)**.

On Linux x64 Impeller OpenGLES (Flutter 3.50.2 / Dart 3.14.2 AOT Profile),
combining the portable Runtime Shader path with:
1. **1-read separable hardware-linear Gaussian prefiltered frost shaders**
   (`surface_{edge,radial,bezel}_frost_prefiltered.frag`,
   `surface_edge_frost_press_prefiltered.frag`) reducing frosted fragment reads
   from `128–384` reads/px to `1–3` reads/px;
2. **Specialized static shader variants** (including combined
   `surface_edge_{clear,frost}_press_reflection.frag` and zero-ABI-expansion
   cursor lighting in `cohesion_edge_{clear,frost}.frag`); and
3. **Zero-allocation Dart hot paths** (synchronous shader cache lookup,
   reusable uniform/paint objects, `MediaQuery` aspect selectors)

delivered **2.07×–2.77× faster raster p95**, **2.20×–2.34× faster build p95**,
and **>5.3× lower max raster spikes** at `reference` quality (`docs/performance.md`)
while remaining 100% portable across Desktop, Mobile, and Web.

Therefore:
- **`package:liquid_ui` stays strictly on Runtime Shaders** with zero
  `flutter_gpu` dependency.
- **`pkg/liquid_ui_gpu` remains an isolated optional native experiment** until
  Flutter GPU exposes direct onscreen rendering or demonstrates a clear,
  sustained win over prefiltered runtime shaders across multi-surface scenes.
