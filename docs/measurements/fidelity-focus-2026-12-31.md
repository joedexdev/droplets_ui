# Fidelity and component-cost focus — 2026-12-31

Status: implementation and verification in progress; no new performance or parity claim.

Baseline public commit: 4ed7923832755cbf96a52f7f506a3d6dcdf2eb59 (published dev.3 runtime). Upstream HEAD checked unchanged at 64e81488d06060c6e5d3a4625a25d8fcf31afc0b. Immutable all-59-demo audit build and paired light/dark resting captures are retained under PRIVATE build/fidelity-06. Final capture/benchmark identities will be reported separately.

The previous matched benchmarks prioritize vertical Tabs and floating-bar interaction cost. Source review also identified a missing hybrid resting face in Slide-to-confirm, and documented Carousel long-jump/loop, idle mutation, edge fade and release-motion gaps. Changes must preserve caller ownership, reduced motion, high contrast, native input and animation continuity.

Final catalog acceptance requires one final build and manifest for all four desktop/mobile × light/dark cohorts: 33 component pages, six guides, 92 placements, real state-witnessed interaction, 59 variant source-copy/return checks and no runtime/blocked external errors. Previous two-build light evidence stays historical. No ETA grants permission to overlap functional Chrome work with isolated performance runs.

## Implementation checkpoint

Tabs/floating bars: isolated static control/background/shadow subtrees from lens-frame notifications; cached immutable shadow lists and text metrics; avoided repeated external-geometry validation and precache work. Focused core/example tests pass. These are widget-work results, not measured browser CPU gains.

Slide source review confirms default hybrid resting face plus a continuous face-share/clear-lens blend and source WHITEN spring; the current port instead uses white resting tint. A continuous blend is being implemented using the reserved face-uniform slot, with unchanged behavior required for existing full-share callers. No final parity result yet.

## Review checkpoint

The floating bar now uses the source 0.25 coverage threshold for selected ink and a cached, clipped, magnified accent foreground. Pixel tests cover its clipping, semantics, invalidation and reuse; exact non-linear rim curl remains separately scoped. Root review corrected source hairline cap/share ordering and prevented the face Gaussian blur from leaking into partial-whitening clear optics. A separate source timing mismatch was found: the first Slide hint must occur after 4200ms rather than the previous 1800ms. That timing fix and the final Carousel release/fade review are in progress. Final single-build catalog and isolated CPU acceptance have not started; no new measurements are claimed.

## Validation checkpoint

The immutable dev.3 light baseline completed all 59 pairs; both six-recipe motion baselines completed. Dark resting capture is in progress. Basic Tabs baseline images expose a flat/short bar and different counter grouping; this source geometry/material mismatch is being corrected. Carousel loop closure is authorized to use a small logical controller with keyed physical page rotation, preserving exactly one live stateful/semantic instance per item. Continuous Slide shimmer is restored rather than omitted for zero-frame idle assertions; source-mask geometry and held-lens sampling remain under review. No final single-build or speedup claim is made.

## Reference readiness correction

All 59 light pairs were captured, but this is not 59 accepted shader-ready pairs: the current marker policy reports 51 passed, two source Slide fallbacks and six custom-canvas cases with unknown readiness. Raw scores remain diagnostic. The scorer now annotates captureReadiness and prevents a zero-error fallback pair from being mistaken for accepted reference evidence. Source Slide draw-marker/clock investigation is in progress before its optical comparisons can be used.

## Integrated candidate and independent review

The logical Carousel API is integrated in public candidate `18e0dcc` and the PRIVATE research mirror. The source-derived continuous Slide shimmer, hybrid face blend, Basic Tabs composition, and floating-bar foreground changes are included. All-59-demo Wasm and JavaScript audit builds compile. Full source gates are running; this is not release acceptance.

The corrected full baseline captures contain 57 ready reference demos and two fallback Carousel demos per theme. Their scores are diagnostic until the reference-readiness investigation is resolved. The capture driver and screenshot/readiness receipts are frozen and hash bound.

Independent Helium review found small-count viewport coverage, in-flight retarget continuity, stale scroll flags after controller replacement, premature ballistic captures, rotation-coordinate continuity, callback deduplication, control rebuild cost, capture retry/suppression, and scroll semantics issues in Carousel. These findings are being fixed with focused regression tests before final build/catalog/performance acceptance. Existing live Gallery and published packages remain dev.3.

## Regression checkpoint

Public candidate core suite: 642 passed. Public example suite: 144 passed, one workspace test timed out because it waited for the intentionally continuous Slide shimmer to stop. The corrected test uses bounded frames and retains selection/navigation assertions; both workspace tests pass. PRIVATE mirror failures were traced to the public shader asset prefix accidentally retained during mirroring; corrected to `packages/liquid_ui`, with all 16 edge tests passing. The complete PRIVATE gate is rerunning. Optional GPU package: analysis clean, 43 tests passed after enforcing its dependency lock. These checks precede the independent-review Carousel corrections and must not be presented as final release acceptance.
