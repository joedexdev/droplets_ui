# Measuring Gallery startup

Use a fresh local release directory for each build. Flutter chooses the renderer and the Dart entry. No placeholder or loading indicator counts as a rendered Gallery frame.

## Build

Install FontTools 4.69.1 in a Python environment. From the example directory, run the following commands.

```sh
flutter pub get --enforce-lockfile
flutter build web --release --wasm --no-web-resources-cdn --no-pub -t lib/main.dart
python3 -B tool/optimize_gallery.py build/web
python3 -B -m unittest discover -s tool -p test_optimize_gallery.py
```

The optimization step runs only on fresh build output. It inlines the generated loader, fingerprints the app URLs and queues low-priority fetches for fonts and initial shaders. It keeps the source fonts and their license files. The generated web font manifest uses smaller Cal Sans and Noto symbol files with content hashes. Geist and Geist Mono remain intact for text input, ligatures and code. The smaller fonts cover literal and escaped characters from the catalog and library, Latin letters and common punctuation. Add any dynamically generated symbols to the repertoire and check coverage before shipping new content. Native releases use the original fonts.

The optimizer creates two versioned directories under `v/` and configures Flutter's `assetBase` and `canvasKitBaseUrl`. Keep those directories when serving the build. Serve the versioned trees and fingerprinted Dart entry requests with `Cache-Control: public, max-age=86400, immutable`. Revalidate the HTML and unversioned program paths. With custom hosting, retain prior versioned assets for open tabs during deployment.

Use the same output for the browser smoke and upload. The smoke report binds the HTML and font manifest alongside the Dart entry files, bootstrap and syntax worker. Use `--require-wasm` for a Wasm check. Use `--hardware` when the measured renderer must be a hardware WebGL2 context.

## Compare

From the repository root, use Node with Playwright installed and set `CHROMIUM` to a Chrome executable. The benchmark accepts an output prefix, repetition count, download rate in decimal Mbps, latency in milliseconds and one or more build directories or HTTPS site roots. Use `0 0` to disable network emulation. The `br:` prefix models the host's precompressed Wasm responses for a local build. Unprefixed local builds use gzip.

```sh
node tool/gallery_startup.cjs result 4 10 80 "$OLD_WEB" "br:$NEW_WEB"
node tool/gallery_startup.cjs live 3 0 0 https://droplets.makerr.site/
```

The runner rotates build order and launches a fresh browser for each cold visit. The following reload uses the same profile. The `first` field is the Flutter first-frame event relative to navigation start. The `paint` field is the second browser animation callback after that event. It gives a consistent opportunity for presentation. Neither measure guarantees all controls have responded to input. Inspect the accompanying screenshots and use the separate interaction smoke for that.

Resource rows contain pathname, start and response-end milliseconds, transfer size and encoded body size. The transfer total covers completed resource and navigation entries at the observation point. Chromium includes estimated header bytes. Later network work is outside this window. An unexpected JavaScript fallback, software renderer, failed request or missing cross-origin isolation invalidates the run.

Use a new output prefix for every run. A navigation or frame timeout exits with a failure and writes `PREFIX.failure.json`. It records the build index, round, visit type, outstanding requests with elapsed times and completed paths. A partial results file may exist from previous rounds. Retain the failure record alongside it and disclose incomplete runs separately.

## Interrupted startup fonts

The optimizer puts a temporary fetch wrapper before Flutter's loader. It handles only the first GET for each exact, versioned font URL in the manifest. Normal requests can consume the preload or HTTP cache. A network failure, six seconds without headers, or four seconds without body progress triggers a retry that bypasses the cached response. The two possible retries wait 150 and 300 ms respectively. Each retry doubles both idle limits. The final attempt allows 24 seconds for headers and 16 seconds between chunks. HTTP error statuses pass through unchanged. A caller cancellation stops retries.

The wrapper restores the original fetch function when all listed fonts have been requested, Flutter delivers its first frame, or 60 seconds elapse. Requests already in progress can finish. Each font is buffered until the whole response arrives. This adds transient memory use and lets the loader retry a truncated body before Flutter receives it. Throttling that leaves a request completely idle beyond the thresholds can cause extra traffic. Persistent failures can still prevent startup.

With Playwright and its Chromium shell installed, run the fault tests from the example directory. Set CHROMIUM to use a different Chromium executable.

```sh
node --test tool/test_gallery_font_retry.mjs
```

The tests use shorter timers against a local HTTP fixture. For release timing, keep the production thresholds. Record intentional faults separately from healthy startup trials because the standard benchmark rejects failed requests.
