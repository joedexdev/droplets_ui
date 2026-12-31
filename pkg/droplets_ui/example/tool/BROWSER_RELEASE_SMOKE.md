# Bounded browser release smoke

See [Gallery startup](GALLERY_STARTUP.md) for the web release preparation and timing procedure.

From `pkg/droplets_ui/example`, after building the dedicated diagnostic release
(the default `lib/main.dart` now opens interactive documentation):

```powershell
flutter build web --release --no-web-resources-cdn --target lib/diagnostics_main.dart
node tool/browser_release_smoke.mjs --build build/web --out browser-release-smoke-1 --viewport all --scope full --timeout-seconds 180
```

The build flag is present in the pinned SDK. If the existing release already
uses local CanvasKit resources, run just the Node command. No Node package
installation is required. Chrome is discovered from its installed path or
`--chrome <absolute path>` / `CHROME_PATH`; local inspection found Chrome
158.0.8127.108 and Node 22.23.5. The script requires Node with native WebSocket.

It starts one owned headless Chrome with a unique temporary profile and one
loopback HTTP server. It uses one page via CDP, no new persistent windows
or browser per retry. All app HTTP(S) requests are intercepted; external
resources are blocked and recorded. Rebuild with local bundled resources
if the report indicates CDN requests.

It reuses a single page, setting actual CDP device metrics for a 1200×900
CSS-pixel desktop viewport at DPR 1 and a 393×852 narrow viewport at DPR 2
(786×1704 PNG). This is a responsive-layout smoke with mouse input, not a
physical mobile device or touch test. Each viewport starts a fresh app
document. It waits for the pinned engine's `flutter-first-frame` event,
activates the accessibility placeholder and reads real AX/DOM geometry.
All subsequent widget actions use trusted CDP pointer/wheel input; the
script neither edits app state nor fabricates labels. Exact dimensions,
nonblank sampled RGB, sampled pixel hashes, runtime errors and actual
observable state changes are checked.

Coverage in the full scope:

- Gallery and Optical lab: real tab navigation, lab heading, Baseline and
  Shader filter labels, distinct rendered pixels.
- Motion Studio: select Far and verify Position 3 / 3; previous lens
  returns to Position 2 / 3; switch retained scene to standalone; wait
  for the actual clear cohesion shader request and check the preparation
  status; change Separation through the actual slider and read its
  changed `aria-valuetext` (the pinned Flutter semantic formatter).
- Components: open sorting menu, choose Recently added, open and close
  the guide popover, open the native popup and toggle details, select
  Nuweiba, verify the expanded order and collapse/reopen the tile, open
  the actual destination route and return to the still-enabled workspace.

The script captures the initial/changed scenes and open overlays; every
state assertion is mandatory for the selected scope. A missing label,
unusable semantic geometry or unsuccessful interaction fails that scope,
not a fallback to a scripted application state. Search text entry in the
standalone docs target is covered by the separate docs scope below.
Dropdown selection, clipboard permission, slide-confirm gestures and
precise optical convergence remain separate native or future browser
test gates; they are not certified by this smoke. A pixel change is not
an optical golden or a GPU performance measurement.

Use separate serial invocations for smaller diagnostics or a slow host:

```powershell
node tool/browser_release_smoke.mjs --build build/web --out browser-bootstrap-1 --viewport desktop --scope bootstrap --timeout-seconds 60
node tool/browser_release_smoke.mjs --build build/web --out browser-motion-1 --viewport mobile --scope motion --timeout-seconds 180
node tool/browser_release_smoke.mjs --build build/web --out browser-components-1 --viewport mobile --scope components --timeout-seconds 180
```

`--scope gallery` stops after the Gallery and Optical lab checks.
`motion` and `components` include those original checks and the selected
new tab. Use a new output directory per invocation, never overwrite the
retained result. A passing report applies only to its named viewport(s),
scope and release input (recorded main.dart.js SHA-256).

## Standalone interactive docs scope

The `docs` scope requires the standalone `lib/docs_main.dart` release,
not the diagnostic gallery's `lib/diagnostics_main.dart` build. From
`pkg/droplets_ui/example`, after the prime releases the exclusive build/browser
slot, use a separate build output directory (do not replace a frozen
benchmark bundle or the normal example release):

```powershell
flutter build web --release --no-web-resources-cdn --target lib/docs_main.dart --output build/docs-web
node tool/browser_release_smoke.mjs --build build/docs-web --out ../../../reference/results/performance-milestone/docs-browser-release-1 --viewport all --scope docs --timeout-seconds 180
```

Use a fresh output directory for subsequent attempts. If the release already
exists with the current source, run only the Node command. Use separate
`--viewport desktop` and `--viewport mobile` invocations with distinct
output paths if diagnosing a slow host. All prior scopes retain their
existing diagnostic-gallery entry point and navigation.

For each actual viewport the docs scope requires:

- The first rendered frame, actual catalog heading and **22 live
  demonstrations**, a desktop index beside the search field at 1200 CSS px,
  and no permanent index (but a visible documentation index button) at
  393 CSS px.
- The standalone theme button cycles system → light → dark → system.
  Actual light/dark screenshot hashes differ, and the unobstructed app
  bar sample at physical pixel (8,8) must darken by at least 64 luminance
  levels. The sample is retained in each screenshot report.
- Trusted CDP pointer activation of the catalog text field followed by
  `Input.insertText` with `range`. Observe actual AX text value, count
  changing to **1 live demonstration**, and visible filtered tile action
  **Explore Range slider**. The desktop sidebar is intentionally unfiltered.
- Activate the actual filtered tile action; require detail description,
  Preview and Code controls, and live range label `20 – 70`. Switch to
  Code through the actual segmented control, verify Preview content hidden,
  and scroll with real wheel events to the source panel.
- Verify the actual HTTP 200 response for
  `/assets/lib/catalog_demos/range_demo.dart`, the exact built source
  bytes against the current local demo file, and its SHA-256. The rendered
  AX name/value must contain the exact Dart sentinel
  `RangeValues _values = const RangeValues(20, 70);` (only whitespace
  normalized). The report also records whether the entire exposed AX
  text equals the asset with whitespace normalized; sentinel matching
  is the mandatory rendered-text gate. Source availability alone is
  insufficient. Clipboard contents/permissions are not tested.
- Switch back to Preview, verify restored live range label and hidden
  source action; return using the real Back button and clear the retained
  search with the actual Clear search button. The original count must return.

The report retains viewport geometry, AX snapshots, trusted input
coordinates/events, HTTP response identity, exact asset hash and observed
source sentinel. Nine actual PNGs per viewport are required (catalog,
light, dark, system, range search, preview, code, preview return, catalog
return), each subject to the existing dimension/nonblank checks. No
widget-state injection, DOM value assignment, or fabricated result is used;
the existing first-frame observer and accessibility-placeholder activation
are only instrumentation. This tests count and one end-to-end detail
flow, not every component/variant, physical mobile touch, optical
reference parity or GPU performance. The docs scope was prepared at source
level; Node syntax checking is not browser acceptance.

The output directory must be new. It includes `report.json`, `chrome.log`
and screenshots (as far as the run progressed). The report and log are
checkpointed around each stage; on failure it records the stage, last
observed AX tree and a separately named failure PNG when CDP still responds.
The total functional timeout is configurable from 5 to 180 seconds (default
180), with shorter per-operation waits; diagnostic capture and cleanup add
a short bounded interval. A failure screenshot is never acceptance evidence.
The script closes its owned browser through CDP; only if needed, it
terminates the PID tree it launched. The server and temporary profile are
closed/removed in finally. The user's existing Chrome instance and profile
are untouched. The script uses SwiftShader for a functional smoke, not
hardware rendering performance. No actual browser run is claimed from source
or syntax checking alone.

## Earlier browser widget-test stall: isolate the runner

## Full catalog capture scope

The `catalog` scope extends the standalone docs build with real index and
variant navigation, captures every requested page and hero, and legacy path checks all 54 pinned demo-source assets against the fresh pinned inventory before starting; the complete current manifest instead checks all 71 distinct sources, 92 placements, CLI commands and recipe shaders before starting. It can optionally open each variant's Code tab and inspect the
rendered class sentinel. It does not inject Flutter state, but its page
screenshots are not a matched optical or motion acceptance result.

Source33 desktop-light's completed report retained a failed Range slider
article transition after the successful Sweep return. The trusted click
used the full index row (x16–215, y841.59375–881.59375); the failure image
still showed the catalog and the highlighted Range slider row. The next
page step started 110ms after the preceding return step completed. This
establishes a missed activation, but does not identify whether route
settling, browser input delivery, or another runtime condition caused it.
The successor runner therefore requires the current catalog banner and
three unique, stable actionable desktop AX row observations before its
single trusted click, using the same 4s preflight bound as mobile.
The exact article witness and original variant return witness remain
required. This preflight is not evidence of a successful successor run.

From the repository root, create a fresh inventory (UTF-8, not the Windows
PowerShell default UTF-16 file redirection):

```powershell
python tool/audit_catalog_inventory.py | Set-Content -Encoding UTF8 .dart_tool/rc1-catalog-inventory-3.json
```

From `pkg/droplets_ui/example`, after the current docs build completes:

```powershell
node tool/browser_release_smoke.mjs --build build/docs-web --out catalog-browser-pilot-1 --viewport desktop --scope catalog --catalog-manifest ../../../.dart_tool/rc1-catalog-inventory-3.json --catalog-page button --timeout-seconds 180
```

After a successful pilot, omit `--catalog-page` for all 26 pages, use
`--viewport all`, and optionally `--catalog-code`. The catalog-only total
timeout can be set up to 1800 seconds. Keep output directories distinct.
Actual upstream capture is separately documented in
`tool/reference_capture/REFERENCE_DOCS_CAPTURE.md` at repository root.
This candidate scope still requires runtime validation.

Retained evidence is in `docs/STATUS.md` (lines 59–61) and
`docs/production-milestone.md` (lines 12–13): the earlier Chrome widget
test stalled in its test iframe after JS exceptions; the combined batch
exited -1. The original exception stack and exact loading stage are not
retained in the tracked logs, so the cause is not established.
The separate retained release-page report at
`reference/results/production-milestone/browser/report.json` passed from
12:40:01 to 12:40:17 UTC on 2026-12-08, with zero recorded app/network
errors and no external requests. Its 1264×705 screenshots and
SwiftShader ReadPixels warnings apply to that earlier build, not the new
tabs or the widget-test iframe. Neither result proves the cause of the
other.

From the example directory, run the isolated test with the pinned Flutter
CLI's supported verbose, per-test timeout and JSON file-reporter options.
The per-test timeout explicitly excludes loading time, so use a separate
owned process with an outer watchdog. Execute only when prime's serial
browser slot is available; this launches the test browser, not the release
smoke, and does not touch unrelated Chrome instances:

```powershell
$diag = 'browser-widget-diag-' + (Get-Date -Format yyyyMMdd-HHmmss)
New-Item -ItemType Directory -Path $diag -ErrorAction Stop | Out-Null
$command = "flutter --verbose test --platform chrome --reporter expanded --file-reporter json:$diag/events.jsonl --timeout 30s test/widget_test.dart"
$p = Start-Process -FilePath $env:ComSpec -ArgumentList '/d', '/c', $command -WorkingDirectory (Get-Location).Path -RedirectStandardOutput "$diag/stdout.log" -RedirectStandardError "$diag/stderr.log" -PassThru -WindowStyle Hidden
if (-not $p.WaitForExit(90000)) {
  "Outer watchdog expired; owned runner PID $($p.Id)" | Set-Content "$diag/result.txt"
  taskkill.exe /PID $p.Id /T /F
} else {
  "Runner exit code $($p.ExitCode)" | Set-Content "$diag/result.txt"
}
```

Inspect the JSON events for suite loading versus test start/done, and the
verbose logs for the actual exception/iframe/connection stack. Compare
with a separate `--scope bootstrap` release-page result on the same
build. A runner that never reports a started test is not a passing test;
release-page success does not repair or certify the test runner. Do not
retry automatically or terminate unrelated browser PIDs.

## Complete current catalog manifest (2026-12-30)

The legacy pinned reference walkthrough above still uses the default
`python3 tool/audit_catalog_inventory.py` output (25 pinned upstream pages /
54 variant sources / 55 variant placements) for the frozen reference
comparison. The current Flutter Gallery browser walkthrough uses a separate
complete manifest generated from source:

```sh
python3 tool/audit_catalog_inventory.py --current-catalog > reference/catalog-browser-manifest-2026-12-30.json
```

`reference/catalog-browser-manifest-2026-12-30.json` records all **33 component
pages, 92 route placements (33 heroes + 59 variants), 71 distinct demo sources,
71 CLI recipe sources, 38 source-CLI items, 40 declared shader assets and 6
guide routes**. `browser_release_smoke.mjs --catalog-manifest <file>` accepts
both schemas: `catalog_browser_manifest/2` verifies every source asset against
its exact SHA-256 and the release build bytes, every CLI recipe/source/command
against `gallery_commands.json` and the generated Gallery command map, every
recipe shader against its packaged asset, and walks all 33 pages + 6 guides;
the legacy pinned schema keeps its 26-page comparison scope. Reports now also
carry `report.buildArtifactSha256` for `index.html`, `assets/FontManifest.json`,
`main.dart.js`, `main.dart.wasm`,
`main.dart.mjs`, `flutter_bootstrap.js` and `shiki_tokenize_worker.js` (all
seven required for a release smoke, `--allow-missing-build-artifacts` exists
only for non-release diagnostics). `--catalog-selected-pages` and
`--catalog-selected-variants` retry a subset while retaining the complete
33-page/92-placement manifest in the report (`selectedPages`/`selectedGuides`).
Desktop index readiness requires a visible catalog header node with real
top-bar geometry (StaticText/RootWebArea or legacy banner), then three
stable actual target-rectangle samples before the trusted click.
