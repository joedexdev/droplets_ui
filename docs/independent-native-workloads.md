# Independent native workload driver — B02, B03, B04, B10

Source-level increment only. The frozen source6 native suite passed 66/66
before this new entrypoint was added; it is **not** validation of this driver.
No source6 files or existing library/benchmark files are changed. Build from
a new staged current-source identity after prime releases the exclusive native
slot. Do not alter the existing source6 stage or release bundle.

## Fixture and modes

All cases have a 640×360 logical top-left stage, actual DPR 1 or 2 (physical
640×360 or 1280×720), seed 42, opaque 32×24 seeded contrast tiles with black/
white 3px vertical stripes and 11px Geist Mono row/column markers. The actual
source and wrapped source PNGs, not a hypothetical font rasterization, are
the pixel oracle on the measured device. The display must fit the stage and
its physical size, DPR and refresh must remain unchanged. No DPR override.

| Scenario | Script |
|---|---|
| B02 | 10, 50, 100 independent 52×26 rounded rectangles, radius 8, columns ceil(sqrt(count)), rows ceil(count/columns). Dense cells 56×30 centered; distributed cells span the stage. Each center wobbles horizontally 1.5×sin(phase×π/60+i); all surfaces remain visible and nonoverlapping. |
| B03 | 144×96 lens, radius 24, center y=180. x=320+A×sin(phase×π/60), A=64 inside or 190 outside. Virtual reservation x=160..480, y=70..290. Outside variant crosses the boundary repeatedly. Static source. |
| B04 | Same 144×96 lens fixed at (320,180). Wallpaper wraps vertically by phase×step mod 360, step=1 (slow) or 8 (fast) logical px per committed phase. |
| B10 | Cold fresh process; 144×96 lens initially centered (320,180), first programmatic move to (352,180). No preceding optical mount/precache or configured warmup. |

Modes: `explicit` uses real `LiquidSurface` with a `LiquidImageSource`
mapping the viewport image pixel region; `scene` uses real `LiquidScene`
and controller plus independent `LiquidSurface(renderer: explicit)`;
`backdrop` uses the real shader-filter path, rejects unsupported engine
capability without benchmarking fallback. All use reference quality,
default LiquidOptics, tint ARGB 28ffffff and blur sigma 3. The `noGlass`
control is the same source/geometry submissions with empty passive surface
slots (not a Material button microbenchmark). `stockBlur` uses native
Flutter BackdropFilter sigma 3 with identical tint and rounded geometry.
Neither stock arm is equivalent glass.

The phase clock advances one step per committed framework endOfFrame,
not at a fixed wall-clock velocity. Preserve the same fixture and display
and compare submitted phase counts and raw timings; do not call these
presentation frames. B04 explicit uses a generated full viewport image per
changed source shift (zero shift clones the retained image); its actual
source-generation wall time is separately recorded and included in cycle
time. Scene/backdrop/stock use the same pre-rendered wallpaper and direct
wrapped source paint. Scene internally captures asynchronously; this is
part of its actual workload, not removed as overhead. Static source Widget
identity is retained so geometry-only updates do not force recapture.

B03 is intentionally **not** a regional atlas implementation. The current
production LiquidScene captures one full background; the experimental
regional planner is not wired into it. Inside/outside geometry and full
capture reuse are real, but regional miss/repack performance is blocked.
B02 tests independent surface scalability, not group merging, hidden
surface culling or full-app performance. Those PRD aspects remain separate.

## Build and CLI

Example future command in the new staged example app on D: (do not run
while the existing serial release/validation is active):

```powershell
flutter build windows --profile --no-pub --target lib/independent_workload_benchmark.dart --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true
```

Resolve the staged lock offline with `--enforce-lockfile` before build.
Preserve exact source identity, dependency manifests/config and tool
hashes, entire Profile bundle including DLLs/data/compiled shaders, and
execution environment using the established matched-run custody procedure.
Use a dedicated fresh bundle, not a previous mutable build. The entrypoint
requires native profile and diagnostic define; release/debug are rejected.
The diagnostic-enabled timings are instrumented workloads and must not be
directly equated with diagnostic-disabled timing. Windows native runner
must forward arguments (as in the existing production benchmark).

```powershell
$exe = 'D:/<new-frozen-bundle>/liquid_ui_example.exe'
& $exe --scenario=B02 --mode=scene --count=100 --layout=dense --dpr=1 --seconds=30 --warmup=5 --source-id=<actual-source-digest> --output=D:/<new-run>/B02-scene-100-dense-r1
& $exe --scenario=B03 --mode=scene --travel=outside --dpr=1 --seconds=30 --warmup=5 --output=D:/<new-run>/B03-scene-outside-r1
& $exe --scenario=B04 --mode=explicit --speed=fast --dpr=1 --seconds=30 --warmup=5 --output=D:/<new-run>/B04-explicit-fast-r1
& $exe --scenario=B10 --mode=scene --dpr=1 --output=D:/<new-run>/B10-scene-cold-r1
```

Replace placeholders with real paths/label; all output directories must be
fresh. Every argument is `--key=value`. Scenario defaults B02; mode explicit;
B02 defaults count10/distributed; B03 inside; B04 slow; DPR1. Only B02 accepts
count/layout, only B03 travel, only B04 speed. B02/B03/B04 default ≥30 s
measurement and ≥5 s warmup (accepted ranges 30–120 and 5–30). B10 rejects
these duration options because its observations are cold first-use events,
not steady-state timing. Optional source-id is a caller label, not a verified
Git identity: the external immutable bundle/source manifest must verify it.

For each steady scenario/mode/DPR/variant run at least three independent
fresh processes, alternate order including stock arms, wait for full exit,
retain stdout/stderr, report and PNGs; use the established owned-PID timeout
wrapper, no concurrent build/browser/native workloads. B10 must also be
repeated in fresh processes and separately analyzed, never after a warm
trial inside one process. Record SDK Flutter/engine/Dart, hardware/OS/driver,
AC, power, thermals and actual renderer externally; the driver records
runtime Dart/OS, actual display and filter capability, not the complete
hardware backend. No automated execution matrix is included in this source
increment; caller owns serial execution and full custody.

## Evidence and acceptance boundaries

Steady cases preflight phases 0,30,90 before warmup. Each phase retains real
source, no-glass, target composite, actual-source and independently mounted
explicit composite/source/input PNGs. Source RGBA must equal the actual
opaque seeded tile with exact integer row wrap; no-glass must equal source;
explicit sampler input image readback must also equal the exact wrapped
pixels. Optical modes require positive actual diagnostic paint/push count at
least the visible count and measured activity in every lens; those aggregate
counts are not per-object or per-frame identity. The explicit comparison arm
must itself have actual optics and per-lens activity. Scene publication must
have requested physical resolution. Scene tint-only or live skipped draw
counts in the measured window fail the trial. A fallback before shader
readiness can occur during setup; positive optics and RGB activity cannot
prove the absence of every fallback.

For each lens, the composite comparison uses interior pixels more than two
physical pixels inside the rounded silhouette and exterior more than two
physical pixels outside all silhouettes. Per-lens RGB MAE/P95/changed
channels are retained; outside RGB max and opaque composite alpha changes
are separate. The report labels a necessary RGB subset using the established
limits (MAE≤3, P95≤10, outside max≤1, >100 changed channels), not a new optical
gate. No separate transparent layer is available, no silhouette IoU/SSIM
is asserted, and an explicit oracle is the current library rather than an
independent upstream B02–B04 fixture. If preflight is incomplete it fails;
a composite subset mismatch remains descriptive evidence with no ranking.
The baseline still requires the explicit oracle in this harness: if the
oracle fails to initialize, the baseline trial is blocked rather than
treated as quality-matched. Baseline overhead is not equivalence.

B04 also saves old/current fixed-lens explicit reference states at phases
0 and17, their source inputs, target old, first readback and settled target.
Reports actual template separation/MAE and capture counts. First readback
wall time includes PNG/readback, which can advance framework frames. A
current visible backdrop plus a stale optical texture can resemble the
current composite; no exact source-age or current-source-per-draw claim
follows. Async scene capture may publish after the measured boundary;
controller count and diagnostics observe the window, not hardware passes.

Warmup is excluded; raw engine FrameTiming callbacks and their exact
vsync-timestamp-window subset, per-cycle phase/shift/source stage/commit
time/capture count/pixel size, RSS boundaries and diagnostic snapshot
are retained. p50/p95/p99/max are actual integer microsecond observations.
Geometry-only scene B02/B03 requires no published recapture during the
timed window. B03 reports inside/outside phase counts and rejects a run
that did not exercise the declared envelope. No CPU readback by the driver
during measurement (internal scene capture remains real).

B10 records main-to-first framework post-frame, wallpaper construction and
fixture-ready timing, first-use request-to-first submitted framework frame,
first observed positive optical event and first scene publication, controller
capture duration and actual first-ready pixels. The first geometry update
records framework endOfFrame wall time and resulting changed composite.
Post-use baseline/oracle preflight occurs only after these cold observations.
The wallpaper setup/readback already touches the engine; "cold" means
no prior optical activation within this process, not OS/driver cache reset.
Shader compilation wall time cannot be isolated via the public surface API;
first observed optical event includes async scheduling/readiness, and
programmatic movement is not trusted hardware input or pointer-to-photon.
Raw FrameTiming is retained with a timestamp-filtered first-use window.
Readback after first ready is outside that first-use observation. Actual
hardware first-interaction/pipeline tracing remains a B10 blocker.

All modes report rankingAllowed=false, no invented GPU time, presentation
FPS/missed presentation, pointer-to-photon or source frame age. No native
competitor workload equivalence, sustained thermal/energy, hardware trace,
mobile device, culling/grouping, regional atlas or actual hardware interaction
acceptance is claimed. No build/analyzer/test/native/browser command was
run during this implementation; compile/runtime validation remains pending.
