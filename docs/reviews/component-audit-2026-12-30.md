# Component Audit & Public Export Inventory · 2026-12-30

> Completion update: this table records the initial scan. Nine added core tests close its four direct-test gaps: sweep capture ownership/cancellation (3), merged shader bounds/source pixels/unsupported mode (3), nested page optics hosts (2), and real selection clipboard behavior (1). Final core suite: 610 passing tests. The original zero counts below are retained as scan provenance, not current gaps.

- **Repository:** `liquidglass_ui_public` (HEAD `5593e3b`, pre-existing unrelated edits in `tool/benchmark_gallery.mjs` and `tool/benchmark_gallery_test.mjs` left untouched).
- **Upstream reference:** private `build/fidelity-02/upstream` at `64e81488d06060c6e5d3a4625a25d8fcf31afc0b` (`bilalgursen/liquid-glass`).
- **Scope:** Full source-only inventory and review of every public export across `lib/droplets_ui.dart`, `lib/widgets.dart`, `lib/advanced.dart`, and `lib/diagnostics.dart`.
- **Verification mode:** **Source review only.** No visual screenshot comparison, browser capture, Wasm benchmark, or Android/device run was performed in this audit; no visual equivalence claims are made from source code.

> **Legend — source scan flags (`lib/src/controls/`):** `capture` (`toImage`/`toImageSync`), `BackdropFilter`, `periodicTimer` (`Timer.periodic`), `a11y` (`Semantics`/`semanticsLabel`), `reducedMotion`, `anim` (`Ticker`/`AnimationController`), `dispose`.

---

## 1. Executive Summary

- **Public barrels:** `droplets_ui.dart` re-exports `widgets.dart` (67 export lines covering foundation, physics, theme, controls, and blocks); `advanced.dart` exports 7 foundation/physics/diagnostics entries (including `DropletBackdrop*` and `DropletDiagnostics`); `diagnostics.dart` directly defines `DropletRenderDiagnostics`.
- **Transitive public exports caught:** `droplet_lens.dart` re-exports `DropletTabsOpticalLens`; `droplet_carousel.dart` re-exports `DropletCarouselBend`; `droplet_snack_bar.dart` and `droplet_toast.dart` export `showDropletSnackBar` / `showDropletToast`; `droplet_menu_anchor.dart` and `droplet_popup_menu_button.dart` export item/style helpers.
- **Concrete bugs/gaps fixed in this pass** (documented in [component-fixes-2026-12-30.md](../measurements/component-fixes-2026-12-30.md)):
  1. `tab_bar_support.dart` (`DropletFloatingTabBar`) — missing upstream `createFlex` speed-driven width/height/drift lens deformation (`glass-tab-bar-motion.ts:88-140`).
  2. `droplet_sliding_segmented_control.dart` — `_pointer = null; _downX = null;` mutated without `setState` on entering the 80 ms grace window, leaving `DropletTabsOpticalLens.pressed == true` contrary to its own comment and M3 parity with `TabsVerticalDemo`.
  3. `droplet_carousel_edge.dart` — `_invalidateCache()` called inside `build()` (and `didChangeDependencies()`) synchronously wrote `_shift.value = 0`, risking re-entrant `ValueListenableBuilder` notification during build/layout on mid-scroll resize or dependency changes.
- **Test-coverage gaps identified (source scan):**
  - `DropletMergedSurface` / `DropletMergedGeometry` / `DropletMergedShadow`: **0 core tests**, 1 example test (`cohesion_rim_test.dart`).
  - `PageSweepImageSet` / `PageSweepPreparation` / `PageSweepTextures`: **0 core tests**, **0 example tests**.
  - `DropletPageOpticsHost` / `DropletPageOpticsHostState`: **0 core tests**, 1 example test (`gallery_interaction_frames_test.dart`).
  - `DropletSelectionControls`: **0 core tests**, 1 example test (`catalog_code_text_test.dart`).
- **Source-level runtime flags needing future attention (outside this 3-fix pass):**
  - `droplet_input_feedback.dart:160` still uses `BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3))` for `DropletInputErrorPill`.
  - `Timer.periodic` remains in `droplet_slide_to_confirm.dart:259` (hint timer), `droplet_snack_bar.dart:178` (dwell countdown quantum), and `droplet_toast_scope.dart:488` (dwell countdown quantum). (Carousel's 16 ms `Timer.periodic` was already removed in favor of `Stopwatch`.)
  - Off-screen/cached `toImage`/`toImageSync` calls exist in `droplet_action_button.dart`, `droplet_anchored_unfold.dart`, `droplet_badge_marquee.dart`, `droplet_carousel_edge.dart`, `droplet_checkbox_cap.dart`, `droplet_reference_track.dart`, `droplet_slide_membrane.dart`, `droplet_tabs_optical_lens.dart`, and `droplet_toast_scope.dart`. None were observed running per geometry tick in the owned lens/carousel/tab-bar paths.

---

## 2. Complete Public Export Inventory

### 2.1 `lib/widgets.dart` — Foundation, Physics & Theme

| Source File | Exported Symbols | Upstream Reference (`64e81488`) | Core Tests | Example Tests | Known Residuals / Source Notes |
| --- | --- | --- | --- | --- | --- |
| `src/foundation/droplet_material.dart` | `DropletBendMode`, `DropletFaceProfile`, `DropletLightSpot`, `DropletMaterial`, `DropletOptics`, `DropletPressLight` | `glass-surface.tsx`, `engine.ts` | 49 (e.g. `droplet_material_fidelity_test`, `droplet_face_optics_test`, `droplet_material_hybrid_test`) | 4 (`cohesion_rim_test`, `painted_scene_test`, `shared_explicit_frost_test`, `tab_variants_fidelity_test`) | Owned outside this pass (Helium face/optics). Note from `face-optics-fixes-2026-12-29.md`: `DropletFaceProfile` dartdoc still references linear blur sampler rather than gamma prefilter. |
| `src/foundation/droplet_card.dart` | `DropletCard` | `glass-card.tsx` | 3 (`design_system_parity_test`, `widgets_host_test`, `droplet_card_defaults_test`) | 1 (`card_basic_bleed_test`) | `card-basic` static bbox MAE `10.820` (`fidelity-completion-2026-12-29.md`); residual visual gap outside controls scope. |
| `src/foundation/droplet_adaptive_quality.dart` | `DropletAdaptiveQuality`, `DropletQualityController` | `glass-adapt.ts` | 3 (`advanced_and_icon_api_test`, `liquid_adaptive_quality_test`, `liquid_button_motion_state_test`) | 2 (`gallery_adaptive_quality_test`, `shared_explicit_frost_test`) | Foundation quality policy; not modified. |
| `src/foundation/droplet_merged_surface.dart` | `DropletMergedGeometry`, `DropletMergedShadow`, `DropletMergedSurface` | `glass-layer.tsx` (merged) | **0** | 1 (`cohesion_rim_test`) | **Test gap:** no dedicated core unit/widget test. |
| `src/foundation/droplet_cohesion_surface.dart` | `DropletCohesionGeometry`, `DropletCohesionShape`, `DropletCohesionSurface` | `glass-layer.tsx`, `engine.ts` (`COHESION`) | 7 (`cohesion_prefilter_test`, `liquid_cohesion_shader_optimization_test`, `liquid_group_merge_test`, …) | 1 (`cohesion_rim_test`) | Popup-only cached cohesion frost landed in `23b5486`; other consumers remain on legacy kernel. |
| `src/foundation/droplet_morph.dart` | `DropletAnimatedMorph` | `glass-layer.tsx` (morph/droplet) | 2 (`liquid_group_merge_test`, `liquid_morph_test`) | 0 | No example-level test. |
| `src/foundation/droplet_sweep_transition.dart` | `DropletAnimatedSweep`, `DropletSweepFrom` | `glass-sweep.ts` | 2 (`sweep_optical_transition_test`, `liquid_sweep_transition_test`) | 0 | Foundation transition; outside controls scope. |
| `src/foundation/droplet_gather_surface.dart` | `DropletGatherSurface` | `glass-gather.ts` | 1 (`gather_transition_test`) | 0 | Foundation surface; outside controls scope. |
| `src/foundation/droplet_gather_transition.dart` | `DropletAnimatedGather`, `DropletGatherTransitionSource` | `glass-gather.ts` | 1 (`gather_transition_test`) | 0 | Foundation transition; outside controls scope. |
| `src/foundation/droplet_sweep_surface.dart` | `DropletSweepSurface` | `glass-sweep.ts` | 2 (`sweep_optical_transition_test`, `liquid_sweep_decorations_test`) | 1 (`sweep_options_geometry_test`) | Foundation surface; outside controls scope. |
| `src/foundation/droplet_sweep_textures.dart` | `PageSweepImageSet`, `PageSweepPreparation`, `PageSweepTextures` | `glass-sweep.ts` | **0** | **0** | **Test gap:** no direct core or example test referencing these types. |
| `src/foundation/droplet_page_optics.dart` | `PagePoint`, `PageRect`, `PageGatherField`, `PageGatherFrame`, `PageOpticalSource`, `PageWaveFrom`, `PageWaveField`, `PageWaveFront` | `glass-gather.ts`, `glass-wave-model.ts` | 4 (`gather_transition_test`, `sweep_optical_transition_test`, `liquid_page_optics_test`, `liquid_sweep_decorations_test`) | 1 (`gallery_interaction_frames_test`) | Foundation wave/gather model. |
| `src/foundation/droplet_page_optics_controller.dart` | `PageGatherController`, `PageGatherMode`, `PageSweepController`, `PageSweepPhase` | `glass-gather.ts`, `glass-sweep.ts` | 1 (`liquid_page_optics_test`) | 0 | Foundation controller. |
| `src/foundation/droplet_page_optics_host.dart` | `DropletPageOpticsHost`, `DropletPageOpticsHostState` | `glass-wave-renderer.ts` | **0** | 1 (`gallery_interaction_frames_test`) | **Test gap:** no dedicated core test. |
| `src/foundation/droplet_source.dart` | `DropletCapabilities`, `DropletImageSource`, `DropletRenderMode` | `engine.ts` | 15 (`droplet_face_optics_test`, `droplet_material_fidelity_test`, …) | 2 (`cohesion_rim_test`, `shared_explicit_frost_test`) | Foundation explicit-source contract. |
| `src/foundation/droplet_scene.dart` | `DropletScene`, `DropletSceneController` | `engine.ts` | 7 (`liquid_scene_freshness_test`, `liquid_scene_neighbor_batch_test`, …) | 8 (`card_basic_bleed_test`, `painted_scene_test`, …) | Foundation scene capture cache. |
| `src/foundation/droplet_surface.dart` | `DropletSurface` | `glass-surface.tsx`, `glass-layer.tsx` | 42 | 6 | Shared face hairline/kitLight; page-luma estimate remains documented in `face-optics-fixes-2026-12-29.md`. |
| `src/foundation/droplet_group.dart` | `DropletGroup`, `DropletGroupMergeMember` | `glass-layer.tsx` | 6 (`liquid_group_*_test`) | 0 | Foundation auto-merge group. |
| `src/physics/droplet_motion.dart` | `DropletMotion`, `DropletQuality`, `DropletSpringSpec`, `DropletTempo` | `engine.ts` (`SPRINGS`) | 31 | 5 | Shared spring specs (`slide`, `drag`, `press`, `hoverX`). |
| `src/theme/droplet_theme.dart` | `DropletBrightness`, `DropletButtonStyle`, `DropletPalette`, `DropletTheme`, `DropletThemeData` | `glass-surface.tsx` | 27 | 8 | Shared theme palette/brightness. |

### 2.2 `lib/widgets.dart` — Controls

| Category | Source File | Exported Symbols | Upstream Reference (`64e81488`) | Core Tests | Example Tests | Source Scan Flags | Known Residuals / Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Buttons & Actions | `droplet_button.dart` | `DropletButton`, `DropletButtonVariant`, `DropletFilledButton`, `DropletIconButton`, `DropletOutlinedButton`, `DropletSize`, `DropletTextButton` | `glass-button.tsx` | 20 | 9 | `a11y,reducedMotion,anim,dispose` | Well covered. Static shadow/rim handled by `droplet_button_shadow.dart`. |
| Buttons & Actions | `droplet_button_group.dart` | `DropletButtonGroup`, `DropletButtonGroupItem`, `DropletButtonGroupSeparator`, `DropletButtonGroupText` | `glass-button-group.tsx` | 8 | 3 | `a11y,reducedMotion,anim,dispose` | Uses `droplet_button_group_body.dart` / geometry helper. |
| Buttons & Actions | `droplet_action_button.dart` | `DropletActionButton`, `DropletActionSweep` | `glass-action-button.tsx` | 5 (`action_owner_test`, `liquid_action_geometry_test`, `liquid_async_actions_test`, …) | 1 (`gallery_interaction_frames_test`) | `capture,a11y,reducedMotion,anim,dispose` | `toImageSync(2, 2)` at L70 is a tiny static 2×2 source placeholder, not a per-frame capture. |
| Buttons & Actions | `droplet_action_target.dart` | `DropletActionTarget`, `DropletActionTargetBuilder` | shared pointer/focus primitive | 23 | 5 | `a11y,dispose` | Widely exercised. |
| Buttons & Actions | `droplet_async_action.dart` | `DropletActionController`, `DropletActionState`, `DropletActionPhase` | `glass-action-button.tsx` | 3 | 0 | `dispose` | Pure controller/state; no visual claims. |
| Buttons & Actions | `droplet_control_action.dart` | `DropletTooltip` | Flutter/tooltip primitive | 1 (`tooltip_hit_test`) | 0 | `a11y` | Minimal coverage; hit-test covered. |
| Toggles & Selection | `droplet_switch.dart` | `DropletSwitch` | `glass-surface.tsx` / reference track | 5 | 2 | `a11y,reducedMotion,anim,dispose` | Track texture shared via `droplet_reference_track.dart` (`toImageSync` cached). |
| Toggles & Selection | `droplet_checkbox.dart` | `DropletCheckbox` | reference checkbox | 4 (`liquid_checkbox_cap_test`, `liquid_checkbox_high_contrast_test`, …) | 1 | `a11y,reducedMotion,anim,dispose` | Cap snapshot via `droplet_checkbox_cap.dart:296` (`toImageSync` cached). |
| Toggles & Selection | `droplet_radio.dart` | `DropletRadio` | reference radio | 1 (`liquid_extended_controls_test`) | 0 | `a11y,dispose` | Thin test coverage (1 core test, 0 example tests). |
| Toggles & Selection | `droplet_segmented_button.dart` | `DropletButtonSegment`, `DropletSegmentedButton` | `glass-tabs.tsx` / Material segmented | 1 (`liquid_native_controls_test`) | 0 | `a11y` | Thin test coverage. |
| Toggles & Selection | `droplet_sliding_segmented_control.dart` | `DropletSlidingSegmentedControl` | `glass-tabs.tsx`, `glass-lens.tsx` | 4 (`liquid_controls_fidelity_test`, `liquid_controls_performance_test`, `liquid_signature_controls_test`, `liquid_tabs_optical_test`) + new test in `lens_completion_test` | 0 | `a11y,dispose` | **Fixed this pass:** `setState` on entering 80 ms grace window so `pressed` drops to `false`. Remaining residual: label colour cut (refraction samples live foreground colours rather than dual front/back recoloured layers). |
| Toggles & Selection | `droplet_slide_to_confirm.dart` | `DropletSlideToConfirm` | `glass-slide-to-confirm.tsx` | 8 (`liquid_slide_endpoint_test`, `liquid_slide_fast_flick_test`, `liquid_slide_membrane_test`, `liquid_slide_xl_test`, …) | 1 (`slide_xl_variants_test`) | `a11y,periodicTimer,anim,dispose` | Small light regression recorded in `fidelity-completion-2026-12-29.md` (`16.914 -> 17.009`). Contains `Timer.periodic` hint timer (`L259`). Membrane helper uses cached `toImageSync`. |
| Lenses & Tabs | `droplet_lens.dart` | `DropletAnimatedLens`, `DropletLensController`, `DropletLensTarget`, **`DropletTabsOpticalLens`** (re-export) | `glass-lens.tsx`, `glass-tabs.tsx` | 9 (`lens_completion_test`, `droplet_follow_lens_test`, `liquid_tabs_optical_test`, …) | 3 (`catalog_variant_controls_test`, `tab_variants_fidelity_test`, `tabs_custom_hold_test`) | `a11y,reducedMotion,anim,dispose` (`droplet_tabs_optical_lens.dart`: `capture,a11y,anim,dispose`) | **Residual:** `DropletTabsOpticalLens` does not perform upstream dual-layer selected-text colour recolouring across the lens boundary (label colour cut). Zero per-frame ancestor rebuilds verified. `DropletAnimatedLens` keeps crisp foreground (by design). Note: `DropletTabsOpticalLens` does not check `reducedMotion` directly via `dropletReducedMotion` helper — it reads `MediaQuery.maybeDisableAnimationsOf` / `accessibleNavigationOf` / `motion.enabled` inline (equivalent behavior). |
| Lenses & Tabs | `droplet_tab_bar.dart` | `DropletTabAlignment`, `DropletTabAnimation`, `DropletTabBar`, `DropletTabController`, `DropletTabIndicatorSize`, `DropletTabView`, `DropletTabs` | `glass-tabs.tsx` (note: floating `GlassTabBar` demo lives in `example/.../tab_bar_support.dart`) | 2 (`design_system_parity_test`, `liquid_extended_controls_test`) | 0 | `a11y,reducedMotion,dispose` | Demo `DropletFloatingTabBar` is not yet promoted to public API. **Fixed in demo this pass:** `createFlex` deformation in `tab_bar_support.dart`. |
| Lenses & Tabs | `droplet_navigation_bar.dart` | `DropletDestination`, `DropletDestinationLabels`, `DropletNavigationBar` | `glass-tab-bar.tsx` (conceptually) | 1 (`liquid_extended_controls_test`) | 0 | `a11y,reducedMotion` | Thin test coverage (1 core test). |
| Lenses & Tabs | `droplet_app_bar.dart` | `DropletAppBar` | Flutter app bar primitive | 1 (`liquid_extended_controls_test`) | 0 | `a11y` | Thin test coverage. |
| Sliders & Pickers | `droplet_slider.dart` | `DropletSlider` | reference slider | 6 | 1 (`catalog_select_slider_popup_semantics_test`) | `a11y,reducedMotion,anim,dispose` | Shared track texture helper (`droplet_reference_track.dart`). |
| Sliders & Pickers | `droplet_range_slider.dart` | `DropletRangeLabels`, `DropletRangeSlider`, `DropletRangeValues`, `DropletThumb`, `DropletThumbSelector` | Flutter range slider (no direct upstream file) | 2 | 3 | `reducedMotion,anim,dispose` | No explicit `Semantics(`/`semanticsLabel` flag in file itself (delegated/verify in future a11y pass). |
| Sliders & Pickers | `droplet_date_reel.dart` | `DropletDateOrder`, `DropletDateReel`, `DropletDateReelField`, `DropletDateReelMode` | `glass-date-reel.tsx` | 3 | 1 (`catalog_expanded_composition_test`) | `a11y,reducedMotion,anim,dispose` | Small light regression recorded in `fidelity-completion-2026-12-29.md` (`6.863 -> 6.880`). |
| Inputs & Search | `droplet_text_field.dart` | `DropletTextField` | `glass-input.tsx` | 4 | 2 | `a11y,dispose` | Uses `droplet_input_shell.dart` & `droplet_input_geometry.dart`. |
| Inputs & Search | `droplet_text_form_field.dart` | `DropletTextFormField` | `glass-input.tsx` | 3 | 0 | `dispose` | Wraps `DropletTextField` / `FormField`. |
| Inputs & Search | `droplet_editable_text.dart` | `DropletEditableText` | Flutter editable text | 1 (`widgets_host_test`) | 0 | — | Thin wrapper; a11y owned by `EditableText`. |
| Inputs & Search | `droplet_input_decoration.dart` | `DropletInputDecoration` | `glass-input.tsx` | 4 | 0 | — | Pure config class. |
| Inputs & Search | `droplet_input_feedback.dart` | `DropletInputErrorPill` | `glass-input.tsx` (`GlassInputError`) | 1 (`liquid_validation_motion_test`) | 0 | **`BackdropFilter`**, `a11y,anim,dispose` | **Source residual:** uses `BackdropFilter(sigma: 3)` at `L160` instead of `DropletSurface` or flat fallback; check Web/Android cost in future pass. |
| Inputs & Search | `droplet_selection.dart` | `DropletSelectionControls` | Flutter selection controls | **0** | 1 (`catalog_code_text_test`) | — | **Test gap:** no core test. |
| Inputs & Search | `droplet_search_bar.dart` | `DropletSearchBar` | `glass-search.tsx` | 5 | 0 | — | Layered search lives in `droplet_layered_search.dart` (`a11y,reducedMotion,anim,dispose`). |
| Inputs & Search | `droplet_search_anchor.dart` | `DropletSearchAnchor`, `DropletSearchAnchorBuilder`, `DropletSearchController`, `DropletSearchViewBuilder`, `DropletSuggestionsBuilder` | `glass-search.tsx` | 3 | 0 | `a11y,reducedMotion,dispose` | Search route regressions covered (`widgets_search_route_regressions_test`). |
| Overlays, Menus & Popups | `droplet_overlay_labels.dart` | `DropletOverlayLabels` | localization helper | 1 (`widgets_modal_test`) | 0 | — | Pure data/Inherited helper. |
| Overlays, Menus & Popups | `droplet_dialog.dart` | `DropletAlertDialog`, `DropletDialog`, `DropletDialogAction`, `DropletDialogActionRole` | `glass-dialog.tsx` | 2 | 0 | `a11y,reducedMotion` | Modal semantics tested in `widgets_modal_test`. |
| Overlays, Menus & Popups | `droplet_bottom_sheet.dart` | `DropletBottomSheet`, `DropletSheetRoute` | `ui/sheet.tsx` / `glass-popup.tsx` | 1 (`liquid_overlays_test`) | 0 | `a11y,reducedMotion,anim` | Thin test coverage (1 core test). |
| Overlays, Menus & Popups | `droplet_menu_anchor.dart` | `DropletMenuAnchor`, `DropletMenuItemButton`, `DropletMenuStyle`, `DropletPopover`, `DropletPopupOpening`, `DropletPopupSide`, `DropletSubmenuButton` | `glass-menu.tsx`, `glass-popover.tsx`, `glass-popup.tsx` | 3 | 1 (`menu_mobile_touch_submenu_test`) | — (helpers in `droplet_raw_menu.dart`, `droplet_anchored_unfold.dart`) | `droplet_anchored_unfold.dart:638` uses `layer.toImageSync` during unfold. |
| Overlays, Menus & Popups | `droplet_dropdown_menu.dart` | `DropletDropdownFilter`, `DropletDropdownMenu`, `DropletDropdownMenuCloseBehavior`, `DropletDropdownMenuEntry`, `DropletDropdownSearch` | `glass-dropdown-menu.tsx`, `glass-select.tsx` | 2 | 4 (`select_search_test`, `catalog_select_slider_popup_semantics_test`, …) | `a11y,dispose` | `select-search` static bbox MAE `0.732` light / `2.227` dark (`fidelity-completion-2026-12-29.md`); motion energy ratio `0.925`. |
| Overlays, Menus & Popups | `droplet_popup_menu_button.dart` | `DropletCheckedPopupMenuItem`, `DropletPopupMenuButton`, `DropletPopupMenuDivider`, `DropletPopupMenuEntry`, `DropletPopupMenuItem`, `DropletPopupMenuPosition`, `DropletPopupSide` | `glass-menu.tsx`, `glass-popup.tsx` | 5 | 0 | `a11y,reducedMotion,dispose` | Well covered. |
| Feedback & Status | `droplet_badge.dart` | `DropletBadge` | `glass-badge.tsx` | 2 | 1 (`button_badge_reference_layout_test`) | `a11y` | Small light regression recorded (`5.627 -> 5.628`). Marquee helper `droplet_badge_marquee.dart:602` uses cached `toImageSync`. |
| Feedback & Status | `droplet_glyph.dart` | `DropletGlyph`, `DropletSymbol` | Hugeicons / symbol primitives | 1 (`liquid_feedback_controls_test`) | 0 | — | Pure icon widget. |
| Feedback & Status | `droplet_progress_indicator.dart` | `DropletCircularProgressIndicator`, `DropletLinearProgressIndicator`, `DropletProgressTrack` | progress primitive | 1 (`liquid_feedback_controls_test`) | 0 | `a11y,reducedMotion,anim,dispose` | Thin test coverage (1 core test). |
| Feedback & Status | `droplet_snack_bar.dart` | `DropletNotificationHost`, `DropletSnackBar`, `DropletSnackBarAction`, `DropletSnackBarBehavior`, `DropletSnackBarClosedReason`, `DropletSnackBarHandle`, `showDropletSnackBar` | `glass-toast.tsx` | 4 | 3 | `a11y,reducedMotion,periodicTimer,anim,dispose` | Contains `Timer.periodic` dwell countdown (`L178`). |
| Feedback & Status | `droplet_toast.dart` | `DropletToast`, `showDropletToast` | `glass-toast.tsx` | 4 | 0 | — (`droplet_toast_scope.dart`: `capture,a11y,reducedMotion,periodicTimer,anim,dispose`) | `droplet_toast_scope.dart` has `Timer.periodic` (`L488`) and async `boundary.toImage` (`L758`). |
| Disclosure | `droplet_expansion_tile.dart` | `DropletExpansionAffinity`, `DropletExpansionTile` | `glass-accordion.tsx` | 1 (`liquid_navigation_controls_test`) | 0 | `a11y,dispose` | Internal accordion (`droplet_accordion.dart`) has dedicated `liquid_accordion_test` and `accordion_scrim_source_test`. |
| Motion & Transitions | `droplet_animated_counter.dart` | `DropletAnimatedCounter` | `glass-counter.tsx` | 3 | 1 (`animated_motion_demos_test`) | `a11y,reducedMotion,anim,dispose` | Fidelity test exists (`droplet_animated_counter_fidelity_test`). |
| Motion & Transitions | `droplet_animated_swap.dart` | `DropletAnimatedSwap` | `glass-layer.tsx` / `number-pop.tsx` | 5 | 0 | `a11y,reducedMotion,anim,dispose` | Fidelity test exists. |
| Motion & Transitions | `droplet_animated_reveal.dart` | `DropletAnimatedReveal` | `glass-layer.tsx` (`GLASS_REVEAL`) | 2 | 0 | `a11y,reducedMotion,anim,dispose` | Motion frame budget tested. |
| Carousel | `droplet_carousel.dart` | `DropletCarousel`, **`DropletCarouselBend`** (re-export), `DropletCarouselControls`, `DropletCarouselGlide`, `DropletCarouselIndicator`, `DropletCarouselIndicators`, `DropletCarouselNext`, `DropletCarouselNextButton`, `DropletCarouselPlayPause`, `DropletCarouselPlayPauseButton`, `DropletCarouselPrevious`, `DropletCarouselPreviousButton` | `glass-carousel.tsx` | 4 (`carousel_mouse_test`, `droplet_carousel_edge_test`, `droplet_carousel_test`, `motion_frame_budget_test`) | 3 (`carousel_fidelity_test`, `carousel_gallery_test`, `carousel_shadow_test`) | `a11y,reducedMotion,anim,dispose` (`droplet_carousel_edge.dart`: `capture,a11y,dispose`) | **Fixed this pass:** deferred `_shift.value = 0` out of `build()` / `didChangeDependencies()` in `droplet_carousel_edge.dart`. Remaining residuals: distant/loop-boundary jump (`|target - index| > 1`), idle in-slide content mutation staleness, mid-drag scale/dim approximation, progressive `fade` blur ends not ported, `32×36` dot touch targets in `DropletCarouselIndicators`. |

### 2.3 `lib/widgets.dart` — Blocks

| Source File | Exported Symbols | Upstream Reference | Core Tests | Example Tests | Known Residuals |
| --- | --- | --- | --- | --- | --- |
| `src/blocks/settings_card.dart` | `DropletSettingsCard` | composed block | 1 (`droplet_blocks_test`) | 0 | Block composition; relies on foundation/control tests. |
| `src/blocks/media_toolbar.dart` | `DropletMediaToolbar` | composed block | 1 (`droplet_blocks_test`) | 0 | Block composition; relies on foundation/control tests. |
| `src/blocks/checkout_confirmation.dart` | `DropletCheckoutConfirmation` | composed block | 1 (`droplet_blocks_test`) | 0 | Block composition; relies on foundation/control tests. |
| `src/blocks/gallery_carousel.dart` | `DropletGalleryCarousel` | composed block (`glass-carousel.tsx`) | 1 (`droplet_gallery_block_test`) | 0 | Block composition; relies on `DropletCarousel`. |

### 2.4 `lib/advanced.dart` & `lib/diagnostics.dart`

| Barrel | Source File | Exported Symbols | Core Tests | Example Tests | Notes |
| --- | --- | --- | --- | --- | --- |
| `advanced.dart` | `src/foundation/droplet_adaptive_quality.dart` | `DropletAdaptiveQuality`, `DropletQualityController` | 3 | 2 | Also in `widgets.dart`. |
| `advanced.dart` | `src/foundation/droplet_backdrop.dart` | `DropletBackdrop`, `DropletBackdropSource`, `DropletBackdropRequest`, `DropletBackdropResult`, `DropletBackdropBuilder`, `DropletBackdropKind`, `DropletBackdropAvailability`, `DropletBackdropFreshness`, `DropletBackdropActualFreshness`, `DropletBackdropOwnership` | 2 (`liquid_backdrop_test`, `liquid_scene_freshness_test`) | 0 | Explicit backdrop contract. |
| `advanced.dart` | `src/foundation/droplet_scene.dart` | `DropletScene`, `DropletSceneController` | 7 | 8 | Also in `widgets.dart`. |
| `advanced.dart` | `src/foundation/droplet_source.dart` | `DropletImageSource`, `DropletRenderMode`, `DropletCapabilities` | 15 | 2 | Also in `widgets.dart`. |
| `advanced.dart` | `src/physics/droplet_motion.dart` | `DropletQuality` | 11 | 3 | Also in `widgets.dart`. |
| `advanced.dart` | `src/foundation/droplet_material.dart` | `DropletMaterial`, `DropletOptics`, `DropletBendMode` | 49 | 4 | Also in `widgets.dart`. |
| `advanced.dart` | `src/foundation/droplet_public_diagnostics.dart` | `DropletDiagnostics` | 2 (`advanced_and_icon_api_test`, `liquid_diagnostics_test`) | 0 | Isolate-local opt-in diagnostics. |
| `diagnostics.dart` | `diagnostics.dart` | `DropletRenderDiagnostics` | (indirect via `liquid_diagnostics_test`) | 0 | Opt-in diagnostics (`LIQUID_PROFILE_DIAGNOSTICS`). |

---

## 3. Category-Level Source Review Findings (No Visual Claims)

1. **Lenses, Tabs & Floating Tab Bar (`droplet_lens.dart`, `droplet_tabs_optical_lens.dart`, `droplet_sliding_segmented_control.dart`, `tab_bar_support.dart`):**
   - Spring ticks in `DropletTabsOpticalLens` and `DropletFloatingTabBar` notify only thin `ValueNotifier`/`AnimatedBuilder` layers; foreground capture boundaries and tab text/icon children are not rebuilt per frame.
   - Confirmed and fixed: `DropletSlidingSegmentedControl` omitted `setState` when clearing `_pointer` at 80 ms grace entry (contradicting its comment and M3 parity with `TabsVerticalDemo`).
   - Confirmed and fixed: `DropletFloatingTabBar` omitted upstream `createFlex` speed-driven width/height/drift springs (`glass-tab-bar-motion.ts:88-140`).
   - Open residual: optical lens samples live foreground colours instead of dual-layer recoloured front/back text (label colour cut).
2. **Carousel (`droplet_carousel.dart`, `droplet_carousel_edge.dart`):**
   - Autoplay now uses `Stopwatch` (no 16 ms `Timer.periodic`), preserves remaining interval on pause, and wraps only when `loop: true`.
   - `DropletCarouselEdge` caps snapshots at 1,000,000 px / 4,096 px longest side, falls back to live slides when `|shift| > bleedLimit`, and retires old images post-frame.
   - Confirmed and fixed: `_invalidateCache()` synchronously reset `_shift.value = 0` from inside `build()` and `didChangeDependencies()`. Now deferred to a `mounted && _source == null` post-frame callback.
   - Open residuals: distant/loop-boundary selection jumps (`|target - index| > 1`), idle in-slide content mutation staleness, no progressive `fade` blur ends, `32×36` dot hit target in `DropletCarouselIndicators`.
3. **Buttons, Toggles & Sliders:**
   - All primary controls (`button`, `button_group`, `action_button`, `switch`, `checkbox`, `slider`, `slide_to_confirm`, `date_reel`) carry `a11y` and `dispose` markers. `droplet_range_slider.dart` relies on gesture/framework focus semantics rather than direct `Semantics(...)` wrappers in the file itself.
   - `droplet_slide_to_confirm.dart:259` uses `Timer.periodic` for its hint pulse; candidate for a future audit if idle wakeups matter.
4. **Inputs, Search, Overlays & Feedback:**
   - `droplet_input_feedback.dart:160` is the **only** file under `lib/src/controls/` using `BackdropFilter`.
   - `droplet_snack_bar.dart:178` and `droplet_toast_scope.dart:488` use `Timer.periodic` for dwell countdowns (candidate to replace with one-shot `Timer` + `Stopwatch` like Carousel M4).
5. **Unmatched upstream files (reference-only / internal helpers):**
   - `dom-snapshot.ts`, `engine.ts`, `glass-wave-model.ts`, `glass-wave-renderer.ts` map to internal foundation/render modules, not public widgets.
   - `glass-tab-bar.tsx` / `glass-tab-bar-motion.ts` currently map to example `tab_bar_support.dart` (`DropletFloatingTabBar`) rather than a promoted public widget.

## Root regression coverage added after this inventory

The initial scan gaps above are historical to the audit snapshot. page_sweep_texture_lifecycle_test.dart adds three real-engine resource checks for cancellation/single-use tokens, invalid dimension/budget requests retaining caller ownership, and independently retained image clones plus idempotent disposal. merged_surface_lifecycle_test.dart adds union bounds, real shader pixels (transparent exterior, opaque coloured interior), caller-handle disposal and replacement source colour, plus explicit rejection of an unsupported frosted material. All six pass. These do not replace the separate reference visual and device timing audits; direct core coverage of PageOpticsHost and SelectionControls remains to be assessed alongside their existing Gallery integration checks.

A further three root contract tests now cover the remaining direct-core scan gaps: page_optics_host_contract_test.dart checks nearest/root resolution and disabled-host asynchronous work/change ordering with no optical frames; selection_controls_contract_test.dart drives a long-press selection update in a real Widgets-only EditableText, opens DropletSelectionControls.menu and copies exactly the selected substring through Flutter's clipboard channel while preserving the document. All three pass. Nine root tests now cover all four initially flagged families, without claiming exhaustive state coverage or source visual parity.
