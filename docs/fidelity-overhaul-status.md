# Catalog changes · 2026-12-10

The branch started at `f2d76c5`. The following changes reached main.
[Later paired renders](visual-audit.md) found additional differences.

| Commit | Controls | Change |
| --- | --- | --- |
| `9014cab` | Action, Sweep, Toast | Shared page optics host, clipped gather, work and reset handling, page turn and arrival ripple. |
| `8dcc974` | Tabs, Slide, Checkbox, Group, Date Reel | Continuous lens travel, initial drag readiness, sampled marks, toolbar reveal and wheel polish. |
| `db118f7` | Select, Dropdown, Popover, Menu | Shared glass triggers, panels and unfold primitives over native selection and focus. |
| `946a936` | Search, Input, Dialog | Cursor rim, tall panels, layered editor, validation and modal surfaces. |
| `1e2144f` | Catalog | Accessibility labels, reset copy and Chromium interaction checks. |

The API review recorded seven new exports and six additive optional constructor
parameters. Keep native behavior and keyboard ownership when replacing visual
chrome. See [current priorities](STATUS.md#open-work).

Full 15-component report at `c4eb778` (historical archived revision c4eb7780c8e8fe2e3b375141e26f03395100218a; source path docs/fidelity-overhaul-status.md, not part of the public Git history).
