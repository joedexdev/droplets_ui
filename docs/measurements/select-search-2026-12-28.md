# Select · Search cities measurement — 2026-12-28

Scope: public `pkg/droplets_ui/example/lib/catalog_variants/select_search_demo.dart`, dedicated tests
`select_search_test.dart` and `city_select_test.dart`. Reference: upstream
`64e81488d06060c6e5d3a4625a25d8fcf31afc0b`, `src/docs/demos/glass-select-search.tsx` and
`src/components/liquid-glass/glass-select.tsx` (+ `glass-popup.tsx`, `engine.ts`, `@ui-sdk/react/select`).
Existing source comparison image: private `build/fidelity-02/after/light/glass-select-search-r.png` (680×520, DPR 1, light).

Labels: **source-derived** = read from upstream source/constants; **measured** = observed in this
workspace with Flutter tests/widget capture (680×520, DPR 1, Geist loaded); **unavailable** = not
measured in this scoped sub-session.

## Implemented in the port

- Field label `City` 14/20 Geist 500, `#171717` light / white dark, stage top padding 40, gap 8.
- 256×48 pill trigger, content padding 20/16 plus the 1px CSS border-box inset (21/17 in Flutter
  because `DecoratedBox` does not deflate content by its border), 15/22.5 500 text, 16px chevron
  stroke 2 at 60% opacity, exact `m6 9 6 6 6-6` path.
- Match-width 256 popup, `top = trigger.bottom + 12` (128), padding 6, panel height driven by
  content: 40px bare search row (search icon 16px at 60%, 10px gap, no capsule, no clear button,
  15/22.5 500 input, 400 placeholder at 60%), 1px divider with 14px side margins and 6px bottom gap,
  then a list capped at **288px** (source `max-h-72` on the list only, not the whole panel).
- Rows 40px high, 14px horizontal padding, 16px radius, 15/22.5 500 (selected 600), highlight
  `#000000` @ 8% light / `#ffffff` @ 12% dark, selected check icon 16px stroke 2.4 exact
  `m5 12.5 4.5 4.5L19 7.5` path. Group headings 28px (padding 14/8/14/4), 12/16 500 at 55%.
  Matched label ranges stay full ink and unmatched label text is 60% ink; group-only matches leave
  the label plain, matching `matched()` in source.
- Empty state: 14/20 400 at 60% ink, centered, padding 16×24, panel shrinks to 127px.
- Filter: trim + case/Latin-diacritic fold on label **or** group name (e.g. `turkiye` finds all 4
  Turkish cities, `MÜNICH`/`münich` find Munich, `an` also matches group names Germany and Japan).
- Keyboard/focus/selection: search autofocus; initial highlight = selected city; query edit
  re-highlights first enabled match; ArrowUp/Down move with wrap; PageUp/PageDown/⌘-arrows jump to
  first/last; Enter submits highlighted (no-op when empty); Escape/Tab close and restore focus to
  the trigger; Arrow keys/Home/End on the focused trigger open the popup; query resets on reopen;
  reopening reveals the selected row in the 288px scroll viewport; pointer hover moves highlight;
  rows are excluded from Tab focus, edit selection uses `DropletSelectionControls`.
- No `ValueKey(query)` on the list; stable `ListView` and keyed rows across edits.

## Measured geometry (port) vs source-derived

| Item | Source-derived | Port measured (`select_search_test.dart`) |
| --- | --- | --- |
| Stage | 576×544, `pt-10` | `ReferenceButtonStage(576×544)`, top 40 |
| Label box | top 40, line 20 | top 40, height 20; ink bbox (213,45)–(237,56) |
| Trigger box | 256×48 at (212,68) | (212,68,256,48) |
| Trigger text ink | (234,84)–(267,96) | (234,84)–(267,97) |
| Chevron ink | (439,90)–(446,93) | (439,90)–(446,93) |
| Popup full panel | 256×347 at (212,128) | (212,128,256,347) |
| Search row | 244×40 at (218,134) | (218,134,244,40) |
| Divider block | 244×7 at (218,174) | (218,174,244,7), 1px line at y=174 |
| List | 244×288 at (218,181) | (218,181,244,288) |
| Türkiye heading | 244×28 at (218,181) | (218,181,244,28) |
| Ankara row | 244×40 at (218,209) | (218,209,244,40) |
| İzmir row | 244×40 at (218,329) | (218,329,244,40) |
| Panel `turkiye` (4 rows) | 256×247 | 256×247 |
| Panel `MÜNICH` (1 row) | 256×127 | 256×127 |
| Panel `spain` (3 rows) | 256×207 | 256×207 |
| Panel empty `zzz` | 256×127 | 256×127 |
| Empty text box | 212×20 at (234,205) | (234,205,212,20) |
| Selected row background | black 8% = `#14000000` light; white 12% dark | `#14000000` light measured; `#1fffffff` dark source-derived/constant |
| Unselected/selected weight | 500 / 600 | 500 / 600 measured |

Closed field vs existing source image `after/light/glass-select-search-r.png` (measured PIL diff of
port widget capture, light, 680×520): full-stage MAE **0.3943 / 255**, pixels with channel diff > 8:
**5,222**. Trigger interior sample at (340,106) port `(241,241,242)` vs source `(244,244,247)`.
Trigger top edge at y=68 port `(216,216,219)` vs source `(251,251,251)`; source has a bright inner
top highlight and softer outer rim that the shared `DropletButton`/theme-calibrated glass does not
reproduce. An explicit `DropletMaterial.hybrid` was tried in the demo and measured darker
(interior `(235,235,238)`, MAE 0.6791), so the inherited ReferenceButtonStage material was kept.

## Measured filter and keyboard behavior

| Input | Visible cities (port measured) | Headings | Panel height |
| --- | --- | --- | --- |
| `''` | 13 | Türkiye, Germany, Spain, Japan | 347 |
| `turkiye` | Ankara, Antalya, İstanbul, İzmir | Türkiye | 247 |
| `MÜNICH` / `münich` | Munich | Germany | 127 |
| `spain` | Barcelona, Madrid, Seville | Spain | 207 |
| `Japan` | Kyoto, Osaka, Tokyo | Japan | 207 |
| `istan` | İstanbul | Türkiye | (single row) |
| `'   '` | 13 | all 4 | 347 |
| `an` | Ankara, Antalya, İstanbul, Berlin, Hamburg, Munich, Kyoto, Osaka, Tokyo | Türkiye, Germany, Japan | 347 (list capped at 288) |
| `zzz` | none (empty message) | none | 127 |

`an` rows: label matches Ankara/Antalya/İstanbul; Germany and Japan match by **group name**, so
their labels stay full ink (source `matched()` only dims label ranges). Ankara span measured:
`An` full `#171717`, `kara` alpha 0.6. Stable element identity across query edits measured: same
`ListView` Element and same `Ankara` row Element (no key-based remount).

Keyboard/focus measured: open focus on `EditableText`; `ArrowDown` from selected İzmir highlights
Berlin (index 4) and `ArrowUp` returns; after `an` highlight resets to Ankara, `ArrowDown`→Antalya,
`PageDown`→last (Tokyo, scrolled into view), `PageUp`→Ankara, `ArrowDown`→Antalya, IME done selects
Antalya, closes, trigger shows Antalya, focus returns to trigger; reopen empty query, Antalya is
selected+highlighted; `zzz` + ArrowDown + Enter keeps popup open with `No city found`; Escape closes
with focus on trigger; ArrowDown on focused trigger opens and focuses search; Tab closes. Reopen
reveal measured: Madrid (Spain group) scroll offset 156 / max 344; Tokyo clamp to bottom 344
(two-pass post-frame reveal). Row tap Madrid selected/closes and focus returns.

## Deterministic work / idle (measured, widget test)

- Idle after settle: **0** scheduled frames and **0** element rebuilds over a 500ms pump.
- Element rebuild count via `debugOnRebuildDirtyWidget` around one input edit:
  **325** for entering `a`, **273** for editing `a`→`an`, **255** for one ArrowDown highlight move.
  These count all dirty elements rebuilt in the frame (shared popup/optics/focus/gesture wrappers
  dominate: top buckets `Focus` 35, `_FocusInheritedScope` 35, `RawGestureDetector` 16, `Text` 15,
  `_CityRow` 11); they are deterministic rebuild counts, not device frame times.
- List/row reuse: no ListView remount per keystroke (list key constant); rows keyed by city.

## Source timings vs port (source-derived; browser motion unavailable here)

| Motion value | Source (`engine.ts` GOOEY / `glass-popup.tsx`) | Port (`DropletPopupStretchMotion` / `DropletPopupEntryVisual`) |
| --- | --- | --- |
| Stretch open | `openSpeed 11`, damping `1` (critical; ~0.60 s to 98%) | `omega 11, zeta 1` |
| Attach/neck snap/let-go | `ATTACH omega 28`, snap `5.6`, `LET_GO omega 16` | 28 / 5.6 / 16 |
| Recoil | `4 / sqrt(6)`, damping `.999` | same |
| Item stagger | first reveal at `itemsAt .85`; gap `.06 s`, fade `.22 s`, cap 8 places; dy 6px | gap `.06`, fade `.22`, dy 6px |
| Close | source plays open backwards at `closeSpeed / openSpeed` pace **and** `openSpeed` uses close spring `{omega: 26, zeta: .7}` when closing | port rewinds recorded opening history at `closePace = 26/11` |

The close spring difference is in shared `DropletPopupStretchMotion` (not edited here): source
closing is a 26 rad/s, zeta 0.7 spring (small overshoot) while the port rewinds opening history.

## Unavailable / not measured in this sub-session

- Browser captures of source **open**, **query**, **empty**, and **keyboard** states, and Flutter web
  pixel captures of those states. Root will capture the six new demos and browser rendering cost.
- Dark-mode reference image for select-search (not present in `after/dark`); dark colors above are
  source-derived/constants only, not pixel-compared.
- Native Android/iOS frame times, IME/soft-keyboard behavior and scroll physics.
- Source open-panel glass blur/refraction pixel match (shared `DropletPopover` material/radius).
- Screen-reader live announcement of result counts (`N results` after 500ms debounce in UI SDK)
  is not implemented; empty text has no live region wrapper.
- Trigger focus-visible ring (`focus-visible:ring-2 ring-[#3291FF]`) is not drawn locally; focus
  semantics/return rely on the shared button/popover.

## Residual fidelity gaps / follow-ups

1. Trigger optical rim/shadow and interior tone differ from source (port interior 241 vs 244;
   source bright top inner edge 251 vs port dark edge 216). Shared button/glass calibration.
2. Shared `DropletPopover` panel radius is 26px vs source content `rounded-3xl` 24px.
3. Shared stretch close uses history rewind at `26/11` instead of source `{omega: 26, zeta: 0.7}`.
4. Source popup uses `hybrid` surface default; port popup uses shared card material; open-state
   glass match needs browser pixel capture (root scope).
5. High deterministic rebuild counts per keystroke/arrow (325/273/255) come mostly from shared
   popup/optics/focus wrapper rebuilds; idle is 0/0.
6. Result-count live announcements and focus-visible ring remain unimplemented as above.
