## 0.0.1 (unreleased experimental development)

- Single-pass, same-source atlases with optional immutable output reuse.
- Shared portable shader profiles, press-light bindings and Gaussian frost.
- Base-level sampling for decoded sources and a safe zero-alignment path.
- Optional native Flutter GPU explicit-source transport, separate from the
  portable package's dependencies.
- Generated shader and binding custody, bounded geometry eligibility and
  portable fallback for unsupported requests.
- Latest-generation output, retained image ownership, serialized submission,
  error reporting and disposal handling.
- Isolated pinned-SDK native readiness, dependency custody and benchmark
  procedures with explicit renderer eligibility and raw evidence.
- Single-shader 2-pass separable GPU Gaussian blur prefilter
  (`shaders/blur_prefilter.frag`, `lib/src/gpu_blur_kernel.dart`), zero-wait
  back-to-back `CommandBuffer` submits (one `RenderPass` per `CommandBuffer`
  for Flutter 3.50.4 Metal/Vulkan safety), a completion-gated `hostVisible`
  `DeviceBuffer` uniform ring (avoiding Flutter 3.50.4 `HostBuffer` bugs),
  `GpuImageSurface` pooling, `LoadAction.dontCare` when fully covered, and
  `clearBindings()` on program switch.
- `renderBatch` and `LiquidGpuLensRequest` for heterogeneous mixed
  shapes/materials/press/qualities in one pass, sorted by
  `(program.name, blurId)` while preserving request-order tiles; multi-row
  shelf packing (`atlas_layout.dart`) up to 64 lenses within 4096 pixels per
  side and 4M pixels total; `viewportClamp` (`pClamp`/`pViewport` GPU-only UBO
  extension, neutral default).
- `LiquidGpuRenderer.resolveForReadback(ui.Image)` for safe CPU
  `toByteData()` on GLES while keeping zero-copy Canvas rendering on all
  backends, and the opt-in `LiquidGpuAtlasScope` widget sharing renderer,
  source, blur cache and coalesced `renderBatch` across descendant
  `LiquidGpuSurface` widgets.
- Wave 3 GPU optimizations: 2×-bounded Pass 1 intermediate `blurTemp`
  dimensions (`computeGpuBlurTempDimensions`) fixing 4× row skipping
  (`prefilter-bezel` MAE down ~45–49%, p95 `4 → 2`), 32-entry LRU 1D Gaussian
  `(offsets, weights)` cache in `packBlurPassParams`, interior-safe
  full-backing blur reuse (`canReuseFullBackingBlur`, excluding
  `LiquidBendMode.radial`) with strict `pClamp` on `uInput`, completion-gated
  blur-output `_ScratchTexture` pooling (`_maxScratchPoolEntries = 24`),
  reusable `_uniformStaging` buffer, early retain-hit check before
  `packSurface`, allocation-free `_validCorner`/`_validRegion`/finite loops,
  static `_programNameCache`, and skipped sort for a single program and blur.
- Benchmark harness: `zeroCopy` case (retained backing with viewport clamp,
  `captureUs: 0`), `summarize_benchmarks.py` with
  `multiToZeroCopyPhaseRate` and `zeroCopy` source-gate tolerance tests (29/29
  Python tests pass with Python 3.13); macOS popup fix via saved-state cleanup
  and persistence defaults in `run_macos_benchmark.py`, a clean
  `droplets_ui_gpu/terminate` MethodChannel, and non-restorable runner
  configuration.
- Wave 3 verification (all 16 optical profiles passed with `outsideMax: 0` on
  macOS Metal, iOS Simulator and Android emulator): sustained 3-trial rotated
  macOS Metal `stationary/atlas` `gpuRenderUs` `5 / 7 µs` (**551×** vs Wave 1
  `stationary/gpu` `3,859 µs`, cache hit vs redundant redraw), `multi/gpu`
  **11.73×** faster p95 (`761 µs` vs `8,927 µs`), `zeroCopy/atlas` **19.16×**
  faster at p95 (`466 µs` vs `8,927 µs`) and `60.014` vs `30.008 phases/s`
  (**2.00×**) by eliminating scroll/capture. Full-cycle 50× on changing frames
  remains open because vsync-locked display cycles stay at `16.66 ms`
  (`zeroCopy`) / `33.33 ms` (`multi`). `direct/atlas` (`1,869 / 2,973 µs`) and
  `retained/atlas` (`345 / 529 µs`) showed higher wall-clock jitter in the
  3-trial run than Wave 2's 1-trial run, while `stationary/atlas` dropped
  `38/53 → 5/7 µs` and `multi/atlas` dropped `877/1,241 → 487/718 µs`.
  1-trial Android emulator (`Pixel_9_API_36`, software GLES) `zeroCopy/atlas`
  `291 / 2,702 µs`, `13.864 phases/s` (up from `9.05`). `gpuRenderUs` is
  application wall-clock time (import, render/reuse, export), not hardware GPU
  time; per-stage percentiles are not additive. Portable rendering remains the
  default.

The package remains nonpublishable. Previous Windows debug equivalence
evidence is tied to its recorded source and build. Current native execution,
detached sustained performance, platform support and distribution approval
remain independent gates; no production-default GPU or speed claim is made.
