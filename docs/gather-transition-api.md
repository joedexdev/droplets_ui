# Controlled optical Gather transition (candidate)

PRD §4.3 / CMP-16 requires Gather and Sweep with standard animation and
route-safe lifecycle. The new public `LiquidGatherTransition` provides the
explicit-source controlled Gather path only. It is not automatic capture or
a replacement for Navigator route ownership.

```dart
LiquidGatherTransition(
  animation: controller,
  field: field,
  source: LiquidGatherTransitionSource(
    image: LiquidImageSource(snapshot),
    metadata: captureMetadata,
  ),
  child: page,
)
```

The caller-owned `Animation<double>` uses normalized progress over
`LiquidGatherTransition.referenceDuration` (1460ms). Configure that duration
for reference timing. The transition uses `PageGatherFrame.at` verbatim:
360ms lean, 220ms release, 1100ms ripple overlapping release, from upstream
`glass-gather.ts:514–529`, pinned 54339a38f2c8df4fd52243ece1e813cc4eeeaa86.
At 0 and 1 the optical overlay is absent; reverse and seek retrace the same
field without a new ticker, velocity reset, or independent animation.

Supply a fresh complete viewport snapshot and `PageOpticalSource` metadata
with a caller-generated identity, logical viewport dimensions and actual
backing image dimensions (including any padding outside the selected image
region). A crop maps to the full viewport. The transition retains its own
image handle on mount/update; the caller can release the original after
that point, but must supply a live handle for a different image. Capture
identity/freshness are caller assertions, not verified by the transition.
No arbitrary page capture, global resource registry or fake live source.

The real `LiquidGatherSurface` paints a passive explicit-sampler shader over
one stable live foreground. Missing source, incompatible dimensions/crop,
nonmatching constraints, disabled or reduced motion, and shader failure
leave the actual foreground unchanged. Nonfinite animation progress is
rejected when rendering is enabled; overshooting endpoints show the child.
Optional `precache()` loads the actual shader asset and propagates load
failure; this is not a GPU capability attestation. The retained surface
uses bilinear taps, not the upstream custom mip chain.

The overlay owns neither input, semantics nor focus. Route callers must
manage source acquisition, freshness, navigation and input ownership;
cross-route capture, async work orchestration and optical Sweep transition
integration remain outside this increment.

Candidate tests (not run during serial freeze):

- Package `test/api/gather_transition_test.dart`: pinned phases, forward/
  reverse/seek, handle replacement/release, mismatched source/layout,
  reduced/disabled motion, stable child/focus/hits and caller animation.
- Example `integration_test/gather_transition_native_test.dart`: real
  shader output on asymmetric source, nonidentity thresholds, exact
  repeated-progress pixels, zero/reduced/absent-source fallback and stable
  foreground. This is pixel evidence when executed, not GPU timing.
