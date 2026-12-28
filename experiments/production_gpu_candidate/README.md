# Full production optics on Flutter GPU — isolated experiment

This non-published app is a separate opt-in candidate. The portable package
does not depend on Flutter GPU, and the existing legacy six-float GPU probe
is unchanged. The adapter renders the exact full production shader using
the same public DropletMaterial, DropletOptics, DropletQuality and source-region
contract. It does not implement a separate optical model.

## Reproduction

First verify the existing production generator from the repository root:

```powershell
dart tool/generate_shaders.dart --check
```

Then from this directory, using the pinned Flutter 3.50 SDK:

```powershell
flutter create --platforms=windows --project-name liquid_production_gpu_candidate --empty --no-pub .
$compiler = Join-Path (Split-Path -Parent (Get-Command flutter).Source) 'cache/artifacts/engine/windows-x64/impellerc.exe'
dart tool/prepare.dart $compiler
flutter pub get
flutter test integration_test -d windows --enable-flutter-gpu "--dart-define=LIQUID_GPU_RESULT_DIR=$PWD/results"
```

Do not pass --overwrite to flutter create. Its empty template skips the
default widget-test generation, and existing candidate source/pubspec should
be preserved. Confirm the generated runner before building. Generated
Windows boilerplate, binding, fragment shader and bundle are not committed.
`dart tool/prepare.dart --source-only` performs only the mechanical source
generation, never a shader compile; do not run a stale compiled bundle after
source-only generation. Compile the bundle after any production shader or
binding change.

## Contract

- The generator reads the actual generated `surface.frag`; only the entry
  coordinates and uniform transport change. Eleven std140 vec4 words carry
  all 42 production float slots and two padding floats. The binding body is
  mechanically extracted from the current production Dart binding. It rejects
  changes to declarations, entry, or known sampling/quality policy.
- Explicit GPU-backed asynchronous image capture only. Source rectangle is
  measured in input pixels; geometry, radii and refraction in logical pixels.
  The target is allocated at exact integral physical extent (up to 4M
  pixels). Initial comparison is SDR and nonrotated rounded/stadium surfaces.
  The source is sampled with linear filtering. The candidate returns an
  offscreen image; CandidateSurfaceImage clips it and composes normal Flutter
  children. It never samples the live compositor.
- Retained imported source and immutable pipeline/vertex buffer; fresh
  uniforms, command buffer and target per draw. No mutable target reuse or
  implicit GPU fence. A busy or failed adapter rejects further work.
  No automatic fallback or public backend selection. Caller commits only an
  output corresponding to the intended source/geometry generation.
- Solid materials, high contrast policy, out-of-bounds explicit mappings,
  unsupported shape transforms and arbitrary sources are not GPU candidate
  scenarios. Use the portable renderer outside this contract.

## Acceptance

The native integration compares the actual clipped DropletSurface against
candidate output composed above an identical asymmetric source, with the same
foreground, shape, quality and material. Nine cases cover edge, asymmetric
corners at DPR2, radial, bezel, reflection, clear blur and all three frost
quality tiers. It checks active optical pixels, MAE <= 3 and p95 RGB error <=
10 in the interior (more than two physical pixels inside the shape), exterior
error <= 1 and held output stability after later renders/source changes.
Reports and paired PNGs are optional. These are backend equivalence gates,
not a claim that every production profile already matches upstream.

Before any package integration, collect independent Windows profile trials
on the same visible scene, same source pixels, same committed freshness and
quality. Include cold bundle/pipeline setup, capture/import, native pass,
composition, UI/raster wall durations, raw frame/cycle timings and process
RSS. Alternate order, use 5s warmup and three >=30s trials, repeat at several
sizes/DPRs and nonoverlapping surfaces. Include all asynchronous synchronization
and offscreen image wrapping overhead. Do not use callback or UI wall time
as GPU hardware timing. Only consider promotion after pixel equivalence and a
repeatable end-to-end benefit; validate physical targets and unsupported-path
handling separately. The full shader may share cold compilation/startup costs
with the production reference path.

## Observed Windows result (2026-12-08)

Shader bundle compilation, native build, analysis and the nine-profile
integration regression passed. Maximum interior MAE was 0.000191; every
profile had p95 0 and exterior maximum 0. Held output stability passed.
The first run stalled with the test still loading the monolithic runtime
program; only its identified executable was stopped. The test now uses
the public profile-specific precache API. The corrected run took 91 seconds
including cold setup and tests, not a performance measurement. No production
backend promotion or speed claim is made. Paired images and parity JSON are
in `reference/results/production-milestone/production-gpu/`.
