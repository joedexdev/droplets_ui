# Renderer Capabilities

Verified capability matrix for `package:liquidglass_ui` (portable runtime shaders)
and optional `pkg/liquidglass_ui_gpu` on Flutter **3.50.x / Dart 3.14.x**.

| Capability | Status | Verified evidence |
| --- | --- | --- |
| **Runtime shader — explicit image** (`LiquidImageSource`) | Verified (Linux & Windows Impeller) | Isolated edge DPR 1/2 (`MAE 0.047–0.051`), radial card, spectral bezel, combined press+reflection (`surface_edge_*_press_reflection.frag`), and 1-read prefiltered Gaussian frost (`frost-isolated-1x` MAE `2.623`, p95 `7`, `outsideMaxError 0`). |
| **Runtime shader — shared scene** (`LiquidScene`) | Verified (Linux & Windows Impeller) | Shared retained snapshot + per-sigma 1-read prefiltered frost cache + cached sibling neighbor silhouettes (`imageWithNeighbors()`). Zero MAE vs explicit sources at DPR 1/2; **2.77× faster raster p95** and **5.35× lower max spike** on Linux Impeller AOT after prefiltered frost + zero-alloc optimizations. |
| **Runtime shader — live backdrop** (`ImageFilter.shader`) | Verified (Linux & Windows Impeller) | Ordered overlap and moving/translated tests pass (`LIVE_SURFACE` MAE `0.000027`/`0.0`); unsupported arbitrary transforms or unknown targets degrade gracefully to portable fallback. |
| **Bounded smooth-min cohesion** (`LiquidCohesionSurface`) | Verified (Linux & Windows Impeller, Web) | Up to 5 rounded-rect/pill shapes in one shader pass with cursor-aimed edge lighting (`uDetail.yzw`, zero ABI expansion). Drives Action Button, Button Group, Popups, and Layered Search. |
| **Page-level Gather & Sweep optics** (`LiquidPageOpticsHost`) | Verified (Linux Impeller, Headless Chromium) | GPU Gather warp (`1500ms`), Strike (`175ms`), clipped releasing gather (`240ms` via `oldGatherField`/`oldGatherFrame`), and preblurred optical wave front without remounting child subtrees. |
| **Web (CanvasKit / Skwasm)** | Verified (Headless Chromium release) | Offline release bundle (`--release --no-web-resources-cdn`), local assets, 0 runtime errors across all 15 revamped catalog interaction pages (`action-button`, `tabs`, `slide-to-confirm`, `checkbox`, `select`, `button-group`, `dropdown-menu`, `popover`, `menu`, `search`, `input`, `dialog`, `toast`, `date-reel`, `sweep`), and P0 `I-01`–`I-05` desktop & mobile flows. |
| **Optional `pkg/liquidglass_ui_gpu` (`flutter_gpu`)** | Experimental / Opt-in (Windows only) | `Texture.fromImage` round-trip, offscreen clear, and matched optical pass (`MAE 0` vs runtime shader) verified on Windows Impeller OpenGLES. Direct onscreen target is not exposed by Flutter GPU API; does not beat direct runtime shaders on fresh/multi-surface scenes. Never imported on Web. |
| **Android hardware** | Scoped verification on M2007J22G | [13 native checks](../reference/results/theme-fidelity-2026-12/) include both themes and simultaneous pulls. [Three profile trials](../reference/results/android-2026-12-13/summary.json) cover four moving frosted surfaces at 60 Hz. Sustained fused controls and more devices remain open. |
| **macOS** | Scoped on Apple M5 | [Impeller Metal range workload](beta-progress.md#native-range-results) and release gallery build. Full optical validation, GPU counters and actual presentation deadlines remain open. |
| **iOS hardware** | Native acceptance open | Physical device performance, optics, input and thermal behavior remain open. |

## Important Semantic Boundaries

- **Explicit/Scene vs Live Backdrop:** `LiquidScene` shares an explicitly
  retained background snapshot (plus sibling color rectangles) across
  descendants; it does not capture foreground glass automatically. Use explicit
  ordered sources or live `ImageFilter.shader` when glass-over-glass ordering
  is required.
- **Portability Guarantee:** `package:liquidglass_ui` never depends on
  `flutter_gpu`. All optimizations (specialized static shaders, 1-read
  prefiltered frost, zero-alloc uniform binding) run inside the portable
  runtime shader pipeline.
