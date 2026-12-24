# Windows native controls · 2026-12-09

These fixtures exercise local optical and input behavior. See [Source33](acceptance.md)
for the subsequent 76/76 run.

| Checkpoint | Outcome |
| --- | --- |
| Early repairs | The 40-case suite had three failures. Eleven targeted reruns covered the repairs. Group cleanup now checks pointer ownership. Search has a cancellable 91 ms melt deadline. Dialog geometry repaint reduced settled MAE from 24.4152 to zero without recapture. |
| Source5–6 | Fixed gallery test ownership. Both locks and analyzers, 212 package, 20 example and 66 Windows native tests passed. |
| Source7–9 | Analysis then portable regressions blocked native validation. Source9 passed 218/220 package and 22/28 example. |
| Source10–11 | Native 66/67 with a dropdown feedback finder failure. Generation diagnostics passed. Mobile semantics remained open. |

## Component status

| Component | Implemented increment | Native verification / remaining |
| --- | --- | --- |
| Button | Pointer pull, press lighting, stable hit region | Matched pointer motion and light field pending |
| Action Button | Shared body and neck, async phases | Scoped native pass; normal-speed trace and matched frames pending |
| Tabs | Sampled label/icon atlas under moving lens | Native source/warp pass, 571 changed color-class pixels; exact phase convergence pending |
| Badge | Sampled marquee glyph atlas | Native warp, atlas reuse, pause/hover/unmount pass; reference rim and phase match pending |
| Slide to Confirm | Local sampled instruction, membrane and release/endpoint/flick safety | 3/3 targeted native pass; 3282 RTL and 3331 LTR changed optical-contribution pixels, exterior max 0 |
| Card | Radial profile, exterior shadow approximation, captured wallpaper and moving rows | 3/3 native pass; 5453 changed rim pixels, center and exterior max 0, translated and untranslated explicit/scene equivalence max 0; matched mip/shadow comparison pending |
| Slider | Actual sampled track through lens | Native 740 changed interior channels, zero exterior; matched trajectory pending |
| Switch | Actual sampled track and traveling lens | Native 3181 changed interior channels, zero exterior; matched trajectory pending |
| Checkbox | Refracted check/circle/mixed mark | All three scoped native comparisons pass, zero exterior; matched reference motion pending |
| Select | Native typed selection with optical unfolding adapter | Native source-backed select preserves controller and disabled values |
| Button Group | Shared SDF body per leaf, bounded source, press/hover motion | Both native fixtures pass: horizontal 728 and vertical 1001 changed interior pixels, exterior max 0 |
| Dropdown Menu | Typed route adapter with shared optical body | Native popup family passed typed route/source checks; whole-group anchor transfer remains open |
| Popover | Shared unfold and return | Native source, foreground order, return/reopen/focus pass; exact reference geometry pending |
| Menu | Anchored directional growth | Native MenuAnchor source-backed growth and open option checks pass; nested menu parity open |
| Search | Layered async generation-safe search, retained native editor, shared optical body, independent 91 ms melt deadline | 5/5 focused widget and native fixture pass; observed real shader at 15.531 ms with 48px height; three droplets plus body rather than four, bounded source |
| Input | Source-backed clear/drop neck, shake, accessible timed error pill | Scoped native fixture passed in expanded suite; exact upstream trajectory pending |
| Dialog | Pinned sampled entrance/exit, radial frost, dim, typed native route, bounded inline scene | Native oracle enter/settled/exit MAE 0 after geometry invalidation correction; four variant interaction checks pass; one source capture through route motion |
| Accordion | New controlled pill/card and tile geometry, radial scene optics, native focus and retained editor | 5/5 focused widget and both native fixtures pass; 11162/11575 refracted pixels, exterior max 0; measured tile panel overshoot 10.7946% |
| Toast | Widgets-only shared queue; independent scoped stack, pause, swipe, replacement, bounded Gather | [Host contracts](../pkg/liquid_ui/test/widgets_notification_host_test.dart), [overlay geometry and lifetime](../pkg/liquid_ui/test/liquid_toast_overlay_lifetime_test.dart) and [native bounded Gather](../pkg/liquid_ui/example/integration_test/toast_gather_native_test.dart) passed on macOS Flutter 3.50.4. See [scope and evidence](widgets-notifications.md); visual source parity is separate. |
| Date Reel | Custom cylindrical drum, controlled values and cyclic motion | Widget tests pass; matched native trajectory pending |
| Sweep | Explicit Gather/Sweep and both real local snapshot variants | Both native variant tests pass with actual hit-tested direction choice; palette uses temporal single tint approximation |

Reproduce with the native integration suite in `pkg/liquid_ui/example`.
Isolate outputs with a fresh `LIQUID_RESULT_DIR` and preserve the original
logs. See [current verification](STATUS.md) before choosing a platform.

Full native fixture history at `c4eb778` (historical archived revision c4eb7780c8e8fe2e3b375141e26f03395100218a; source path docs/rc1-native-control-gates.md, not part of the public Git history).
