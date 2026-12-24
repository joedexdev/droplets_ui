# Pinned documentation reference capture (actual site, not parity)

## Subsequent executed recovery (2026-12-09)

The separate expanded exact-pin site, built with frozen pnpm 10.8.1 and the
visibility-only source change, passed the 58-page static verifier. Its build
digest is `97bdb6c58825a4ef9ed162d8a52429d337468c2280abb89fbf71abc95c1c3cd6`.
All four hardware cohorts captured 100 route visits, 220 placements and 1,088
PNG files (182,938,196 bytes), with verified source/PNG custody. Four colored
slider interactions initially timed out despite actual held value 85; four
static Card examples were explicitly classified passive. A focused release
diagnostic retained native value 85 at release and timeout. The actual locked
UI SDK core `dist/components/slider/slider.js` sets `type: "range"` and
deliberately omits `aria-valuenow`, since the native input supplies the value.
Recovery now requires a unique scoped native range input, exact live value,
and exact `aria-valuetext` (Blue 85, Pink 15), including before/after PNG
witnesses. No interaction value or acceptance threshold was relaxed.
The subsequent two `--hardware` recovery jobs passed all four missing
placements, leaving 100/100 routes and 220/220 accepted placement witnesses.
The original partial manifest, diagnostic, build log, visibility diff and
both recovery manifests are archived in
`reference/results/performance-milestone/rc1-validation/reference-site-expanded-1/`.
The recovered index SHA-256 is
`a5c8d0b20a0d0db6cf5720863aac43756a49d42e80295dae23968e88b3cef132`.
Raw PNGs and full runs remain on D:. Canonical and expanded build provenance
remain separate; capture completeness is not optical or motion equivalence.

Canonical light capture custody is complete: 50/50 route visits and 72/72
placements. The merged index is `reference/results/performance-milestone/rc1-validation/canonical-light-coverage-3.json`,
SHA-256 `0d1ccc4461a2574e5e59966d98cfdf7295dce61892ecb0409240062bb4219039`.
Original PNGs and all attempted manifests remain on D: in the isolated
`liquid-reference-pinned-54339a38` tree. Recovery used the unchanged static
build digest `6b8ebbdcccde5974f506ec034ccd39fc27ffbcb27941a313eb69e2028b9e0d77`.
The optional `--hardware` mode records actual browser GPU identity and rejects
software renderers. AMD Radeon Vega 8 / D3D11 recovered Toast, Mirror and Sweep
at full physical DPR 2. A first Mirror attempt did not bracket success;
the subsequent runner waits for two actual success-state observations before
the existing capture-state checks. No application clock or state was injected.
Two experimental `--transient-cast` Toast attempts produced CSS-resolution
frames and were rejected; they are diagnostic evidence only, not upscaled
substitutes. The mixed software/hardware light index does not certify optical
equivalence. Canonical dark subsequently completed 50/50 routes and 72/72
placements, with 364 verified PNGs and 72 recorded interactions. Its manifest
SHA-256 is `18631ba3faff5668b397af05b3ae2b629a72f20df1fa1b11ab1b118a748d5d4c`;
merged index `canonical-dark-coverage-1.json` has SHA-256
`4bd1126fd3e56b3468e836ec3c3a60822033f7944d1acbada228eef4920111df`.
Both indexes are archived under the RC1 validation directory; the dark PNGs
are retained on D:. Expanded coverage is a separate requirement. Neither
reference capture coverage nor a browser GPU identity proves matched Flutter
rendering, nonfallback shaders, or sustained performance.

## Read-only audit

Pinned checkout: `.research/original` at
`54339a38f2c8df4fd52243ece1e813cc4eeeaa86` (tracked tree clean).
The source of truth is `src/docs/content.ts`; the live preview imports
the exact TSX file through `src/docs/demos.ts` and shows that file in
its Code tab. `src/site/doc-page.tsx:324–343` deliberately filters
Examples sections. Do not treat the 54-file inventory as proof that all
54 are on the public site.

The new runner's actual read-only `--plan` execution reported:

| Scope | Count |
|---|---:|
| Documentation routes | 25 |
| Component routes | 21 |
| Guides (Introduction, Installation, Building a screen, For AI agents) | 4 |
| Source preview placements | 55 |
| Unique TSX demos | 54 |
| Public preview placements | 36 |
| Public unique demos | 35 |
| Hidden source demo placements | 19 |

`glass-button-group-basic` occurs in both Button Group and Menu. Capture
both placements; their surrounding page and scroll contexts differ.

| Component route | Public placements | Hidden |
|---|---:|---:|
| button | 2 | 5 |
| action-button | 1 | 1 |
| tabs | 2 | 1 |
| badge | 1 | 6 |
| slide-to-confirm | 2 | 0 |
| card | 1 | 1 |
| slider | 1 | 1 |
| switch | 1 | 1 |
| checkbox | 1 | 1 |
| select | 1 | 0 |
| button-group | 1 | 2 |
| dropdown-menu | 3 | 0 |
| popover | 1 | 0 |
| menu | 4 | 0 |
| search | 1 | 0 |
| input | 1 | 0 |
| dialog | 4 | 0 |
| accordion | 2 | 0 |
| toast | 3 | 0 |
| date-reel | 1 | 0 |
| sweep | 2 | 0 |

The hidden files are button tinted/link/scrim/corners/pull, Action reset,
Tabs icons, Badge colors/palette/product/dock/tint/inline, Card widgets,
Slider colors, Switch colors, Checkbox colors, and Button Group split
and vertical. They exist in the pinned source and Markdown, not as
currently rendered public preview tabs. The extra Flutter Range Slider
is not a separate upstream docs route.

## Host constraints observed during suite 8

- Windows, Node v22.23.5 and built-in WebSocket available; npm 12.0.2.
  `corepack.cmd` present; pnpm not on PATH. Installed Chrome exists at
  `C:/Program Files/Google/Chrome/Application/chrome.exe`.
- C: had only about **603 MiB free** (later read 630,128,640 bytes).
  D: had about **299 GiB free** (321,082,744,832 bytes).
  Use D: for an isolated source copy, package store, temp/cache, build,
  capture output and Chrome profile. Do not consume C: with an install
  or browser-profile churn while native tests run.
- The pinned checkout has no `node_modules`, `.output/public`, or
  `dist`. No installed dependency tree or locally built interactive site
  was available to capture. No build, install, browser launch, or network
  dependency fetch was performed by this audit.
- `package.json` declares pnpm@10.8.1; use that version and the committed
  lock, not a new npm lock or the moving "latest" dependency ranges.
  The lock resolves React 19.2.8, Vite 8.2.1, UI SDK core/react
  0.1.0-beta.13, TypeScript 7.0.2, and a named Nitro nightly.
  `pnpm-workspace.yaml` permits esbuild's platform install.
  Registry/package availability and package-manager compatibility were
  not tested. Do not silently bypass a failed frozen install, update
  dependencies, or substitute a different UI SDK.
- `vite.config.ts` prerenders the actual bilingual site with TanStack
  Start/Nitro into `.output/public` (extensionless routes backed by
  `docs/button.html`, not SPA fallback). The build also generates AI
  files/registry/Markdown; the package build invokes
  `scripts/verify-static-build.mjs` to reject SSR error markers.
  That is why building directly in the evidence checkout is undesirable.

## After prime explicitly releases the heavy-work freeze

The following are instructions for a future serial run, not commands
executed in this audit. Use a unique D: directory that does not exist
yet. Preserve the original checkout. A build is a dependency-execution
step, so use the pinned lock and normal approved package scripts only.

PowerShell (run from the project root; check each exit code):

```powershell
$root = (Get-Location).Path
$pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86'
$run = 'D:\liquid-reference-pinned-54339a38'
if (Test-Path -LiteralPath $run) { throw 'Choose a new run directory' }
New-Item -ItemType Directory -Path $run | Out-Null
$env:COREPACK_HOME = Join-Path $run 'corepack'
$env:TEMP = Join-Path $run 'temp'
$env:TMP = $env:TEMP
$env:npm_config_cache = Join-Path $run 'npm-cache'
New-Item -ItemType Directory -Path $env:TEMP | Out-Null
git clone --local --no-hardlinks "$root\.research\original" "$run\public-source"
if ($LASTEXITCODE) { throw 'Local clone failed' }
Set-Location "$run\public-source"
git checkout --detach $pin
if ($LASTEXITCODE -or ((git rev-parse HEAD).Trim() -ne $pin)) { throw 'Pin verification failed' }
git status --short
corepack pnpm --version # must report 10.8.1; stop if not
corepack pnpm install --frozen-lockfile --store-dir "$run\pnpm-store"
if ($LASTEXITCODE) { throw 'Frozen dependency installation failed' }
corepack pnpm run build
if ($LASTEXITCODE) { throw 'Pinned site build failed' }
git status --short # record any generated changes; never copy back
Set-Location $root
node --experimental-strip-types tool/reference_capture/reference_docs_capture.mjs --site "$run\public-source\.output\public" --out "$run\public-desktop-button" --page button --viewport desktop --assets offline
```

Inspect the button pilot report and actual PNGs before launching the full
serial matrix. If Corepack cannot resolve pnpm@10.8.1, the pinned lock is
incompatible, or build fails due a missing dependency/SSR issue, retain
the exact error and stop. A live public URL is not a substitute for the
pinned build. Alternatively start the pinned dev server in the isolated
copy (`corepack pnpm run dev`), record its actual loopback port and use
`--origin http://127.0.0.1:<port>`; the runner never starts the dev
server or installs its dependencies. Its manifest labels this as
caller-attested dev provenance.

**Canonical public full matrix** (two viewports, light by default):
```powershell
node --experimental-strip-types tool/reference_capture/reference_docs_capture.mjs --site "$run\public-source\.output\public" --out "$run\public-light" --viewport all --theme light --assets fonts
```

The same command with a fresh output directory and `--theme dark`
collects dark separately. Default `--assets offline` blocks every
external request. `--assets fonts` permits only HTTPS fonts.googleapis.com
and fonts.gstatic.com so the site can load Cal Sans, Geist and Geist Mono.
The site also requests analytics, GitHub stars and GitHub avatars; those
remain blocked and are reported. Offline captures can have fallback
fonts/avatars. Live Google font bytes and current-date demos are not
pinned by Git, so record their observed availability and do not call
the whole image bit-reproducible. CDP sets locale en-US/timezone UTC and
theme, not a fake date or animation clock.

### Hidden-demo source-reference expansion, explicitly noncanonical

Only after approval and after the canonical capture, create a **second**
isolated clone from the same commit on D:. In that copy only, change the
one literal `const EXAMPLES_HIDDEN = true` to
`const EXAMPLES_HIDDEN = false` in `src/site/doc-page.tsx`; verify the
diff contains precisely that intentional line before building. Use the
same frozen lock, store, Node/Chrome and build verification. Do not
modify the original pinned checkout, canonical build, or Flutter code.

The alternate build still executes the original 54 demo modules and
original Preview layout/engine. It deliberately expands the hidden
Examples sections and is **not the public site's actual composition**.
Capture it into a new directory:

```powershell
node --experimental-strip-types tool/reference_capture/reference_docs_capture.mjs --site "$run\expanded-source\.output\public" --out "$run\expanded-light" --expanded --viewport all --theme light --assets fonts
```

Retain its exact one-line diff/build logs as provenance. The runner
checks the live per-page preview inventory (36 canonical or 55 expanded)
and verifies each visited demo's displayed Code tab text against its
committed source. It rejects visibility mismatches rather than
manufacturing hidden demos. The static build tree receives a digest.
This is useful evidence but not a cryptographic attestation of every
compiled module; preserve the actual build commands/diffs.

## What the runner collects and what it does not prove

### Frozen Flutter validation and catalog evidence (2026-12-09)

For a validation-inclusive snapshot staged with `prepare_flutter_docs.py`,
the Windows serial gate runner verifies the exact staged file hashes before
and after each command and stops on the first failed gate. It records command
arguments, raw logs, exit codes and log digests in a new D: evidence directory.
Run only after the browser/native build slot is free:

```powershell
$r = 'D:\liquid-reference-pinned-54339a38'
powershell -NoProfile -File tool/reference_capture/validate_flutter_snapshot.ps1 `
  -Snapshot "$r\flutter-integrated-source-5" `
  -OutputDirectory "$r\source5-focused-validation-1" -Mode focused
```

`integrated` executes both analyzers, complete portable/example suites and
the combined Windows native suite with all three real optical defines.
`release` builds the standalone offline-resource docs target. Each mode uses
offline lock enforcement and requires a fresh evidence directory. A focused
pass is not an integrated pass. A release compilation is not runtime parity.

The browser runner can consume the exact staged source rather than mutable
live sources. For the corresponding compiled snapshot and inventory:

```powershell
node pkg/liquidglass_ui/example/tool/browser_release_smoke.mjs `
  --build "$r\flutter-integrated-source-5\liquidglass_ui\example\build\docs-web" `
  --source-root "$r\flutter-integrated-source-5\liquidglass_ui\example" `
  --source-identity "$r\flutter-integrated-source-5\source-identity.json" `
  --out "$r\source5-catalog-button-1" --scope catalog --viewport all `
  --catalog-manifest "$r\catalog-inventory-5.json" --catalog-page button `
  --catalog-variant glass-button-clear,glass-button-props --catalog-code `
  --catalog-interactions --hardware --timeout-seconds 300
```

`--catalog-theme dark` selects the dark cohort. `--catalog-continue` retains
failed catalog steps and their actual screenshots, recovers through real
navigation, and continues independent placements; it never makes the failed
run pass. Actual stage semantics/DOM bounds bracket screenshots when observable;
unobserved optical source digests, phases and renderer readiness remain unknown.
Use `compare_catalog_evidence.py` for provenance-aware review, not arbitrary
pixel crops. See [the comparison contract](CATALOG_EVIDENCE_COMPARISON.md).

These commands describe the new tooling; until executed, they are not test or
performance results.

### Executed production build and Button pilot (2026-12-09)

The isolated canonical clone at `D:\liquid-reference-pinned-54339a38\public-source`
was built with exact pin, pnpm 10.8.1 and frozen lock; all 226 packages
resolved and the upstream verifier reported 58 static pages OK, exit 0.
Generated changes were confined to that clone (routeTree.gen.ts and two
generated skill reference Markdown files). The original tracked checkout
remains the reference authority. The actual desktop light Button pilot
exited 0: two planned and two captured public previews, two interactions
recorded, zero capture errors. Evidence copied into
`reference/results/performance-milestone/rc1-validation/reference-site-pilot-1/`
with verified matching file hashes; includes build log, manifest and five
PNG screenshots. The pilot uses offline assets, so missing external font
or avatar bytes are not assumed equivalent. Full desktop/mobile and
expanded-hidden captures remain outstanding.

`reference_docs_capture.mjs` uses one owned Chrome process/profile,
one page CDP socket and sequential navigation. No third-party automation
dependency, global browser state, direct React state injection, forced
renderer-ready attributes, screenshot synthesis or animation freezing.
It captures actual viewport PNGs via Page.captureScreenshot, with
scroll positions, browser timestamps, stage bounds and visible fraction.
Tall previews have bounded viewport tiles rather than a fake
capture-beyond-viewport rendering. Each guide has a page top and up to
16 real heading checkpoints. Every rendered component preview gets a
Code-tab source verification and idle frame.

The interaction recipe inventory is printed by `--plan`. It includes
real CDP pointer/touch, held press, horizontal drag, keyboard Escape,
text insertion, selected options, dialog/menu opening, action
pending/success/reset/error, toast arrival/stack/promise, Sweep band
observation, Date Reel button and animated Card samples. Recipes are
scoped to source-audited controls; absent or ambiguous controls are
recorded as blocked, not replaced with arbitrary clicks. Some static
palette/prop/Badge/Card variants have no audited interaction recipe and
receive idle evidence only. A click and screenshot alone is recorded
as input-and-frame, not a behavioral pass. Specific recipes also check
scoped DOM/ARIA witnesses. A Sweep band marker proves the observed
transition element, not that the WebGL2 path instead of its fallback
rendered correct pixels. Real-time motion frame offsets vary with
capture load; do not mistake them for exact animation-phase ground truth.

The manifest records source and PNG SHA256, browser version, route
inventory, source-check results, CDP input outcomes, actual DOM state,
canvas sizes, shared-engine `data-glass-ready` marker counts when present,
fonts, network failures, errors and coverage. Independent-renderer
canvas presence alone is explicitly unverified. Use the screenshots
for human inspection and subsequent matched-frame Flutter comparison,
never as a claim of visual, interaction, optical, timing, accessibility,
or performance parity.

Default bounds: desktop 1200×900 DPR 1; mobile 393×852 DPR 2 with touch
emulation; 1,800-second global deadline; 512 MiB PNG cap and initial
512 MiB additional free-space reservation for isolated browser scratch.
The latter is a reservation, not an exact runtime memory/disk cap.
The output directory must be new and separate from the source/build.
Use `--page <slug>`, `--demo <id>`, `--viewport desktop|mobile`,
`--static-only`, `--max-mib <N>`, `--timeout-seconds <N>` to narrow.
Every failure is retained in the manifest and partial capture exits
nonzero. No native suite should run concurrently with this browser job.

## Validation performed under freeze

```powershell
node --check tool/reference_capture/reference_docs_capture.mjs
node --experimental-strip-types tool/reference_capture/reference_docs_capture.mjs --plan
```

Both succeeded. The plan independently enumerated 25 routes, 21
components, 54 unique source demos, 55 placements, 35 public unique
demos, 36 public placements and 19 hidden placements. No actual site
screenshots or interaction results exist from this task yet: there was
no local built site and the running native regression freeze prohibited
a build/browser run. Runtime selector compatibility and capture
throughput therefore remain unverified.
