# Local glass cohesion

`LiquidGroup.merge` uses the existing bounded, five-shape smooth SDF renderer.
The original target is [Liquid Glass at `54339a3`](https://github.com/bilalgursen/liquid-glass/tree/54339a38f2c8df4fd52243ece1e813cc4eeeaa86).
The group owns passive optics. Native controls own input, focus and semantics;
the bridge never becomes an additional hit target.

## Default button attraction

The pinned [React engine](https://github.com/bilalgursen/liquid-glass/blob/54339a38f2c8df4fd52243ece1e813cc4eeeaa86/src/components/liquid-glass/engine.ts#L561-L599)
enables cohesion for button layers. Its [neighbor pass](https://github.com/bilalgursen/liquid-glass/blob/54339a38f2c8df4fd52243ece1e813cc4eeeaa86/src/components/liquid-glass/engine.ts#L2289-L2307)
ignores containment and keeps up to four neighbors. Reach is 1.2 times
the smaller resting height clamped to 2–6 px. Smooth union strength
eases from zero at full reach to full strength at half reach. A 4 px gap
softens normal capsules. A 2 px gap joins them. This concerns visual
bounds, so swelling or dragging can change the result without relayout.

On the controls branch, use an ordinary row in a retained scene.

```dart
LiquidScene(
  background: const ColoredBox(color: Color(0xff203040)),
  child: Center(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        LiquidButton(onPressed: create, child: const Text('Create')),
        LiquidButton(onPressed: add, child: const Text('Add')),
      ],
    ),
  ),
)
```

Set `buttonCohesion: false` on the scene for independent optics.
Use Row.spacing or Wrap.spacing. A separate spacer widget counts as a
foreign slot. Keep two to five compatible simple button or icon controls
directly under one Flex or single-run Wrap, optionally sized, padded or
centered. The nearest explicit group keeps its own policy. A plain row
without a retained source, active keyboard focus, high contrast, complex
foregrounds or unsupported geometry can paint independently.

React also includes action buttons and group shells across the page.
Flutter currently confines automatic pairing to local button layouts.
The existing shader uses one softness per connected component. Unequal
gaps, per-neighbor press-light transfer and cross-layout matching remain
parity work. `LiquidButtonGroup` is a single toolbar body.
`LiquidGroup.merge` remains available for deliberate wider unions and
explicit sources.

## Dragging neighboring buttons

The scene must be large enough for the controls, shadow and complete sampling
envelope. Native foreground/hit bounds remain stable during a pull. The glass
follows the pointer, joins compatible neighbors, then returns on release or
cancellation. Page movement beneath a held pointer is observed on existing
scheduled frames; holding still does not create an idle frame loop.

Connected components support up to five controls and multiple touches or
separate pairs. Clear and own-color edge glass retain member tints and press
origins. Own-color lighting is applied before the common rim. The resting
button height supplies optical scale even while a pulled body stretches.
Opaque neighbor registration follows the moving optical body for reflections.

The bounded automatic path requires:

- A shared retained source with a valid image and finite mapping.
- Direct registered controls in an eligible Row/Flex or one Wrap run, with
  only supported passive ancestors and no intervening retained layer/clip.
- Compatible capsule contours, aligned equal body heights and nonoverlapping
  native foreground bounds. The vertical resting path requires aligned
  centers and no exterior caster.
- Default edge optics and matching shadow settings. Resting members share
  one material. Moving members can carry distinct generic tints or
  `LiquidMaterial.tinted` own-color materials.
- Supported simple native Text/Icon foregrounds. The pull path allows custom
  sizing; arbitrary foreground paint, custom optics and independent contours
  remain outside its contract.

Without a compatible scene, during unsupported interactions, or when bounds,
source or shader validation fails, members retain their independent optics
and native input. High contrast bypasses shared optical shading. Multiple
Wrap runs, rotation/shear, cross-canvas merging and arbitrary descendant
capture are not accepted by this path. A source-free group does not establish
live optical fusion.

## Explicit image and registrations

For caller-owned layout, provide `outputSize`, `source` and `members`:

```dart
LiquidGroup.merge(
  outputSize: const Size(200, 100),
  source: LiquidImageSource(backdropImage),
  cohesion: 24,
  members: [
    LiquidGroupMergeMember(
      id: 'create', bounds: const Rect.fromLTWH(20, 26, 70, 48),
      child: TextButton(onPressed: create, child: const Text('Create')),
    ),
    LiquidGroupMergeMember(
      id: 'add', bounds: const Rect.fromLTWH(96, 26, 60, 48),
      child: TextButton(onPressed: add, child: const Icon(Icons.add)),
    ),
  ],
)
```

Use transparent foreground-only members. Bounds place both foregrounds and
optics. Image regions map to the complete output canvas; update the mapping
when the backdrop moves. The image stays caller-owned. The renderer retains
and disposes its own handle. Leave room for smooth extensions and AA; the
explicit output clips to its bounds.

Two through five registrations share one supported clear/frosted/own-color
edge material and quality. One registration can participate in optical
identity. Zero cohesion is a hard union. Foregrounds preserve normal Stack
paint and hit-test order. IDs are local and unique; registration order also
determines the SDF fold. Invalid or ambiguous geometry is rejected. Portable
widget tests may exercise a passive fallback rather than a compiled shader.

## Optical identity

`id` preserves a registered foreground element. Optional `glassId` preserves
optical geometry when the foreground is replaced. Supply unique, non-null
visual IDs in stable slot order to opt in. Ordinary retained controls also
accept `glassId`; a compatible single-control `LiquidGroup` can retain an
icon's last drawn geometry while replacing it with a plain `LiquidSearchBar`.
The search field needs its own caller-owned focus/controller and compatible
shadow-free styling. Focused editing restores independent optics.

Same-group compatible source epoch, style, quality and motion interpolate
actual measured rectangles. Retargeting starts from the last drawn geometry.
Changed ownership, missing/duplicate IDs, source replacement, unsupported
interactions, unavailable resources or reduced motion discard the history or
snap to a validated target. Native foregrounds immediately use destination
layout. No old widget, editing state or hit target is transferred.

The explicit path also requires stable output size, image handle and region.
Cross-group, cross-route and arbitrary nested identity remain outside this
contract. A rendered press/focus fallback clears history, so expanding a
search field after that interaction can snap rather than morph.

## Evidence and history

Portable tests cover fallback, geometry, native actions, focus, keyboard,
semantics and ownership. Native tests additionally require compiled shaders,
actual draw/suppression, bridge pixels, reflection mapping and interruption.
The combined Android theme suite passed 13 tests on December 13, including
six simultaneous mixed-color arrangements. See [STATUS](STATUS.md).

Geometry witnesses require an observed 20–80% intermediate state; a widened
observation window accommodates slower native scheduling. Normal-speed
source trajectories and performance remain separate measurements.

Earlier Wrap-height, density and real-clock sampling experiments are retained
in the pre-compaction report at `764897a` (historical archived revision 764897a0aeb48cd6f00337f30be3a0c71adf7755; source path docs/liquid-group-merge.md, not part of the public Git history).
Those fixes established actual equal-height bodies and explicit incompatible
48/56 px cases. Density itself is not a compatibility rule. No assertion was
removed to turn an unsupported arrangement into a passing optical merge.
