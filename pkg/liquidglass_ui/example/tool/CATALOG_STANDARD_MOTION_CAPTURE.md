# Separate standard-motion diagnostic capture

The pinned Flutter 3.50 web engine's `semantics/semantics.dart:2893–2907`
sets `accessibilityFeatures.accessibleNavigation` to `semanticsEnabled`.
`platform_dispatcher.dart:1354–1373` separately maps browser reduced-motion
preference to `reduceMotion` and `disableAnimations`. Framework
`media_query.dart:317–324` inherits the accessibility flags. The package's
`liquid_accessible_motion.dart` and the docs' preview semantics deliberately
respect either `accessibleNavigation` or `disableAnimations`. Therefore the
existing AX-enabled functional matrix is not a standard-motion test. A CSS
`no-preference` override alone does not make it one. Do not disable semantics
after activating it, modify MediaQuery, alter the SDK, or force animation.

This optional web-only target runs the same `LiquidDocsApp` with a read-only
observer of the actual mounted `Live preview: <asset>` widget's render
geometry, theme, inherited MediaQuery, dispatcher flags and semantics status.
It does not mount a semantics handle, schedule a ticker, or expose an action.
It is a **distinct diagnostic build**, not the stock docs release; source-file
digests identify the supplied source, not independently verified served or
loaded binary bytes. RenderBox paint bounds and approximate ancestor clips
are not a raster or occlusion oracle. Element traversal and capture overhead
are intentional and not suitable for timing benchmarks.

## Future exclusive execution (not run as part of implementation)

Build in a fresh approved isolated stage with the pinned SDK and locked
dependencies; from `pkg/liquidglass_ui/example` use:

```powershell
flutter build web --release --no-pub --no-web-resources-cdn --target lib/docs_motion_observation_main.dart
```

Serve only that resulting build at an explicitly selected 127.0.0.1 URL in
an offline, dedicated fresh Chrome profile with a loopback remote debugging
port. Use normal public UI navigation in that tab (do not activate the
semantics placeholder or use a screen-reader session for this distinct
cohort). Preserve the accessibility matrix separately. Select a visible
demo detail, visually inspect its actual control and record CSS viewport
coordinates for a single ordinary click. Do not guess coordinates from an
AX-enabled capture. This tool attaches to exactly one matching tab and
does not launch, close or reconfigure the browser.

```powershell
node tool/catalog_standard_motion_capture.mjs --debug http://127.0.0.1:9222 --url http://127.0.0.1:8080/ --asset lib/catalog_variants/button_clear_demo.dart --source-root . --out D:/fresh-standard-motion-capture --seconds 4 --point X,Y
```

Replace `X,Y` with measured CSS coordinates. The recorder checks the actual
stage and clip before trusted CDP mouse input and fails closed if any
platform/framework accessibility flag is true or unknown, if browser
reduced-motion preference is active, or if the exact stage is ambiguous.
It retains a baseline PNG, each retained actual screencast PNG (bounded to
160 frames/128 MiB), CDP metadata, SHA-256, actual before/after page-clock
observations, and a page-clock interval around trusted input. A frame is
bracketed only by adjacent actual standard-policy samples with unchanged
stage/clip/theme/viewport, full physical PNG dimensions, and <=250 ms span.
No coordinate rounding, interpolation, or synthetic phase labels. Overflow,
runtime errors and insufficient changed post-input frames are partial.

This is an **observation**, not an exact optical-phase witness. PNG changes
may reflect foreground, idle motion or fallback. No actual source raster,
renderer identity/readiness, shared phase contract or exact shader phase is
available; no `motionEvidence` is emitted and strict comparator matching must
remain unavailable. The operator's browser/network isolation and build
custody are external prerequisites, not established by the attach-only tool.
The CSS pointer click is desktop-only; no touch/mobile equivalence is claimed.

Lightweight transport-contract checks (no browser):

```powershell
node --check tool/catalog_standard_motion_capture.mjs
node --test tool/catalog_standard_motion_capture_test.mjs
```
