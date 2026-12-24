# Isolated standard-motion observation

This is a separate diagnostic target, not the production release catalog or
the accessibility-enabled functional matrix. It is available to the calling
agent through an ordinary stdin/stdout CLI, so no person needs to navigate
Chrome. Do not run simultaneously with other SDK or browser acceptance work.
Use the exact reviewed/frozen candidate selected for the functional matrix.

## 1. Prepare source and build (exclusive SDK slot)

From the repository root, set the actual frozen identity and pinned Flutter
SDK paths, and use fresh sibling directories on D: throughout. Example
variables below are placeholders for the selected immutable candidate.

```powershell
$base = 'D:/liquid-reference-pinned-54339a38'
$identity = "$base/SELECTED-CANDIDATE/source-identity.json"
$stage = "$base/SELECTED-CANDIDATE-standard-motion-stage-1"
$prep = "$base/SELECTED-CANDIDATE-standard-motion-preparation-1"
$sdk = "$base/sdk-3.50.0/flutter"
$flutter = Join-Path $sdk 'bin/flutter.bat'
python -B tool/reference_capture/prepare_flutter_docs.py --validation --from-identity $identity --out $stage
```

Resolve the copied stage's dependencies with the pinned SDK, offline and
lock-enforced, before preparing. Check each exit code before continuing:

```powershell
Push-Location "$stage/liquidglass_ui"
try {
  & $flutter pub get --offline --enforce-lockfile
  if ($LASTEXITCODE -ne 0) { throw 'Package resolution failed' }
  Push-Location example
  try {
    & $flutter pub get --offline --enforce-lockfile
    if ($LASTEXITCODE -ne 0) { throw 'Example resolution failed' }
  } finally { Pop-Location }
} finally { Pop-Location }
python -B tool/reference_capture/prepare_standard_motion_build.py prepare --source-identity "$stage/source-identity.json" --sdk $sdk --out $prep
```

The helper checks the frozen authored inventory and lock, actual SDK Git HEAD,
engine/Dart stamps and machine version, captures the actual resolved closure
before/after, and runs exactly `build web --release --no-web-resources-cdn
--no-pub --target lib/docs_motion_observation_main.dart --output
build/docs-standard-motion-web`. It never overwrites a diagnostic build or
stock release. It retains the exact command, exits, logs, resolved closure
transition, helper script hashes and complete build tree with member hashes; failures after
initialization retain a partial preparation report. The copied source root
must include the frozen diagnostic target and capture recorder. A standalone
`verify --preparation <path>` mode checks current bytes without rebuilding.

## 2. Start the isolated launcher (exclusive browser slot)

```powershell
node tool/reference_capture/launch_standard_motion.mjs --preparation "$prep/preparation.json" --browser 'C:/Program Files/Google/Chrome/Application/chrome.exe' --out "$base/SELECTED-CANDIDATE-standard-motion-observations-1" --width 1280 --height 900 --timeout 900
```

Use a process with writable stdin (e.g. an owned terminal session with
continuation ID). Wait for `READY`, then send `shot` plus newline. It prints
the screenshot ID, absolute PNG path, physical dimensions and actual CSS
viewport/DPR. Inspect that image using the local image viewer. Choose the
visible public UI control from the actual image and divide its physical
pixel coordinates by the actual DPR to obtain CSS coordinates. The launcher
does not guess positions or extract controls from the AX tree. For every
new click or wheel event, first take and inspect a new `shot`.

Commands (literal `ID`, `X`, `Y`, `DY`, `ASSET`, `SECONDS` below must be
replaced with observed values):

| stdin command | Effect |
|---|---|
| `shot` | Retain viewport PNG and actual dimensions, URL and browser motion preference. |
| `click ID X Y` | Ordinary CDP mouse move, press and release on the observed UI. |
| `scroll ID X Y DY` | Ordinary wheel event, bounded to ±1200 CSS pixels. |
| `capture ID ASSET X Y SECONDS` | Run the **frozen** recorder on the selected visible demo (1–8 seconds, one trusted click). |
| `done` | Finish and close owned browser; success requires at least one complete capture and no recorded command/runtime/page-request failures. |

For example, navigate via the catalog list, choose a detail/variant, then
inspect its visible control before `capture`. The asset argument is its
actual frozen `lib/catalog_demos/...dart`, `lib/catalog_variants/...dart` or
`lib/catalog_remaining_variants/...dart` path. A new `shot` is required after
each navigation/scroll/capture command, and expires after 180 seconds.
Each session is bounded to 200 commands, 100 navigation screenshots/256 MiB,
16 recorder captures and the selected 60–1800 second deadline. The recorder
has its own 160-frame/128 MiB retained-frame cap per capture.
The capture tool independently checks the selected stage, clipping and
all actual standard-motion policy flags. Never activate the accessibility
placeholder, use AX activation, override reduced motion or force semantics.
If semantics or platform policy is not standard, preserve the failure.

The launcher verifies preparation, source, dependency and build tree bytes
before and after the session. It serves only hash-matching manifested files
on an ephemeral 127.0.0.1 port and uses an owned fresh Chrome profile, ephemeral
CDP port, rejecting proxy, hostname resolver restrictions and restrictive
CSP; requests outside that scope cannot be served by its HTTP server. This
is browser-level isolation, not an independently verified OS network sandbox.
No media, renderer, DPR or animation overrides are applied. The requested
window size is not evidence of the actual CSS viewport; the screenshot and
recorder witness the latter. This CLI is desktop mouse-only.

`launcher-report.json` retains pre/post verification output hashes, source
and build identities, Chrome identity/flags, served hashes, denied/external
requests, every screenshot and input command, capture process exits and
recorder-report hashes. Each capture is a new directory, including any
partial output. A failed command is retained, and a later successful one
does not change the overall partial status. EOF, interruption and deadline
expiry are partial. Cleanup is scoped to the owned Chrome process using CDP
close and bounded PID tree fallback; descendants are not independently
certified absent after root exit. The profile remains for evidence. Inspect
cleanup status before opening another browser.

`standard-motion-observations-retained` means only that standard-policy
observations were retained by the separately instrumented build. The
unchanged recorder checks real Flutter platform/MediaQuery flags, exact
stage, browser policy, physical screenshot dimensions, timestamp bracketing
and changed post-input frames. It cannot establish nonfallback renderer
identity, source raster, exact optical phase, motion parity, or a performance
measurement. No `motionEvidence` is generated for the strict comparator.
The screenshot-token mechanism proves the retained recent viewport and
input coordinates, not that the operator interpreted the target correctly;
that remains an explicit visual review step.

## Lightweight validation

```powershell
node --check tool/reference_capture/launch_standard_motion.mjs
node --test tool/reference_capture/launch_standard_motion_test.mjs pkg/liquidglass_ui/example/tool/catalog_standard_motion_capture_test.mjs
python -B -m unittest discover -s tool/reference_capture -p test_prepare_standard_motion_build.py
```

These are synthetic custody/transport/policy tests only. This implementation
has not run Chrome, Flutter, a diagnostic build, or an actual capture.
