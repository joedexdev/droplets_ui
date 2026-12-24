# Controlled optical Sweep transition (candidate)

The original `LiquidSweepTransition(animation: ..., child: ...)` remains a
non-distorting gradient band / clip reveal. The additive
`LiquidSweepTransition.optical` is a narrower explicit post-turn adapter,
not automatic Navigator capture or a page-change orchestrator.

```dart
// Caller owns both real opaque composited viewport snapshots and preparation.
final lease = await PageSweepTextures.prepare(
  field: field,
  oldPage: outgoingImage, // optional; caller paints outgoing content if absent
  newPage: incomingImage,
  cancellation: PageSweepPreparation(),
);
// Keep the prepared lease alive while the transition is mounted.
final controller = AnimationController(
  vsync: vsync,
  duration: LiquidSweepTransition.opticalDuration(field),
);
// Place in tight constraints of Size(field.width, field.height).
LiquidSweepTransition.optical(
  animation: controller,
  field: field,
  textures: lease,
  child: incomingPage,
)
```

The caller must dispose the controller and prepared lease after removing or
replacing the transition. Preparation already clones the input images before
its first await. Dispose input handles when no other owner needs them.
The transition uses `PageWaveField.at` and the actual `LiquidSweepSurface`
with its sharp/near/far sampler sets, optical ownership and reference
decorations. No invented image, implicit screenshot or compositor binding.
The actual surface clones active texture handles and releases its old page
when the front clears; the caller retains the prepared lease for seeking.
Rewind across the clearing boundary replaces only the passive overlay and
reuses the live lease. Endpoints remove the overlay entirely; the live
incoming child remains at one element slot. A null/disposed/incompatible
lease, loose or mismatched viewport, or pending/failed program load chooses
the original non-distorting reveal. Optional precache loads the actual
prefilter and wave programs; it does not establish hardware support.

The actual wave's old-page cut is complemented to reveal incoming live
content, including when the passive overlay has not painted its first
frame. With a new-only lease, outgoing content is the caller's live layer
underneath. When two snapshots are present the existing surface paints
the old snapshot outside the cut. Freshness, opacity and content identity
are caller assertions. Neither path can sample arbitrary live route content.
Palette colors must be opaque sRGB; bandWidth is fallback-only because the
optical wave has a pinned physical width.

Normalized progress maps to 3120ms edge or 3930ms radial wave duration
(`PageWaveField.duration`); reversal/seek samples the same actual field.
This is the post-turn phase of pinned glass-sweep.ts:656–746, 904–941 at
54339a38f2c8df4fd52243ece1e813cc4eeeaa86. The Action demo prepares a
single-page lease and uses the same surface because it has no turn callback.
`PageSweepController` is a separate monotonic work/strike/turn lifecycle;
do not drive it backward with an animation. For the full work/gather/turn
sequence use that controller and a caller-owned capture/preparation adapter.
This transition does not invent or retry an async page change.

As with the original constructor, incoming input, focus and semantics are
excluded until completion; outgoing input/barriers remain the caller or
Navigator's responsibility. Reduced motion reveals immediately at any
positive progress; at zero the incoming page stays hidden. No extra ticker,
capture, route or global input handler. Upstream early old-page release on
input is not an automatic feature of this narrower transition.

Candidate executable tests:

- [Public fallback and pinned wave timing](../pkg/liquidglass_ui/test/api/sweep_optical_transition_test.dart)
- [Native optical pixels, rewind, lease and input lifecycle](../pkg/liquidglass_ui/example/integration_test/sweep_transition_native_test.dart)
- [Existing fallback route semantics](../pkg/liquidglass_ui/test/liquid_sweep_transition_test.dart)

The new tests are not yet executed. Arbitrary route capture, capture freshness
verification, asynchronous work/route orchestration and platform capability
acceptance remain separate requirements.
