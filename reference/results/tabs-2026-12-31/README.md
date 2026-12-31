# Hybrid tab verification

The [measurement notes](../../../docs/measurements/hybrid-tabs-2026-12-31.md) explain the design, methods and caveats. These summaries omit local paths, browser profiles, process identifiers, clipboard content and machine-specific debug data.

| File | Evidence |
|---|---|
| [visual.json](visual.json) | Shared-reference motion comparisons, reference drift, pixel hashes and resting errors |
| [browser.json](browser.json) | Whole-browser CPU samples, renderer and GPU process CPU, V8-only heap deltas and animation frame intervals |
| [webgl.json](webgl.json) | Separate per-sample counts from a main-thread CanvasKit WebGL2 probe |
| [macos.json](macos.json) | Four Metal profile runs with matching fixture hashes and two launch orders |
| [macos-loop.json](macos-loop.json) | Separate Impeller sampling experiment excluded from the product |
| [gallery.json](gallery.json) | Production Wasm build hashes, route interaction checks, source copy and return totals |

## Reproduction

Build the two component archives with `tool/build_component_audit.py` at the public SHAs in the JSON. Use the same six default fixtures and separate output paths for `--wasm` and `--no-wasm`. The benchmark needs a built React reference with the same demo names. The original CPU measurements used the driver from the public baseline checkout. The updated driver keeps the same defaults with diagnostics disabled.

```sh
node tool/benchmark_gallery.mjs \
  --chrome "$CHROME" --react "$REACT_DIST" --flutter "$FLUTTER_WEB" \
  --out "$OUT" --flutter-backend "$BACKEND" --demos glass-tabs-vertical \
  --themes light,dark --platforms react,flutter --modes warm \
  --interaction-policy matched --contention-policy fail --process-cpu on \
  --repetitions 5 --sample-ms 1500 --settle-ms 500 --seed 20261228 --compression gzip
```

Use `skwasm` and `canvaskit` for the corresponding builds. For API counts only, use the updated driver with the JavaScript build, `--flutter-backend canvaskit --platforms flutter --repetitions 3 --process-cpu off --webgl-calls on`. Run once with `--sample-ms 1500` and once with `--sample-ms 3000`. Keep the other arguments unchanged and use a fresh output directory each time.

For the component comparisons, use the all-demo JavaScript builds with the same frozen reference. Run `tool/compare_gallery.mjs` with `REUSE_BUILDS=1 EXTRA_WARMUP_MS=320 STRICT_READINESS=1` in each theme. Use `SURVEY=1` for the four resting demos and `TRACE_MS=128 TRACE_END=1408` for the two motion recipes. Compare each pair of motion directories with `node tool/compare_motion_revisions.mjs BEFORE AFTER REPORT`. The capture binding includes driver and entry hashes. Some measurements use a frozen comparison driver, so check those hashes before pooling new captures.

For macOS follow the [profile bundle procedure](../../../docs/measurements/macos-components-2026-12-30.md) with three rounds and the four Vertical Tabs entries only. Launch each dedicated profile bundle with `open -n -W --stdout OUTPUT --stderr ERRORS APP` and collect the component protocol from OUTPUT after the app closes. Retain lifecycle, trial and frame checks. The reported launch code belongs to the wrapper. The app itself must emit a successful results packet. Use the embedded Dart RSS value because the launcher's PID does not represent the app.

For Gallery coverage, use the [catalog runner](../../../docs/reviews/catalog-2026-12-31.md) with `--hardware --require-wasm --catalog-selected-pages tabs,checkbox` on the staged Wasm artifact. Use the matching public source root and current-catalog manifest. A matching first frame and a browser identifying a GPU alone cannot establish which renderer drew the scene.

### Native experiment sources

The `variants[].patch` entries in [macos-loop.json](macos-loop.json) each apply independently to the public candidate shader from the package root. The `loop` variant shares the four diagonal fetches. The `fold` variant also shares the sampling code for the red and blue displacement. Only the first produced valid timings. Source and compiled hashes identify each trial. To reproduce in a disposable copy of the candidate, select one patch and apply it from the package directory.

```sh
jq -r '.variants[] | select(.name == "loop") | .patch' \
  ../../reference/results/tabs-2026-12-31/macos-loop.json | patch -p1
```
