# Upstream Parity Matrix

Reference upstream: `bilalgursen/liquid-glass` pinned at
`54339a38f2c8df4fd52243ece1e813cc4eeeaa86` (see
`reference/upstream_manifest.json`; live docs at
`https://liquidglass.onemorethink.dev/docs`). Paths below are relative to
`src/components/liquid-glass` in the pinned repository.

Updated 2026-12-12. This matrix describes the implemented features.
For actual paired image coverage, residual differences and review priorities,
see the [visual audit](visual-audit.md). See
[STATUS.md](STATUS.md) and
[fidelity-overhaul-status.md](fidelity-overhaul-status.md) for current test and
browser verification scope.

## Component Parity Status

| Upstream source | Flutter public API | Current status (2026-12-10) |
| --- | --- | --- |
| `engine.ts`, `glass-layer.tsx` | `LiquidSurface`, `LiquidScene`, `LiquidMaterial`, `LiquidOptics` | **Implemented and optimized.** Calibrated edge/radial/bezel refraction, combined press + reflection shaders, `0.3px` glass hairline, 1-read separable prefiltered Gaussian frost (`128–384×` read reduction), cached sibling neighbor color reflection (`imageWithNeighbors()`), and zero-alloc uniform binding. Arbitrary 3D/skewed transforms remain out of scope. |
| `glass-lens.tsx` | `LiquidLens`, `LiquidLens.controlled`, `LiquidLensController` | **Implemented & optimized:** Spring-driven optical lens with imperative controller support, zero child rebuilds during spring ticks, press optics, and reduced-motion support. |
| `glass-button.tsx` | `LiquidButton`, `LiquidFilledButton` (`.tonal`/`.tonalIcon`), `LiquidOutlinedButton`, `LiquidTextButton`, `LiquidIconButton` | **Implemented.** Out-of-phase hover swell (capped at `MAX_GROW_PX=6`), press scale (`1.08`), elastic pull, stacked press `GLOW` flash, cursor-aimed specular rim light, automatic sibling color edge reflection inside `LiquidScene`, and zero Material splash chrome. |
| `glass-action-button.tsx` | `LiquidActionButton`, `LiquidActionSweep` | **Implemented, interaction tested.** Full upstream button physics, exterior shadow, GPU bevel/neck cohesion even for tinted buttons without explicit `source`, `300ms` tint morph, contracting pill, quick `250ms` swap, `0.12s` check draw, and synchronized Gather -> Strike -> Turn -> Wave sweep via `LiquidActionSweep`. |
| `glass-button-group.tsx` | `LiquidButtonGroup`, `LiquidButtonGroupItem`, `LiquidGroup` | **Implemented, interaction tested.** Cohesive toolbar body with roving keyboard focus, sibling color edge reflection on clear droplets (`Snooze`), cursor-aimed specular sheen, and `40×40` white circular `More` trigger. General arbitrary-widget auto-merge remains bounded to `LiquidCohesionSurface` (up to 5 shapes). |
| `glass-tabs.tsx` | `LiquidTabBar`, `LiquidTabBar.secondary`, `LiquidSlidingSegmentedControl` | **Implemented, interaction tested.** Continuous traveling foreground-refracting liquid droplet across both tap and drag interactions without repaint unmounting, widened horizontal snapshot bounds for edge swell/overshoot, native `TabController` and RTL support. |
| `controls/Switch.tsx` | `LiquidSwitch` | **Implemented & tested:** Controlled tap/drag/keyboard/RTL, expanding optical thumb, and reference track geometry. Desktop rest and hold sampled. Travel timing remains open. |
| `controls/Checkbox.tsx` | `LiquidCheckbox` | **Implemented, interaction tested.** Native tristate/keyboard semantics, mouse-following directional reflection, press light flash, smooth cap transition, and vivid upstream checked palette. |
| `controls/RangeSlider.tsx` | `LiquidSlider`, `LiquidRangeSlider` | **Implemented & tested:** Single and dual-thumb controlled native sliders with optical track/thumbs, keyboard, RTL, and independent endpoint focus. Single-thumb samples reviewed. Dual-thumb is a Flutter extension. |
| `glass-card.tsx` | `LiquidCard` | **Implemented.** Radial-profile optical card with `clipBehavior`, calibrated dark/light reference materials, exterior shadow, and deduplicated `0.3px` hairline rim. |
| `glass-slide-to-confirm.tsx` | `LiquidSlideToConfirm` | **Implemented, interaction tested.** First-drag refractive liquid thumb (pre-warmed + retry-safe snapshot), `4.2s` periodic idle thumb nudge (`hint: true`), `2.0s` sweeping label shimmer (`shimmer: true`), optional `confirmOnReachEnd`, fast flick opt-in, and async error/retry. |
| `glass-badge.tsx` | `LiquidBadge`, `.count`, `.marquee` | **Implemented & upgraded:** Optical plate, fixed `BadgeTint` stripes/layout, clear-glass rim reflection for `tint <= 0.6`, refracted marquee text loop with reduced-motion fallback, and single accessible label. |
| `glass-accordion.tsx` | `LiquidAccordion`, `LiquidExpansionTile` | **Implemented & tested:** Shared pill/tile accordion and expansion tile with upstream `Cubic(0.23, 1, 0.32, 1)` motion curve and glass backing. Desktop pills and tiles reviewed. Close-button placement differs. |
| `glass-dialog.tsx` | `LiquidDialog`, `LiquidAlertDialog`, `LiquidDialogAction`, `showLiquidDialog` | **Implemented, interaction tested.** Apple HIG concentric frosted glass (`38px` corners, `0.3px` `79%` dark hairline, `Cmd+.` cancel shortcut on all dialogs), `48px` full-capsule `LiquidDialogAction` (`quiet`/`solid`/`destructive`, `0.97` press scale, zero Material splash), and `Cubic(0.23, 1, 0.32, 1)` exit. |
| `glass-select.tsx` | `LiquidDropdownMenu` | **Implemented, interaction tested.** Material borders & splashes stripped, clear `StadiumBorder` droplet trigger (`LiquidGlassTrigger`), `Offset(0, 12)` `CARD` frosted glass panel, `40px` `rounded-2xl` rows, and upstream `ω=6.684/11.22` spring unfold + content deblur. |
| `glass-dropdown-menu.tsx` | `LiquidPopupMenuButton` | **Implemented, interaction tested.** Material hover splash removed via `LiquidGlassTrigger`, clear droplet trigger unfolding into `24px` `CARD` frosted glass panel (`0.3px` hairline, soft exterior shadow, destructive red styling). |
| `glass-popover.tsx`, `glass-popup.tsx` | `LiquidPopover` | **Implemented, interaction tested.** Clear droplet trigger + `26px` `CARD` frosted glass cohesive unfold panel (`LiquidAnimatedGlassPanel` fallback when outside `LiquidScene`) with Apple HIG `40px` capsule rows. |
| `glass-menu.tsx` | `LiquidMenuAnchor` | **Implemented, interaction tested.** `24px` `CARD` frosted glass panels, `40px` `rounded-2xl` `NoSplash` rows, `0.3px` hairline nested `LiquidOpticalSubmenu`, fixed mobile touch & desktop hover submenus (`I-04`), trailing checkmarks and `8px` radio dots. |
| `glass-input.tsx` | `LiquidTextField`, `LiquidTextFormField`, `LiquidInputErrorPill` | **Implemented, interaction tested.** All Material `OutlineInputBorder`/`UnderlineInputBorder` borders removed, frosted field glass with exterior drop shadow and cursor-aimed hover rim light, `BackdropFilter(sigma: 3)` `LiquidInputErrorPill`, and `rejections` replay for repeated invalid submits. |
| `glass-search.tsx` | `LiquidSearchBar` (`.layered`), `LiquidSearchAnchor` | **Implemented, interaction tested.** Cursor-aimed edge lighting via `cohesion_edge_{clear,frost}.frag` (`uDetail.yzw`), tall-panel vertical rim fix, `260ms` focus droplet budding, `7px -> 0px` suffix icon blur-in, rich dark-mode contrast, and async suggestion cancellation. |
| `glass-toast.tsx` | `LiquidToast`, `LiquidToastScope`, `LiquidToastRippleTarget`, `LiquidSnackBar` | **Implemented, interaction tested.** Scoped or `OverlayPortal` (`useOverlay: true`) toast stack with configurable `LiquidToastRippleTarget` (`nearestHost`, `rootHost`, `localScope`, `none`) rippling `LiquidPageOpticsHost` cleanly without self-cancellation, `0.3px` hairline, hover `22×22` close button, and glass pill header. |
| `glass-date-reel.tsx` | `LiquidDateReel` | **Implemented, interaction tested.** Projected finite drums for date/time/combined modes, bounds/calendar/keyboard/semantics, plus automatic neighbor color rim reflection (adjacent clear pill reflects warm orange/purple neighbors inside `LiquidScene`). |
| `glass-sweep.ts`, `glass-gather.ts`, `glass-wave-*.ts` | `LiquidPageOpticsHost`, `LiquidGatherSurface`, `LiquidSweepSurface`, `LiquidGatherTransition`, `LiquidSweepTransition.optical` | **Implemented, interaction tested.** Full GPU Gather (`1500ms`) -> Strike (`175ms`) -> Turn -> Optical Wave (`240ms` clipped releasing gather via `oldGatherField`/`oldGatherFrame` + GPU preblurred wave) hosted cleanly by `LiquidPageOpticsHost` without remounting children. |
| Native feedback (CMP-15) | `LiquidLinearProgressIndicator`, `LiquidCircularProgressIndicator` | **Implemented & tested:** Motion-aware determinate/indeterminate indicators with numeric semantics and optional glass backing. |

## Remaining Parity & Acceptance Work

1. **Visual follow-up.** Extend paired checks to mobile, dark and reduced motion, then sample synchronized interactions. Native-only extensions such as dual-thumb ranges need separate Flutter contract tests.
2. **Full Material dependency removal (optional follow-up):** Core optical primitives have zero `material_ui` imports; interactive controls currently strip Material visual chrome while delegating focus/IME/route plumbing. Replacing those internals with pure `widgets.dart` primitives is tracked in [fidelity-overhaul-status.md](fidelity-overhaul-status.md).
3. **Cross-platform hardware & release gates:** Physical macOS, iOS, Android, and refreshed Windows hardware runs + sustained multi-trial competitive benchmarks remain separate host/CI gates.
