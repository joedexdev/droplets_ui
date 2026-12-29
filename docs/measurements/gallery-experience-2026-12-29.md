# Gallery experience and documentation organization · 2026-12-29

Scope: the public Gallery catalog, reference article content, CLI command manifest
for the two promoted example pages, browser smoke count expectations and
compatibility with the editable-source integration audit. Runtime optics,
shaders, demo artwork and package versions are owned by the concurrent runtime
work and are not changed by this pass.

## Structure

The catalog now groups its 33 pages into five contiguous library layers, each
with a description in the index and catalog grid:

| Layer | Pages | Count |
| --- | --- | ---: |
| Primitives | Button, Surface, Badge, Card | 4 |
| Controls | Action Button, Slide to confirm, Button group, Slider, Range slider, Switch, Checkbox, Select, Search, Input, Accordion, Toast, Date Reel | 13 |
| Navigation | Tabs, Floating Tab Bar, Carousel, Dropdown menu, Popover, Menu, Dialog | 7 |
| Motion | Animated Counter, Animated Swap, Animated Reveal, Animated Lens, Sweep | 5 |
| Blocks | Settings Card, Media Toolbar, Checkout Confirmation, Gallery Carousel | 4 |

Inventory after the change:

- **33 component pages** (up from 31): `Carousel` and `Floating Tab Bar` are
  dedicated pages.
- **92 route placements**: the six newer demos are no longer buried under
  `Tabs`, `Select` and `Gallery Carousel`; horizontal/vertical Carousel demos
  live on the Carousel page and the two floating tab bar demos live on the
  Floating Tab Bar page. `Tabs · Vertical` and `Select · Search` remain
  variants of their parent controls.
- **71 distinct demo source files** are unchanged; the promotion moved existing
  entries without duplicating sources.
- **71 CLI command manifest entries** across 32 distinct recipe owner slugs:
  the Floating Tab Bar page intentionally reuses the existing `tabs` owner
  (command `droplet add tabs action-target`) because `DropletFloatingTabBar`
  is currently an editable Gallery helper composition in `tab_bar_support.dart`
  rather than a public package export. The Carousel page uses the existing
  `carousel` recipe (`droplet add carousel`).
- **33 reference articles** now cover every page, including new `Carousel` and
  `Floating Tab Bar` articles adapted from upstream `carousel` and `tab-bar`
  content into the current public Flutter API and editable-source ownership
  model.

## Page anatomy

Each component page keeps the same order so install and usage are obvious:

1. Layer breadcrumb, title and lead description.
2. `Install editable source` label above the exact copyable CLI command.
3. Live Preview with a Code tab exposing the exact bundled Dart source and
   reachable local helper files.
4. Use it for / Not for guidance, Try it behavior, dependency notes,
   installation snippets, Usage snippet, customization/state/animation notes,
   current limitations, variants/examples, API reference and Accessibility.

The catalog index and desktop side rail show layer headings; filtering by a
layer or searching still preserves a matching layer heading. Small filtered
result sets are built eagerly so search results are immediately visible and
reachable on mobile; the full catalog stays lazy. The `Explore <page>` tile
heading semantics, explicit activation action and live preview semantics are
unchanged.

## New article coverage

- **Carousel** (`DropletCarousel / DropletCarouselControls /
  DropletCarouselPlayPause`): documented lazy paging, controller ownership,
  autoplay pause rules, reduced motion, `scrollDirection`, `scrollBehavior`,
  customizable controls, state and accessibility. Usage and note snippets use
  the real public `.builder` API.
- **Floating Tab Bar** (`DropletActionTarget / DropletAnimatedLens<T>`):
  documented that the floating bar currently ships as editable helper source,
  its dependencies, controlled state, frosted/liquid lens choice, gesture and
  keyboard behavior, reduced motion, accessibility and promotion limitation.
  Code snippets show the real public primitives the helper composes, not an
  invented package class.
- **Introduction** gained a `Library layers and page anatomy` section
  explaining the five layers and the Preview / Code / install / Usage / API /
  accessibility structure.

## Verification

Run from `pkg/droplets_ui/example` unless noted:

- `dart run tool/check_catalog_snippets.dart` — PASS: 487 documented property
  identifiers resolve in the reviewed public API; 52 displayed Dart snippets
  compile against current public Flutter APIs.
- `dart analyze lib/component_catalog.dart lib/catalog_reference_content.dart`
  — no issues.
- `flutter test test/component_catalog_test.dart` — 6 tests passed (desktop and
  mobile catalog preview/source, filter counts across all five layers, Menu
  shared group, variant search).
- `flutter test test/catalog_reference_article_test.dart` — 5 tests passed
  (article coverage map, desktop/mobile range article and clipboard, dock
  navigation, all guide routes).
- `flutter test test/catalog_route_source_audit_test.dart` — 2 tests passed;
  all 92 placements resolve, 71 distinct sources, every CLI command matches the
  manifest and bundled source matches disk.
- From `pkg/droplets_ui_cli`:
  `python3 tool/gallery_recipes.py` regenerated `gallery_commands.json`;
  `python3 tool/gallery_recipes.py --check` and
  `python3 tool/sync_cli_commands.py --check` (from the example directory)
  pass.
- `build_registry.py` gained the `droplet_carousel_edge.dart` →
  `carousel_edge.frag` shader-family mapping required by the concurrent runtime
  addition when resolving recipes; no registry output is committed here.

## Counts for root/agent docs

- Component pages: **31 → 33**
- Layers/filters: **Components/Motion/Blocks (3) → Primitives/Controls/
  Navigation/Motion/Blocks (5)** with counts 4 / 13 / 7 / 5 / 4
- Route placements: **92 (unchanged)**
- Distinct demo source files: **71 (unchanged)**
- Reference articles: **31 → 33**
- CLI manifest sources: **71 (unchanged)**; owner slugs **31 → 32**
- Compile-checked snippets: **48 → 52**; resolved documented properties:
  **457 → 487**
- Browser smoke count assertions updated from `31 live demonstrations` to
  `33 live demonstrations`, and the docs filter assertions now cover all five
  layers (4 / 13 / 7 / 5 / 4).

## Remaining concerns

- `DropletFloatingTabBar` is not exported by `package:droplets_ui`; the
  Floating Tab Bar page is honest about installing editable helper source.
  When the floating bar is promoted to the public widget API, update the page
  source mapping, article API name/properties, command manifest and counts
  together.
- Browser smoke assertions were updated but the full browser walkthrough was
  not executed in this pass. Catalog visual captures and the pinned
  `--catalog-manifest` audit (which still tracks the older 25 upstream pages)
  do not include the new Carousel and Floating Tab Bar pages; they continue to
  cover the older pinned inventory.
- Existing fidelity gaps remain as recorded in the Carousel, Tabs and
  Floating Tab Bar measurement documents (endpoint refraction, lens
  magnification/motion amplitude and local light surface calibration).
