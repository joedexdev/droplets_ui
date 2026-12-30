# Catalog targeted browser retries — 2026-12-30

Build under test: `release-c89031e` (`build/web`) with the complete
`catalog-manifest.json` (33 pages / 92 placements / 71 distinct sources /
6 guides). Both runs used `--catalog-continue` and retained the full manifest
inside each sanitized report (`catalogManifest.pages` = 33, `guides` = 6;
walked subset is in `selectedPages` / `selectedGuides`).

## Verified retries

| Run | Viewport / theme | Selected scope | Result |
| --- | --- | --- | --- |
| `desktop-surface-guides/report.json` | desktop / light | Component page **Surface** (1 hero placement) + guides **Introduction**, **Building a screen**, **For AI agents** | **passed**: 10/10 steps, 1 preview, 3 guides + clipboard headings, 0 failures |
| `mobile-button-group-accordion/report.json` | mobile / light | Component pages **Button group** (hero + 3 variants = 4 placements) and **Accordion** (hero + 2 variants = 3 placements) | **passed**: 11/11 steps, 7 previews, 5 variant-return witnesses, 0 failures |

## Exact coverage

- **3 component pages / 8 placements** total across the two retries:
  - Surface: 1 placement (hero)
  - Button group: 4 placements (hero, Message actions, Split actions, Vertical map)
  - Accordion: 3 placements (hero, Basic, Tiles)
- **3 guide routes** verified with rendered headings and real page-markdown
  clipboard: Introduction, Building a screen, For AI agents.
- Both reports contain the full 33-page / 6-guide manifest context; only the
  listed selected pages/placements were walked in these targeted retries.

## Not verified / remaining

- **Not a full catalog walk:** the remaining 30 component pages and 84
  placements were not walked in this retry pass because the earlier full
  reports and candidate build were lost with the deleted `build/` directory.
  Dark-theme cohorts, `--catalog-code`, and `--catalog-interactions` remain
  unverified here; root must run/inspect the complete final release.
- Runtime was unchanged; both fixes are harness-only:
  1. `guideSections` now witnesses current guide headings (Introduction,
     Layout, AI) so guide markdown clipboard checks match real content.
  2. `catalogBack()` accepts emitted merged AX names `Back Back ...` while
     preserving the strict top-left app-bar hit-region filter.
