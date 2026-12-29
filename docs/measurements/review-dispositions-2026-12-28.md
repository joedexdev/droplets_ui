# Independent engineering review dispositions

DeepSeek Flash implementations were challenged by two independent Helium reviews. Three additional Helium tasks implemented scoring, capture-safety and dark-frosted corrections. The root integration verified the resulting code and ran fresh comparisons.

| Finding | Disposition | Evidence and remaining limits |
| --- | --- | --- |
| Foreground masks omit faint glass and shadows | Addressed | Scoring now includes mask counts, multiple thresholds, padded bounding-box error, RGB RMSE, large-error fractions and centroid offsets. Seven tool tests pass. |
| Low foreground overlap makes a single score misleading | Addressed | Low-overlap warnings and separate overlap/bounding-box errors preserve geometric and optical differences. No percentage of visual fidelity is claimed. |
| Startup could capture CSS fallback | Improved | Capture pins locale/timezone and records actual React glass readiness, Flutter canvas readiness and renderer capabilities. A fixed extra 320 ms of virtual warmup advances both renderers equally. Per-widget Flutter shader-versus-fallback proof remains unavailable through the browser API. |
| Dark frosted was incorrectly the dark hybrid profile | Addressed within existing parameters | A separate calibrated frosted profile now has rendered grey/colour tests. Nonlinear tone mapping, gamma-weighted blur and exact chroma compression remain unported. Contrast tradeoffs are reported in the dark-frosted measurements. |
| Card default and shadows were from the older liquid face | Addressed | The default is frosted. Its shadow scales with card size. Explicit liquidMaterial preserves the radial appearance and Dialog retains its explicit radial profile. |
| Carousel blur used the wrong axis and unnecessary passes | Replaced | Source inspection showed the demos request bend without fade. The incorrect added fade/blur was removed. No backdrop-filter passes were added. Source edge refraction/chromatic splitting still needs a separate implementation. |
| Carousel did not respond to desktop mouse dragging | Addressed | The public Carousel enables mouse dragging with a configurable ScrollBehavior. Horizontal/vertical mouse tests pass and fresh browser traces show changed pixels on both ports. |
| New tabs had an excessive light bevel | Improved | Shared demo support now has calibrated body, rim and floating shadow. Global hybrid defaults remain a broader optical calibration task. |
| Search Select lacked source geometry and interactions | Improved | Trigger padding, panel/list sizing, divider, match emphasis, diacritic folding, stable list identity and keyboard/focus behavior are tested. Fresh open/query/close captures audit actual states. |
| Timing comparisons can confuse DOM work with raster work | Explicit limitation | Reports separate rAF pacing, main-thread durations, transfer sizes and JS heap. GPU/external/Wasm memory, energy use and physical-device frame timing remain unavailable. |
| Parallel compilation contaminates timing samples | Explicit limitation | The initial 72 browser samples are retained as provisional and contended. Final cost measurements run after heavy checks and captures finish, with load recorded. |

The reviews assessed a changing working tree. Final artifact hashes, paired screenshots and executable checks take precedence over review snapshots.
