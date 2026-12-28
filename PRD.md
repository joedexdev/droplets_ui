# Product Requirements Document — Liquid UI for Flutter

**Specification:** 1.1 · Architecture V3 · Flutter-native public API  
**Date:** 2026-12-06  
**Status:** Approved architectural direction; implementation and measured acceptance pending  
**Audience:** Autonomous AI coding agents, Flutter engineers, graphics engineers and maintainers  
**Product / public package:** Liquid Glass UI (droplets_ui; owner-approved name, unpublished development-preview candidate).
**Primary upstream:** https://github.com/bilalgursen/liquid-glass

> Build a native Flutter rendering and interaction library that preserves the original web project's optical character and liquid motion, while minimizing incremental GPU time, memory traffic, latency and energy use. Use a unified optical/geometry/physics model and public Flutter APIs. Do not mistake a proposed optimization for a measured result.

**Revision 1.1:** Preserves the original V3 technical specification and performance/fidelity acceptance criteria; replaces the draft `Glass*` public interface with a single Flutter-native `Liquid*` API, modern stable Dart/Flutter baseline, composition and compatibility tests. §4 is authoritative for the public API.

**Implementation note (2026-12-08):** The pinned original WebGL shader now has 13 reproducible reference scenes. A production edge-profile surface, typed material/source/quality controls and basic Flutter-native controls are implemented. The first matched Windows profile matrix supports retaining runtime shaders as the default and keeping Flutter GPU optional: the results are workload-dependent and have severe tail latency and memory pressure. See `docs/STATUS.md`, `docs/performance.md` and `reference/results/`. This is an interim engineering decision, not a relaxation of any fidelity or performance acceptance criterion.

**Subsequent production integration checkpoint:** See `docs/production-milestone.md` for measured specialized profiles, bounded smooth-union optics, shared scene capture, native controls/overlays and sustained retained-background profile trials. Shared scene and explicit preflight pixels matched exactly, but shared scene did not lower median raster tail; live ordering and pressed lighting remain incomplete. Runtime shaders remain the foundation; the optional full-production GPU candidate must pass its independent gates. The complete specification below remains normative.

## 0. Agent operating contract

This document is the implementation specification, not a claim that code or benchmarks already exist. The agent must produce working, tested software and supporting evidence; an architecture diagram, mockup, stub or screenshot alone is not completion.

### 0.1 Non-negotiable decisions

- **MUST** use Dart for public APIs, scene management and motion; GLSL for GPU optics and geometry; Flutter Runtime Shaders as the production foundation; Impeller as the preferred native GPU path.
- **MUST** maintain one authoritative optical model, one geometry model, one physics model, one scene coordinator and one rendering-plan abstraction. Backend-specific entry points and capability adapters are allowed; parallel implementations of the same material or spring equations are not.
- **MUST** support live compositor inputs and explicit textures without pretending they are interchangeable public Flutter objects. Retained textures, atlases and advanced GPU passes are optional optimizations governed by correctness and measurements.
- **MUST** preserve the upstream project's distinctive appearance and interaction behavior as the primary reference. Apple/UIKit-like materials may be additional, independently calibrated profiles, not replacements for the original.
- **MUST** use public Flutter APIs for the default package. Do not require a custom engine, private engine hooks, WebView, native graphics plugin, Rust, C++ or direct Metal/Vulkan integration. Flutter GPU may be offered through an isolated optional extension only after capability and build validation.
- **MUST** prefer measured performance at equivalent quality, freshness and behavior over claimed FPS, technology labels or theoretical sampling counts.
- **MUST** implement the public `pkg/droplets_ui` package using the familiar `Liquid` + Flutter widget name convention, standard Flutter contracts, typed contextual APIs for Dart dot shorthand, and a single regular import. Follow §4 and test compatibility before freezing the API.
- **MUST** keep normal Flutter text, focus, hit testing, semantics and input responsive. No custom canvas-only widget system that discards accessibility.
- **MUST NOT** ship fabricated benchmark numbers, unsupported platform claims, silent reductions in quality presented as parity, or fake implementations of GPU operations.
- **MUST NOT** silently reset user changes, force-push, overwrite unrelated files, publish packages, or make external write actions without authorization. Work in a dedicated project/branch and keep reproducible commits.

### 0.2 Execution procedure

1. Inspect the existing workspace, Git status, toolchain, host resources and relevant project instructions. Preserve existing work. If starting from an empty workspace, create the repository structure in §12.
2. Clone upstream and each of the five reference repositories into a separate read-only research area or fetch their exact source if cloning is blocked. Record resolved commit SHAs, licenses, dates and package versions. Do not treat a floating `main` URL as a reproducible pin.
3. Build an evidence ledger mapping every adopted technique to source files, license decisions and local validation. If source access is unavailable, mark it blocked and do not invent its contents.
4. Implement stages in §15; run narrow tests as each slice is completed. Resolve blockers with bounded experiments, prefer stable public APIs, and record architecture decisions (ADRs).
5. Keep `docs/STATUS.md` current with completed requirements, failing tests, unsupported capabilities, open issues and exact resume commands. Commit meaningful tested increments. Never call a phase complete on static inspection alone when it requires execution.
6. Deliver an installable example, reproducible builds, automated tests, benchmark harness, raw measurement artifacts and a final requirement-by-requirement acceptance matrix. Mark missing device evidence as pending; do not substitute emulator results for physical GPU acceptance.

**Normative language:** MUST = release requirement; SHOULD = default unless a documented, measured reason justifies deviation; MAY = optional. P0 = blocking core release; P1 = required for full product release; P2 = stretch/experimental. A blocked P0 cannot be silently downgraded.

## 1. Product definition

### 1.1 Problem

Typical Flutter glass implementations are simple translucent surfaces or blur filters. They do not reproduce a lens that refracts the underlying content, changes its geometry under interaction, merges with adjacent lenses, or moves naturally using springs. More elaborate approaches risk redundant framebuffer copies, expensive offscreen passes, excessive texture samples, stale snapshots and fragile platform-specific code.

### 1.2 Vision

A developer can add a glass surface or accessible glass control to an ordinary Flutter app, obtain convincing dynamic optics and responsive interaction, and use the same material and motion semantics across compatible platforms. An optional scene scope enables coordinated resource sharing. The implementation chooses the least expensive **correct** execution plan for the requested appearance and backdrop freshness.

### 1.3 Users and use cases

| Persona | Need | Success |
|---|---|---|
| Flutter application developer | Add glass without rewriting layout or app architecture | Minimal setup, documented defaults, conventional Flutter composition |
| UI designer | Reproduce the original liquid material and motion | Tunable, repeatable profiles with reference examples |
| Performance-sensitive mobile developer | Keep scrolling and input fluid on midrange phones | Measured incremental costs, bounded memory, predictable degradation |
| Advanced graphics developer | Build custom groups, lenses and transitions | Low-level primitives and opt-in advanced passes |
| Maintainer | Upgrade Flutter without rewriting the engine | Stable public API, capability probes, narrow adapters, CI compatibility matrix |

### 1.4 Goals and non-goals

**Goals:** real refraction on supported sources; original optical and interaction parity; reusable primitives; batching and independent cache invalidation; cross-platform functional behavior with explicit fidelity levels; themeability, accessibility and deterministic testing; physical device evidence; clean package distribution.

**Non-goals:** recreating browser DOM capture or React components internally; reproducing Apple's private implementation or claiming exact Apple parity without evidence; full general-purpose 3D engine or physical ray tracing; universal zero-copy framebuffer access; guaranteeing 120 Hz on all hardware; adopting all five competitor packages as dependencies; mandatory GPU preview APIs; maintaining native plugins per OS; supporting arbitrary protected video or platform-view capture by bypassing restrictions.

### 1.5 Product scope and release tiers

| Tier | Scope | Release condition |
|---|---|---|
| Core alpha | Scene, materials, Surface, Lens, Group, local and live paths, fallback, spring model, example | P0 functional and shader tests pass; device limitations documented |
| Core beta | Retained source, resource budgets, adaptive policy, baseline controls, benchmark comparisons | P0 acceptance plus retained correctness and physical-device profiling |
| 1.0 | Stable public API, broad controls, portability matrix, docs, tests, calibrated original profile | All P0 and P1 requirements, or explicit scope approval for exclusions |
| Advanced extension | Flutter GPU multipass execution, complex geometry/blur optimizations | Independent package compatibility and measured value; may remain experimental |

## 2. Research and provenance

The previous design review identified the following six upstream/reference projects. Treat their techniques as research inputs, not automatic dependencies or proof of relative speed. Previous review retrieved source via GitHub; direct clone was reported blocked. No identical-scene benchmark has been performed by this project.

| Project | Repository | Adopt / investigate | Guardrail |
|---|---|---|---|
| Original Liquid Glass | https://github.com/bilalgursen/liquid-glass | Optical equations, spring constants, stretch/cohesion, moving lenses, gather/sweep transitions | Port model and behavior, not DOM/WebGL infrastructure |
| liquid_glass_renderer | https://github.com/whynotmake-it/flutter_liquid_glass | Bounds, geometry caches, nested glass, GPU passes | Do not force Flutter GPU on every consumer |
| g1455 | https://github.com/PlugFox/g1455 | Retained region capture, atlas packing, invalidation, diagnostics, device profiling | Proxy freshness can lag; no claims of arbitrary external texture capture |
| liquid_glass_widgets | https://github.com/sdegenaar/liquid_glass_widgets | Interior fast paths, shared frost, shader budget tests, widget accessibility | Compare equivalent visual workloads; avoid duplicate optical implementations |
| Liquidum | https://github.com/mohamedalsamrai/liquidum | Native reference calibration, motion trace comparison, material validation | Native appearance is secondary to original web profile |
| liquid_glass_easy | https://github.com/AhmeedGamil/liquid_glass_easy | Analytic gradient propagation, separate batching and blending, shader variants | Verify backend-specific constraints and license before reuse |

### 2.1 Source inspection checklist (P0)

- Original: locate current `engine.ts`, `dom-snapshot.ts`, `glass-layer.tsx`, `glass-lens.tsx`, control runtime/physics/tokens and gather/sweep modules (paths may have changed). Trace optical equations, render ordering, sampling kernels, coordinate conventions, animation state, design tokens and all exported public controls. Produce a component parity matrix with source anchors and SHAs.
- Renderer: inspect `packages/liquid_glass_renderer/lib/src/rendering/liquid_glass_render_object.dart`, geometry code, capture APIs and `test/src/backdrop_optimization_test.dart`.
- g1455: inspect `lib/src/proxy/proxy_atlas.dart`, `lib/src/surface/glass_host.dart`, shader sources, performance documentation and measurement methodology. Confirm replay latency, source restrictions and dirty handling in the pinned revision.
- Widgets: inspect `lib/src/renderer/glass_backdrop_group.dart`, `test/perf/shader_tap_budget_test.dart`, shader code and calibration policies.
- Liquidum: inspect `lib/src/glass_backdrop.dart`, `shaders/glass.frag`, spring implementations and native comparison assets/methodology.
- Easy: inspect `lib/src/widgets/lens/liquid_glass_blender.dart`, `lib/assets/shaders/metaball_glass.frag`, Skia variants, uniform packer and backend selection.
- For each: record exact license and required notices. Use source reuse only when permitted and retain attribution. If licensing is incompatible or unclear, independently implement the technique from its documented behavior; do not copy protected source. Use original and native screenshots only as allowed; use synthetic test backgrounds by default.

### 2.2 Official Flutter references (verify against pinned SDK)

- Runtime shader language, uniforms, shader asset declaration and image filters: https://docs.flutter.dev/ui/design/graphics/fragment-shaders
- Shader filter contract: https://api.flutter.dev/flutter/dart-ui/ImageFilter/ImageFilter.shader.html
- Capability check: https://api.flutter.dev/flutter/dart-ui/ImageFilter/isShaderFilterSupported.html
- Backdrop sharing and overlap constraints: https://api.flutter.dev/flutter/widgets/BackdropFilter-class.html
- Group constructor: https://api.flutter.dev/flutter/widgets/BackdropFilter/BackdropFilter.grouped.html
- Impeller: https://docs.flutter.dev/perf/impeller
- Render-to-texture orientation changes: https://docs.flutter.dev/release/breaking-changes/opengles-render-to-texture-top-down
- Profiling: https://docs.flutter.dev/tools/devtools/performance
- Flutter GPU source and documentation: https://github.com/flutter/flutter/tree/master/engine/src/flutter/lib/gpu (resolve exact path in pinned SDK; inspect its status and build requirements).

At specification time, runtime fragment shaders are documented for Skia and Impeller, while custom shader image filters are Impeller-specific. The public API automatically provides filter input bindings. Do not assume newer APIs, optional uniforms, arbitrary render targets, shared shader-filter output or GPU interop work on older releases. Record the tested stable Flutter/Dart minimum and exact engine hash; start with the Flutter 3.50 / Dart 3.14 stable baseline in §4.2, exact patch confirmed at phase 0. Flutter GPU API maturity and platform availability must be re-verified on that release. Never use `master` in production CI as the only compatibility signal.

## 3. Architecture decision — one engine, thin execution adapters

```mermaid
flowchart TD
  W[Flutter widgets and primitives] --> S[DropletScene coordinator]
  S --> P[Physics and interaction state]
  S --> G[Geometry and material model]
  P --> R[Dependency-driven render planner]
  G --> R
  R --> B[Backdrop source contract]
  B --> L[Local / supplied content]
  B --> C[Retained explicit texture / atlas]
  B --> I[Implicit live compositor input]
  R --> O[Shared optical shader library]
  L --> E[Execution adapters]
  C --> E
  I --> E
  O --> E
  E --> F[Runtime shaders and Flutter compositor]
  E -. optional .-> U[Flutter GPU extension]
  F --> D[Display and crisp foreground]
  U --> D
```

### 3.1 Layering and ownership (ARCH-01, P0)

- Widgets depend on engine public contracts. Engine must not depend on the widgets package or optional GPU package.
- Core models and physics must remain testable as plain Dart wherever practical; no GPU imports in mathematical logic.
- Rendering plans describe required operations, bounds, dependencies, fidelity and freshness constraints. They do not require an exposed framebuffer or a literal GPU render graph API.
- Runtime-shader adapter owns `dart:ui` shader/filter/picture bindings. The optional advanced adapter owns its resource handles and conversion/composition path. Shared source GLSL is authoritative, with generated or included entry points as permitted by the target toolchain.
- Scene owns resource lifetime and surface registration per view/scene; no global mutable scene singleton. Immutable compiled programs may be cached per compatible runtime; mutable shaders and images obey ownership rules.
- Widgets own layout, input, semantics and foreground. The engine owns optical paint only. Separate fixed logical layout from animated visual deformation unless requested by the component.

### 3.2 What unification means (ARCH-02, P0)

One set of geometry equations, material definitions, motion parameters, coordinate conventions, shader schema, render operation definitions and diagnostics. Do **not** use one monolithic shader with every effect enabled. Specialize shader entry points for clear, frosted, merged, local and advanced operations from shared modules. Backend adapter differences should cover input sampling, available uniforms, coordinate conversion, execution passes and format constraints only. A fallback is an explicitly different fidelity level, not a second optical engine.

### 3.3 Architecture constraints

| Constraint | Required approach |
|---|---|
| Implicit backdrop is not public `ui.Image` | Model an implicit compositor binding separately from an explicit texture; do not implement `acquire()` as a fake synchronous texture getter |
| Runtime effects cannot perform arbitrary GPU graph operations | Lower supported operations to Flutter layers, draws and filters; reject or substitute unsupported operations with disclosed capabilities |
| Multiple filters may not fuse | Separate shared input capture from shared shader execution; profile actual copies and passes |
| Overlap and nested surfaces | Explicit backdrop ancestry and z-order, grouping eligibility and exclusion rules |
| Backdrop reach extends beyond silhouette | Compute output clip and input sampling footprint separately; verify engine semantics with edge tests |
| Resource ownership differs by adapter | Use opaque leased handles and disposal contracts; never assume zero-copy texture import |
| Platform support differs | Capability probes plus target SDK/device tests; do not infer fidelity from OS name |

## 4. Public API and developer experience (API-01–08, P0/P1)

**Approved API direction (revision 1.1): Flutter-first, `Liquid`-prefixed widgets, not a separate application framework.** The public package is `pkg/droplets_ui`, with pubspec name `droplets_ui` and entry point `package:droplets_ui/droplets_ui.dart`. The original web project's signature interactions and SwiftUI's material/grouping/identity concepts inform behavior, but Flutter's widget conventions govern naming and composition. This section supersedes all former `Glass*` public API examples. The V3 optical/geometry/physics architecture, portability constraints and performance gates are unchanged.

### 4.1 API-01 — Naming and composition (P0)

A Flutter developer should be able to predict the class name and argument names without studying our renderer. For a known Flutter widget, prefix its familiar name with `Liquid` and retain the relevant constructor semantics. Do not arbitrarily rename `onChanged`, `onPressed`, `selectedIndex`, `onDestinationSelected`, `controller`, `focusNode`, `child`, `children`, `builder`, `padding`, `shape`, `style`, `key`, `enabled`, `value` or `semanticLabel`. Use the original Flutter parameter name when that reference widget supports it; do not add meaningless flags just for symmetry. A `null` callback disables controls where Flutter uses that convention. Public constructors use named parameters, `required` where appropriate, `super.key`, sound null safety and `const` where configuration permits. State belongs to the caller by default, not a new state-management framework.

- One canonical naming scheme, no parallel unprefixed/aliased widget family, no `Glass*` public aliases for a new API. `DropletSurface`, `DropletAnimatedLens`, `DropletGroup`, `DropletAnimatedMorph` and original-specific controls are justified new concepts, not wrappers for generic layout widgets.
- Use `Row`, `Column`, `Stack`, `Padding`, `Align`, `Text`, `Icon`, `Image`, `Container`, `ListView`, `Scaffold`, `MaterialApp`, `CupertinoApp`, `Navigator`, existing routes and input controllers directly. Do not build `DropletRow`, `DropletText`, `DropletApp`, `DropletScaffold` or a mandatory navigation system. No required extension methods or fluent chains on every `Widget`.
- Reuse Flutter's `Color`, `ColorScheme`, `ShapeBorder`, `OutlinedBorder`, `BorderRadiusGeometry`, `EdgeInsetsGeometry`, `AlignmentGeometry`, `Size`, `BoxConstraints`, `TextStyle`, `ButtonStyle`, `WidgetState`, `WidgetStateProperty<T>`, `WidgetStatesController`, `FocusNode`, `TextEditingController`, `TabController`, `RangeValues`, `ButtonSegment<T>`, `NavigationDestination` and existing route/menu descriptors where semantically suitable. Reuse rather than re-export Flutter wholesale. New types only for liquid-specific concepts. Do not clone Flutter's `ButtonStyle` or controller classes.
- For corresponding controls, preserve relevant modern Flutter constructor arguments and callbacks; the pinned SDK signature is authoritative. If an argument is inapplicable to an optical component (e.g. Material ink painting), record the difference and rationale in a compatibility table. Never accept a parameter and silently ignore it. No blanket promise of source-identical constructors for every optional property. Support standard keys, const constructors, form validation and theme conventions where applicable.
- Separate behavior, layout and semantics from optical paint. Reuse Flutter's public behaviors and widgets when possible, suppress or adapt conflicting opaque backgrounds only via supported properties. Avoid rebuilding or re-layout on shader-only changes. Do not hide input from assistive technologies or impose external state dependencies.

### 4.2 API-02 — Modern Dart and Flutter baseline (P0)

Target Flutter **3.50 stable family and Dart 3.14** as the initial minimum product/tooling baseline, as of 2026-12-06. Phase 0 must pin the exact current stable patch and engine hash, verify the SDK pairing locally, and test all APIs against it. Suggested initial constraints: `environment: {sdk: '>=3.14.0 <4.0.0', flutter: '>=3.50.0'}`; keep the actual tested constraints synchronized across workspace packages. Do not lower this floor simply to retain obsolete API patterns without product approval. Test latest stable in CI and maintain a documented upgrade policy. Optional Flutter GPU stays isolated and may have stricter constraints.

- **Dot shorthand** (Dart 3.10+): design concrete typed arguments so users can write `material: .clear`, `quality: .auto`, `motion: .elastic`, `EdgeInsets inset = .all(16)`, `alignment: .center`, `mainAxisSize: .min` and `style: .new(...)` when the contextual type defines those static members/constructors. Support ordinary fully qualified spelling equally. Do not use `Object?`, `dynamic`, string-based enums or broad generic types that destroy contextual inference. Dot shorthand does not infer a subtype from a `ShapeBorder` context: use `shape: const StadiumBorder()` or `RoundedRectangleBorder(...)` explicitly; `child: .new(...)` is not a shortcut for arbitrary `Widget` subclasses. Verify all shorthand examples through actual analyzer/compiler tests.
- **Primary constructors** (stable Dart 3.13+): prefer concise declarations for immutable models/simple widgets where they preserve `const`, `super.key`, field annotations, initialization, assertions and public docs; use conventional named constructors when clearer or required for invariants. Do not mechanically rewrite complex lifecycle/validation code. No experimental syntax or unnecessary code generation.
- Use records and destructuring for local multiple-return values and cache/planner keys; sealed classes and exhaustive pattern switches for internal source/plan variants; final/interface/base class modifiers only where they communicate intended extension contracts; enhanced enums for finite policies, collection `if`/`for`/spread and null-aware collection elements for composition. Use typed generics, inference, immutable values and `const` subtrees. Avoid `dynamic`, speculative abstractions and premature micro-optimizations; profile hot paths and avoid short-lived per-frame allocations.
- Modern Flutter: `WidgetStateProperty` rather than deprecated `MaterialStateProperty`; `RadioGroup<T>` for shared radio selection and keyboard behavior rather than legacy `groupValue` / `onChanged` on each radio; `TextScaler` not deprecated text-scale-factor assumptions; current `Color` APIs (e.g. `withValues(alpha: ...)`), `MediaQuery` targeted accessors, `PopScope` where applicable, `Shortcuts`/`Actions`, `Focus` and `Semantics`. Use the public APIs of the pinned SDK; migrations must be analyzer-clean with no blanket deprecated-member suppressions. Prefer targeted inherited dependencies and `Listenable`/paint invalidation to broad rebuilds.
- Use Dart pub workspaces (with workspace members and `resolution: workspace` in members as supported by pinned SDK), Flutter's stable Widget Preview tool for an opt-in component gallery/previews, DevTools/FrameTiming and ordinary Flutter tests. Previews must not be required runtime dependencies and cannot replace physical GPU evidence. Follow Effective Dart, `flutter_lints`, strict casts/inference/raw-types in analyzer config where appropriate, formatting and `dart fix --dry-run` during upgrades. Lints should promote readability rather than enforce shorthand everywhere. Use new stable features only where beneficial; no Rust/FFI/native plugin dependency just because newer SDK interop exists.

Official references (verify locally against pinned SDK):
- https://flutter.dev/blog/whats-new-in-flutter-3-50
- https://dart.dev/language/dot-shorthands
- https://dart.dev/language/primary-constructors
- https://dart.dev/resources/language/evolution
- https://dart.dev/language/records
- https://dart.dev/language/collections
- https://dart.dev/tools/pub/workspaces
- https://docs.flutter.dev/release/breaking-changes/radio-api-redesign
- https://docs.flutter.dev/release/breaking-changes/material-state
- https://docs.flutter.dev/release/whats-new
- https://api.flutter.dev/flutter/material/SegmentedButton-class.html
- https://api.flutter.dev/flutter/material/NavigationBar-class.html

### 4.3 API-03 — Canonical widget catalog and compatibility map (P0/P1)

Implement the following names as the product contract, with signatures derived from the Flutter counterpart (not the original React prop spelling). Core primitives are P0; remaining controls follow §9 and the parity audit. `DropletButton` is the original's default elastic glass action, not a generic replacement for every button style. `DropletFilledButton`, `DropletOutlinedButton`, `DropletTextButton` are familiar semantic/style variants sharing the same internal button implementation. Use actual public widgets, not a duplicated renderer or a confusing set of typedef aliases. Extra named constructors only when useful, not a second competing set of names.

| Existing Flutter concept | Canonical Liquid API | Required familiar contract / notes |
|---|---|---|
| Material/surface composition | `DropletSurface` | `child`, `shape: ShapeBorder?`, `padding: EdgeInsetsGeometry?`, `material: DropletMaterial?`, `motion: DropletMotion?`; passive by default |
| Custom moving effect | `DropletAnimatedLens` | Reusable lens with `child` and geometry/animation contract; no implicit button semantics |
| BackdropGroup / SwiftUI effect container | `DropletGroup`, `DropletGroup.merge` | `child`, scoped batching vs explicit cohesion, optional shared material, identity namespace |
| Button family | `DropletButton`, `DropletFilledButton`, `DropletOutlinedButton`, `DropletTextButton` | `onPressed: VoidCallback?`, `child`, `style: ButtonStyle?`, focus/hover/long-press options where applicable, `.icon` constructors; filled/tonal variant where meaningful |
| IconButton | `DropletIconButton` | `icon`, `onPressed`, `tooltip`, `iconSize`, `style`, `isSelected`, `selectedIcon` where applicable |
| Switch | `DropletSwitch` | `value: bool`, `onChanged: ValueChanged<bool>?`; controlled state and dragging |
| Checkbox | `DropletCheckbox` | `value: bool?`, `tristate`, `onChanged: ValueChanged<bool?>?` |
| Radio + RadioGroup | `DropletRadio<T>` | `value: T`, enabled/optional toggleability; works with standard `RadioGroup<T>(groupValue:, onChanged:, child:)`; verify native registration/semantics via public API; no legacy radio API |
| Slider | `DropletSlider` | `value`, `onChanged`, `min`, `max`, `divisions`, `label`, `onChangeStart`, `onChangeEnd` |
| RangeSlider | `DropletRangeSlider` | Flutter `RangeValues`, `RangeLabels`, `onChanged`, bounds and divisions |
| SegmentedButton | `DropletSegmentedButton<T>` | `segments: List<ButtonSegment<T>>`, `selected: Set<T>`, `onSelectionChanged: ValueChanged<Set<T>>?`, multi/empty selection rules and indicators |
| CupertinoSlidingSegmentedControl | `DropletSlidingSegmentedControl<T>` | `children: Map<T, Widget>`, `groupValue: T?`, `onValueChanged: ValueChanged<T?>`, traveling selection lens |
| TabBar | `DropletTabBar`, `DropletTabBar.secondary` where appropriate | `tabs: List<Widget>`, `controller: TabController?`, `onTap`, `isScrollable`; works with `DefaultTabController` and normal `TabBarView` |
| NavigationBar | `DropletNavigationBar` | `destinations: List<Widget>` using ordinary `NavigationDestination`, `selectedIndex`, `onDestinationSelected`, label and safe-area conventions |
| AppBar | `DropletAppBar` | `PreferredSizeWidget`, `title`, `leading`, `actions`, `bottom`, `automaticallyImplyLeading`, `toolbarHeight`; plugs into `Scaffold.appBar` |
| Card | `DropletCard` | `child`, `margin`, `shape`, `clipBehavior`, familiar sizing; do not silently add padding |
| TextField | `DropletTextField` | `controller`, `focusNode`, `decoration: InputDecoration?`, `onChanged`, `onSubmitted`, `keyboardType`, `obscureText`, selection/IME |
| TextFormField | `DropletTextFormField` | `validator`, `onSaved`, `autovalidateMode`, `initialValue`/`controller` rules, standard `Form`/`FormState` integration |
| SearchBar / SearchAnchor | `DropletSearchBar`, `DropletSearchAnchor` | `SearchController` where relevant, `suggestionsBuilder`, search lifecycle; original expand/morph behavior |
| DropdownMenu / MenuAnchor / PopupMenuButton | `DropletDropdownMenu<T>`, `DropletMenuAnchor`, `DropletPopupMenuButton<T>` | Existing entries/controllers/builders/items where meaningful; standard selection callbacks, overlay lifecycle |
| ExpansionTile | `DropletExpansionTile` | `title`, `children`, `initiallyExpanded`, `onExpansionChanged`, native controller when compatible |
| Dialog / AlertDialog | `DropletDialog`, `DropletAlertDialog`, `showDropletDialog<T>` | `child` or `title`/`content`/`actions`; standard typed route result, barrier, focus, Navigator integration |
| BottomSheet | `DropletBottomSheet`, `showDropletModalBottomSheet<T>` | `builder`/`child` as appropriate; route result and dismissal, keyboard/safe area; `isScrollControlled` |
| Badge / SnackBar / progress | `DropletBadge`, `DropletSnackBar`, `DropletLinearProgressIndicator`, `DropletCircularProgressIndicator` | Match meaningful SDK properties; use normal `ScaffoldMessenger` via compatible composition or documented helper, no claim of subtype compatibility until tested |
| Original action/gesture primitives | `DropletActionButton`, `DropletButtonGroup`, `DropletSlideToConfirm`, `DropletPopover`, `DropletToast` | Distinct upstream behavior, only introduce custom callbacks when Flutter has no equivalent |
| Original liquid transitions | `DropletAnimatedMorph`, `DropletAnimatedGather`, `DropletAnimatedSweep` | Standard `Animation<double>`/route composition where appropriate; scoped identity continuity and interruption |

A conventional counterpart is not a reason to reproduce every framework widget. Keep catalog purposeful; every component above maps to a required interaction or a useful surface. Phase 0 records any additional actual upstream behaviors and §9 gates them. Do not silently drop an existing PRD requirement: a broader upstream accordion/panel/menu maps to composition or explicit controls as appropriate, with evidence.

### 4.4 API-04 — Zero-configuration usage and dot shorthand examples (P0)

All snippets below are **normative target examples**, not claims of implemented code. Agent must make these compile as fixtures using only normal Flutter imports and `droplets_ui.dart`, with missing application state/callbacks defined in fixtures. A standalone surface/control works without `DropletTheme`, `DropletScene`, init calls, texture acquisition or manual shaders. The engine safely chooses standalone resource ownership; a shared scope enables more optimizations but never changes intended appearance. Startup must avoid repeated shader loads, blank controls and unhandled errors.

```dart
import 'package:flutter/material.dart';
import 'package:droplets_ui/droplets_ui.dart';

DropletFilledButton(
  onPressed: save,
  child: const Text('Save'),
)

DropletSwitch(value: enabled, onChanged: setEnabled)

DropletSlider(
  value: volume,
  onChanged: setVolume,
  divisions: 10,
)

DropletSurface(
  material: .clear,
  shape: const StadiumBorder(),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  child: Row(
    mainAxisSize: .min,
    children: [
      const Icon(Icons.auto_awesome),
      const SizedBox(width: 8),
      const Text('Hello'),
      ?optionalTrailingWidget,
    ],
  ),
)
```

`padding` is typed `EdgeInsetsGeometry?`, which does not declare `.symmetric`; the example therefore uses explicit `const EdgeInsets.symmetric(...)` for that parameter. The shorthand is intentionally valid for `EdgeInsets`-typed local variables (e.g. `const EdgeInsets inset = .symmetric(horizontal: 16, vertical: 12);`). Preserve the more flexible geometry type instead of narrowing the API just to enable syntactic sugar. Likewise use `const EdgeInsets.all(16)` for `EdgeInsetsGeometry?` properties. All other shorthand is checked in context, never guessed.

```dart
DropletButton(
  material: .tinted(Colors.blue),
  motion: .elastic,
  style: const ButtonStyle(
    shape: WidgetStatePropertyAll(StadiumBorder()),
  ),
  onPressed: save,
  child: const Text('Save'),
)

DropletSurface(
  material: .frosted,
  child: ListTile(
    leading: const Icon(Icons.person),
    title: const Text('My account'),
    onTap: openAccount,
  ),
)

DropletGroup.merge(
  cohesion: 18,
  child: Row(
    mainAxisSize: .min,
    children: [
      DropletButton(onPressed: create, child: const Text('Create')),
      DropletIconButton(onPressed: add, icon: const Icon(Icons.add)),
    ],
  ),
)
```

```dart
DropletSlidingSegmentedControl<String>(
  groupValue: range,
  onValueChanged: setRange,
  children: const {
    'day': Text('Day'),
    'week': Text('Week'),
    'month': Text('Month'),
  },
)

DropletSegmentedButton<String>(
  segments: const [
    ButtonSegment(value: 'day', label: Text('Day')),
    ButtonSegment(value: 'week', label: Text('Week')),
  ],
  selected: selectedRanges,
  onSelectionChanged: setSelectedRanges,
)

RadioGroup<String>(
  groupValue: plan,
  onChanged: setPlan,
  child: const Row(children: [
    DropletRadio<String>(value: 'basic'),
    DropletRadio<String>(value: 'pro'),
  ]),
)
```

### 4.5 API-05 — Theming, materials, motion and style (P0)

`DropletTheme` is an inherited, subtree-scoped theme with `DropletThemeData` (`of`, `maybeOf`, `copyWith`, `lerp`, equality, diagnostics); resolve defaults from ordinary Flutter theme, brightness, platform and accessibility settings. The original calibrated optical profile is default. Optional reference profiles are independently calibrated, never changed implicitly for performance. `DropletScene` is optional advanced resource/scheduling scope, separate from inherited appearance; a `DropletTheme` at app root may establish an appropriate per-view coordinator automatically, and nested theme overrides must reuse a compatible scene. No global mutable singleton. A route/overlay must see the relevant theme and scene or establish a documented safe boundary; ensure `MaterialApp.builder` placement covers navigator overlays. No duplicate automatic scene per control when a compatible scope exists.

```dart
MaterialApp(
  builder: (context, child) => DropletTheme(
    data: const DropletThemeData(
      material: .clear,
      motion: .elastic,
      quality: .auto,
    ),
    child: child!,
  ),
  home: const HomePage(),
)
```

Three configuration levels: zero-config sensible defaults; ordinary Flutter `style`/shape/padding plus liquid material and motion presets; advanced `DropletOptics` tuning via `DropletMaterial.copyWith`. Do not require `DropletStyle` as another style object for every control. Use `ButtonStyle` for button properties and appropriate native properties for other controls, with liquid-specific theme data only for genuinely new parameters. Resolve precedence deterministically: explicit widget values > component-specific Liquid theme defaults > general Liquid theme > SDK-derived defaults. System accessibility constraints and truthful capability/freshness limits override decorative preferences when needed; document exceptions. State-dependent style resolution follows `WidgetStateProperty`; callers may use `WidgetStatePropertyAll` and `resolveWith`, not a proprietary state resolver. Shape in button style and surface geometry must agree; avoid nested incompatible clips or duplicate paint. Custom unsupported ShapeBorder types may use validated path/distance representation or documented fallback, not a pretend analytic SDF.

```dart
DropletCard(
  material: DropletMaterial.clear.copyWith(
    tint: Colors.teal.withValues(alpha: 0.12),
    optics: const DropletOptics(
      refraction: 1.2,
      dispersion: 0.6,
      thickness: 12,
    ),
  ),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(24),
  ),
  child: content,
)
```

### 4.6 API-06 — App integration, overlays and signature behavior (P1)

```dart
Scaffold(
  extendBody: true,
  appBar: DropletAppBar(title: const Text('Explore')),
  body: Stack(
    fit: .expand,
    children: [
      Image.asset('assets/wallpaper.jpg', fit: .cover),
      Center(
        child: DropletCard(
          child: DropletSwitch(value: enabled, onChanged: setEnabled),
        ),
      ),
    ],
  ),
  bottomNavigationBar: DropletNavigationBar(
    selectedIndex: selectedIndex,
    onDestinationSelected: selectDestination,
    destinations: const [
      NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
      NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
      NavigationDestination(icon: Icon(Icons.settings), label: 'Settings'),
    ],
  ),
)
```

```dart
final confirmed = await showDropletDialog<bool>(
  context: context,
  builder: (context) => DropletAlertDialog(
    title: const Text('Delete item?'),
    content: const Text('This action cannot be undone.'),
    actions: [
      DropletTextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      DropletFilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Delete'),
      ),
    ],
  ),
);
```

Use standard `Future<T?>` route results, route focus/barrier/safe-area controls, restoration where supported, and existing Navigator APIs. Modal helpers do not need a `DropletApp`. Pass background paint order correctly; transparent bars require real backdrop content and must not promise refraction through an opaque layer. Use standard TabBarView, Form, SearchController and existing focus infrastructure. Examples must include MaterialApp and CupertinoApp coexistence and a nested Navigator/overlay.

```dart
DropletActionButton(
  onPressed: deploy, // Future<void> Function()?; null disables.
  pending: const Text('Deploying…'),
  success: const Text('Deployed'),
  child: const Text('Deploy'),
)
```

This deliberately distinct upstream behavior has a typed async callback rather than ordinary synchronous `VoidCallback`. Require a documented error/retry contract (e.g. `onError` with stack trace and optional error builder), duplicate-action prevention, no fake success, mounted/lifecycle checks, and cancellation semantics that do not pretend to cancel an arbitrary Future. `DropletSlideToConfirm` must support accessible equivalent activation, cancellation/threshold/RTL and no accidental confirmations. Use the ordinary Flutter callbacks for ordinary controls.

Identity morphing: `DropletGroup` scopes optional `glassId: Object?` on participating surfaces, lenses and controls; separate from widget `Key`. The public `DropletAnimatedMorph` primitive may provide an explicit transition scope. Duplicate identities, interrupted transitions, disappearance, group change, transforms, overlays and focus must be deterministic. Only paired surfaces under compatible ownership may share geometry/morph state; no implicit global registry. Match visual surface identity while preserving Flutter's normal Element/State lifecycle.

```dart
DropletGroup(
  child: expanded
      ? DropletSearchBar(glassId: 'search', controller: searchController)
      : DropletIconButton(
          glassId: 'search',
          onPressed: expand,
          icon: const Icon(Icons.search),
        ),
)
```

### 4.7 API-07 — Public symbols and export boundaries (P0/P1)

| Symbol | Contract | Priority / entry point |
|---|---|---|
| `DropletSurface`, `DropletAnimatedLens`, `DropletGroup` | Shared passive surface, traveling/deforming lens, batching or true SDF merging | P0 / main |
| `DropletTheme`, `DropletThemeData` | Inherited theme and typed defaults | P0 / main |
| `DropletMaterial`, `DropletOptics` | Immutable validated optical presets (`clear`, `frosted`, `tinted(Color)`, `solid(Color)`), custom optics, copyWith; typed concrete contextual arguments | P0 / main |
| `DropletMotion` | Immutable motion spec/presets `standard`, `elastic`, `none`; reduced-motion contract | P0 / main |
| `DropletQuality` | Enum `auto`, `efficient`, `balanced`, `high`, `reference`; no hidden profile switch | P0 / main |
| `DropletScene` | Optional resource ownership, scheduling, capabilities/quality policy; normal app usage needs no explicit scene | P0 / advanced |
| `DropletBackdrop`, `DropletBackdropSource` | Explicit local/retained source boundary, capabilities and freshness; implicit compositor bindings not fake images | P0 source contract/P1 capture boundary / advanced |
| `DropletController` | Optional liquid-specific motion/geometry control only, never replaces normal Flutter controllers | P1 / advanced |
| `DropletCapabilities`, `DropletDiagnostics` | Actual backend, source freshness, quality, fallback reason and counters; read-only | P0 / advanced |
| `DropletAnimatedMorph` and catalog in §4.3 | Accessible controls and transitions built on shared primitives | P1/P2 as §9 / main |

Import `package:droplets_ui/droplets_ui.dart` for all regular UI. `package:droplets_ui/advanced.dart` exports only intentional advanced public capabilities, not internal implementation files or unstable Flutter GPU handles. Flutter GPU extension remains a separate optional workspace package. Shared engine types exposed in signatures are re-exported narrowly; no duplicated wrapper value types with conversion allocations, no dependency cycle. Low-level geometry descriptors remain internal unless genuinely necessary for advanced users; public `ShapeBorder` is the default. No `src/` imports by consumers. Package names for internal engine/GPU may remain provisional, but the requested `pkg/droplets_ui` path and `droplets_ui` package identity are fixed for development; verify pub.dev availability before authorized publication.

### 4.8 API-08 — Public API acceptance and change governance (P0/P1)

- Create `pkg/droplets_ui/test/api/` compile/analyze fixtures for every documented example, both dot-shorthand and fully-qualified spelling, all constructors, generic inference and nullability. In particular validate `const` construction, `style` contextual type, callback assignability, controller/focus ownership and `PreferredSizeWidget` compatibility. Intentionally invalid examples belong only in analyzer negative fixtures. Use public entry points, never internal imports. Compile a separate clean consumer with standard Flutter imports and `droplets_ui` only, no `advanced.dart`, no optional GPU and no manual initialization.
- Add compatibility table `docs/flutter-api-compatibility.md` mapping each public widget to the pinned SDK counterpart, preserved arguments/types, deliberate differences and rationale. Include exact version, API source URL, and executable tests. Validate migration by replacing the familiar widget name with its `Liquid` counterpart in representative real snippets, keeping behavior/state logic intact wherever supported. Do not claim mechanical substitution where differences exist.
- Test app-wide and nested theme inheritance, overlay/navigator boundaries, `RadioGroup` keyboard/semantics, `TabController`/`DefaultTabController`, standard `FormState`, callback disabled/controlled state, generic segmented selection, standard range types, user-provided controllers surviving widget disposal, focus traversal, RTL, text scaling, reduced motion, identity morph and group batching. Include standard widget wrapped in DropletSurface to prove composition without duplicating semantics.
- Keep exported API snapshot (public classes, constructors, parameter names/types/defaults, return types and export library) under version control, review changes as API diffs. Changes to public names require a documented ADR and user approval before stable freeze; after 1.0 follow semantic versioning and deprecation/migration policy. Update API docs, examples and tests together. No public aliases for the earlier draft `Glass*` naming.
- Provide a real widget preview/gallery for each control and important state (idle, pressed, hover, disabled, focus, light/dark, RTL, text scaling, reduce motion, fallback). Previews/goldens are not rendering performance evidence. Compare UI code complexity with normal Flutter examples: one import, no manual shader setup, no required scene and ordinary callbacks. Every component must satisfy V3 render planner, optical fidelity, resource ownership and performance constraints; naming simplification does not change rendering architecture.
- Validate invalid optical values, excessive shape counts, clipping/geometry fallback, hot reload and multi-view lifecycle. Preserve crisp foreground unless explicit label warp requested. Never mask unsupported optical capability with a claim of full fidelity. No per-frame shader compile, CPU readback, broad layout or widget rebuild just to satisfy the new API.

## 5. Optical and geometry requirements

### 5.1 Material model (OPT-01, P0)

The reference model is the pinned web upstream, not an arbitrary physically plausible substitute. Extract exact equations and presets into a documented parameter manifest; convert units explicitly. Include refraction/displacement, bevel/thickness, center transmission, frost/blur, tint, chromatic dispersion, lighting direction, highlights/rim, shadow and reflections where source inputs support them. Do not silently change upstream defaults to reduce cost. Additional profiles must identify their reference and version.

| Parameter family | Required semantics |
|---|---|
| Geometry | Logical dimensions, radius/curvature, thickness, edge width, cohesion and deformation |
| Refraction | Signed displacement in logical pixels, normalized sampling transform, explicit bounds |
| Transmission | Opacity/transmittance, tint and color-space behavior |
| Dispersion | Channel displacement policy, zero-dispersion fast path |
| Frost | Kernel/profile, logical sigma or reference mapping, support radius, quality approximation |
| Light | Direction vector, rim/edge intensity, highlight spread and shadow |
| Reflection | Available source extent and sampling behavior; disable with reason if source cannot supply |
| Motion coupling | Press/drag-induced optical changes derived from shared physics state |

Record exact defaults and equations from upstream during phase 0; this PRD intentionally does not invent constants. Define normalized coordinate systems, alpha and color conventions before porting. Preserve upstream artistic equations even if they are not physically exact. Offer `original`, `clear`, `frosted` presets; native iOS profiles P2 until calibrated independently.

### 5.2 Coordinate and color contract (OPT-02, P0)

- Logical Flutter pixels for public geometry, physical pixels for render targets, explicit DPR and render scale. Use matrices to map shape-local → scene → source/atlas texel → UV. Handle capture origin, clip, transform, padding, target orientation and viewport resize. Snap allocation bounds outward, not animated shape centers.
- Use `FlutterFragCoord()` for runtime-effect coordinates; do not blindly port `gl_FragCoord`, legacy GLES Y-flips or WebGL normalized coordinates. Probe actual adapter orientation with asymmetric fixtures.
- For custom image filters, reserve the engine-bound input sampler and size uniforms per pinned Flutter contract. Keep explicit-source uniform layouts separate where necessary. Test bind order and actual output on each backend.
- Define whether each material operation works in linear or display-referred color. Convert deliberately where required by the reference and target surface; output premultiplied alpha where Flutter requires it. Handle alpha-zero inputs, translucent backgrounds and color gamut without division by zero or fringes. Wide-gamut/HDR parity is optional until proven; disclose SDR limits.
- Test one-pixel lines, color quadrants, gradients, alpha checkerboards, non-integer DPR, fractional translation, rotation and scaling. For unsupported transform cases, provide safe alternative or explicit fallback instead of shifted sampling.

### 5.3 Geometry (GEO-01, P0)

- Use analytic signed distance functions (SDFs) for simple shapes. Positive/negative sign convention, edge smoothing and gradient normalization must be consistent across entry points.
- Prefer exact analytic gradients where valid, including propagated gradients for smooth unions; hardware derivatives may be an adapter specialization only after compile and fidelity tests. Use finite differences as a reference/fallback for difficult cases, not default on every pixel.
- Support union, upstream neck/cohesion behavior, independent batch versus merging semantics and overlap. A merge group yields one coherent silhouette and optical field; simply painting overlapping frosted rectangles fails acceptance.
- Compute conservative bounding rectangles including antialias, deformation envelope, shadow, blur support and maximum refraction/dispersion/reflection reach. Recompute/replan when envelope exceeded. Do not crop the samples needed at an edge.
- Large groups: choose a profiled shape limit per shader variant and platform; spatial partition or cached geometry if necessary. If a connected merge group exceeds the limit, do not arbitrarily split a visible neck; use supported alternative or explicit diagnostic and safe degradation.
- Cache static or sufficiently reusable complex geometry in local coordinates (distance/normal/mask as needed). Do not precompute a texture for simple analytic shapes when slower. Transform movement and optical parameters must not invalidate local geometry unless necessary.

### 5.4 Shader specialization and sampling (OPT-03, P0)

- Early reject outside the surface (unless shadow contributes); cheap interior path when the reference has no displacement, frost or other expensive work; calculate bevel/normal/rim only where needed. Branches must be measured for GPU divergence and precision issues.
- Compile bounded variants: simple clear lens, frosted lens, merged group, optional geometry prepass and transitions. Avoid giant dynamic loops; generate packed uniform layout and compile-time shape capacities from a schema. Shader hot paths must not allocate resources or compile shaders per frame in Dart.
- Use appropriate bilinear filtering, shared prefilter results and explicit padding; compare reference kernel with separable/downsampled approximation at equivalent quality. Runtime shaders cannot assume mipmap LOD, compute shaders, storage buffers, custom vertex programs or unrestricted sampler access. Advanced variants may use extra capabilities only when supported.
- Build a portable shared GLSL library with backend-specific wrappers; verify include handling or generate flattened files. Generated files are deterministic, have a source header and are checked by CI. Define precision tolerances; no blanket low-precision conversion that damages reference optics.
- A 1-sample interior or analytic gradient is an optimization target when valid, not a universal visual rule. Test numerical accuracy and actual compiled GPU performance separately.

## 6. Interaction and physics (MOT-01 to MOT-04, P0)

### 6.1 Shared model

Port upstream analytical damped-spring equations, frequency/damping/settling thresholds and motion tuning exactly into testable Dart. Document units (seconds, logical pixels, radians where applicable). Use a monotonic frame time source; handle 60/90/120 Hz and irregular frame delivery without frame-count-dependent movement. Account for underdamped, critical and overdamped regimes; guard invalid masses/parameters, large time jumps and numerical edge cases. Retarget from current position and velocity rather than restarting and snapping. Define settle thresholds per quantity and stop active scheduling when settled.

### 6.2 Required interactions

| State / behavior | Acceptance |
|---|---|
| Rest | Stable appearance, no glass-driven ticks or repeated capture on static scene |
| Press down/up | Original spring expansion, deformation and material response; immediate acknowledgement |
| Hover enter/leave | Pointer-aware reversible response; does not interfere with touch |
| Drag | Directional stretch, resistance, elastic return; retains current velocity when retargeted |
| Selection lens | Travels between measured layout targets; supports interrupted/reversed movement and RTL |
| Liquid merge/separate | Continuous cohesive geometry and normals during motion |
| Cancel / disabled / dispose | No stuck state, callbacks after disposal or leaked ticker |
| Reduced motion | Respect system/user setting; shorten/suppress elastic motion without breaking state changes |

Use normal Flutter gesture arena, pointer events and keyboard actions. Do not consume scroll gestures until appropriate recognition. Separate semantic hit bounds from optical stretch; preserve minimum touch target. Controllers must support cancellation and programmatic changes. Schedule through a scene-level active-motion registry or equivalent efficient ticker design; respect TickerMode/offstage/app lifecycle without stopping a legitimate visible animation. No widget rebuild or layout on every optical-only tick; use paint/compositing invalidation or paint listenables. Test foreground content stays stable and readable during animation.

## 7. Rendering plan, sources and execution

### 7.1 Source contract (SRC-01, P0)

A source is a descriptor and acquisition plan, not necessarily a texture. Implement sealed/typed forms equivalent to:

```dart
// Conceptual contracts; names and sync/async signatures may be refined.
sealed class BackdropBinding {}
final class ImplicitCompositorBinding extends BackdropBinding {
  // Filter input supplied by engine at paint/composition time.
}
final class ExplicitTextureBinding extends BackdropBinding {
  // Owned/leased image or adapter-specific handle + coordinate mapping.
}
```

A request carries scene/view ID, source identity, required input/output bounds, transform, content generation, requested freshness, quality, sample support and composition ancestry. A result carries actual capability/quality, frame or generation identity, mapping, coverage, color convention, lifetime and diagnostics. For asynchronous/retained acquisition, results may be unavailable or stale; the caller must handle that explicitly. Never return a made-up `ui.Image` for a live compositor filter.

| Source | Use | Freshness | Restrictions |
|---|---|---|---|
| Local | Procedural track, explicit image, gradient, known child | Current source state | No arbitrary scene reconstruction; use direct draw or ImageFiltered when suitable |
| Live compositor | Arbitrary compatible Flutter scene under glass | Current compositor paint order | Requires supported shader filter; input implicitly bound; no promised free readback or atlas |
| Retained | Explicit stable/replayable backdrop region | Generation-tagged; previous-frame allowed only by policy | Snapshot/replay may be delayed; unsupported platform views/external textures require alternate source or fallback |

Selection policy MUST prioritize capability, required freshness and fidelity before cost. Use local if the known source is sufficient; prefer live for arbitrary moving/scrolling content where supported; use retained for static or explicitly latency-tolerant content when benchmarked cheaper. Do not switch modes every frame or silently show stale live content. Provide debug override for A/B testing.

### 7.2 Render planner (RND-01, P0)

Plan dependency operations `acquire`, `geometry`, `prefilter`, `shade`, `compose`. Nodes may be skipped/reused, merged only when compatible, or lowered to stock Flutter primitives. A live filter path may be represented as a single atomic shade/compose operation because its input is implicit. Keep graph bounded to actual work; avoid building a heavyweight general render graph interpreter or allocating objects per pixel/frame unnecessarily.

```text
collect visible surfaces and current generations
resolve material + source + capability + freshness constraints
compute conservative sample bounds and z-order dependencies
partition by source identity, grouping compatibility and merge connectivity
choose supported execution plan; record reason and expected fidelity
reuse valid explicit resources; schedule only invalid operations
encode bounded Flutter paint/layer work; composite foreground normally
publish diagnostic counters; release retired resources when safe
```

Do not perform synchronous expensive capture from `build()` or force global paint. Use appropriate phase boundaries for registration, bounds updates and capture, avoiding self-invalidating paint loops. The scene must converge to idle. Handle first-frame shader loading/capture with a deterministic readable fallback and atomic upgrade. Do not block the UI thread waiting for a GPU fence exposed only by a nonexistent public API.

### 7.3 Live runtime-shader adapter (RND-02, P0)

Use `FragmentProgram.fromAsset`, `FragmentShader` and `ImageFilter.shader` where `ImageFilter.isShaderFilterSupported` is true; compose using `BackdropFilter`, appropriate clipped layers or public render-object APIs. For known child input, use `ImageFiltered`/direct draws rather than capturing unrelated scene content. Reserve filter uniforms/sampler according to SDK documentation. Manage mutable shader ownership; separate instances for concurrent/layered draws unless proven safe.

- Reuse layer objects where Flutter APIs permit, bound filter output and sampling reach, and avoid accidental whole-screen filters.
- Use `BackdropGroup`/`BackdropKey` for eligible shared inputs. Group only surfaces with compatible ancestry, transforms, clipping, ordering and overlap semantics. Sharing an input is not a guarantee of a single optical pass. Overlapping or nested surfaces that must see each other use distinct epochs/keys or an explicit ordered group plan. Test same-source nonoverlap, overlap, nested, transparency and saveLayer/blend behavior.
- Validate `ImageFilter.compose` ordering for blur+shader on actual supported SDK; clipping can affect input support. Keep exact in-shader approximation as alternate if composition breaks reference optics. No unbounded blur or repeated whole-screen copies by default.
- If custom runtime shader cannot implement an advanced effect exactly, expose the capability and use the best supported plan or declared fallback. Do not assume runtime shader support implies shader-filter support.

### 7.4 Retained and atlas adapter (RND-03, P1)

Implement only after a baseline demonstrates it is useful. Source must be explicitly scoped and replayable; avoid capturing glass into its own backdrop. Use public Flutter picture/layer/image APIs confirmed by a spike. `toImage`/`toImageSync` may incur GPU allocation, raster replay and latency; do not describe as zero-cost or universal framebuffer capture. No per-frame CPU pixel readback in production rendering.

- Tag frames with generation and capture time; reject out-of-order results. Freshness policy: `current`, `allowPreviousFrame`, `staticUntilInvalidated` (names illustrative). If a current source cannot be supplied, select supported live path or visibly degraded fallback; do not silently replay delayed pixels as current.
- Invalidate on content paint, scroll, transform, theme, DPR, view changes, clip and source changes; do not rely solely on widget identity. If public APIs cannot reliably observe arbitrary mutations, use explicit content-generation notification or conservative recapture; document limitations. Do not retain sensitive content after scope disposal.
- Pack padded sampling rectangles into atlas slots only when beneficial vs individual/union captures. Align outward to texel grid, handle source-to-atlas transforms, guard slot boundaries and blur bleed. Stable slots for moving lenses within reserved motion envelopes; merge nearby capture rectangles when cheaper; avoid sparse giant bounding rectangles.
- Repack only when needed; define texture dimension limits from verified capabilities or conservative configuration, byte budgets, eviction and resize recovery. If allocation fails, reduce managed blur resolution or use another valid plan. Never clamp geometry in a way that crops refraction without notice.
- Retain static explicit textures until invalidated; track invalidation hits/misses, captures, bytes, atlas utilization, repacks, stale frames, fallback reasons and lifetime. Independent backdrop and geometry generations. Where partial atlas writes are not possible with the public API, do not fake dirty-region GPU updates; use bounded recapture and report actual work.

### 7.5 Optional Flutter GPU adapter (RND-04, P2)

Separate package with no dependency from stable engine/widgets. Prove compile, supported execution, texture/resource ownership and final composition into Flutter using public API on pinned SDK. Support explicit render targets and reusable geometry/blur passes only when actual interop is available. Shared optical modules and uniform schema remain authoritative. The adapter does not get access to live Flutter framebuffer by virtue of using Flutter GPU; demonstrate a legal source path first. Profile resource conversion and extra composition overhead. If advanced adapter is slower, unstable or unsupported, keep it experimental and use production path. No private symbols or mandatory preview toolchain for baseline consumers.

### 7.6 Compatibility fallback (RND-05, P0)

If no accurate refraction source exists, use a clearly reported frosted blur/tint/solid rendering using public Flutter drawing. Preserve geometry, layout, controls, semantics and motion (subject to reduced-motion settings). Unsupported features should fail gracefully, not produce black rectangles or crashes. Reference mode must report unavailable rather than silently claim parity. Protected/external content must never be extracted through prohibited APIs.

## 8. Resource management, invalidation and adaptive quality

### 8.1 Independent caches (RES-01, P0/P1)

| Resource | Key / identity | Invalidate when | Lifetime |
|---|---|---|---|
| Compiled shader programs | Asset, variant, SDK/backend context | Program/context change | Shared immutable cache; explicit warmup API |
| Mutable shader instances | Owner, variant, bound layout | Owner disposal, context/variant change | Exclusive lease; reuse only after safe retirement |
| Local geometry | Shape parameters, local resolution, algorithm | Shape/deformation/resolution changes | Bounded LRU; reuse under rigid translation |
| Backdrop | Source/view/ancestry, generation, region, scale, format | Source content, mapping, uncovered region, quality changes | Scene-owned lease; no stale reuse outside policy |
| Blur | Backdrop generation, mapping, filter, sigma, format | Input, support, sigma or quality changes | Shared only for exact compatibility |
| Atlas layout | Slot IDs, padded bounds, resolution, limits | Coverage exhausted, fragmentation/budget/resize | Stable allocations where possible |
| Material binding | Material version, variant, profile, relevant dynamic state | Material/motion change | Update uniforms, do not regenerate geometry unnecessarily |
| Render targets (advanced) | Dimensions, format, usage, adapter context | Resize, eviction, context loss | Bounded pool; adapter owns safe disposal |

Generation dependencies must be testable independently. Material tint changes never require a source recapture in the explicit retained path unless a source dependency actually changed. Geometry deformation within reserved coverage must not invalidate retained backdrop or blur. Moving an unchanged lens requires new mapping/uniforms but not necessarily geometry or source replay. Live compositor filters can still incur work on a repaint; do not claim retained cache guarantees for implicit input. Any cached geometry texture is invalidated when its baked parameters change.

### 8.2 Allocation and scheduling (RES-02, P0/P1)

- Cache programs and optionally prewarm relevant shader/pipeline variants during controlled initialization; measure first-use latency and memory. Warmup must not introduce a startup stall disproportionate to benefit.
- Coalesce invalidations per frame; maintain an active-motion registry and visible-surface registry. Cull offscreen surfaces conservatively, including effect margins. Use a simple list for small groups; introduce spatial indexing only if profiling warrants it.
- Avoid rebuilding layouts for optical-only changes, per-frame shader asset loading, unbounded pools, unnecessary `saveLayer` and repeated full-scene capture. Avoid arbitrary per-frame CPU pixel readback, image PNG encoding or synchronous host/GPU round trips in production.
- Calculate estimated texture bytes from dimensions/format/mips, but distinguish estimate from actual hardware allocation. Budget per scene and process as feasible. Expose configurable soft and hard limits; conservative initial **managed texture** defaults: 16 MiB soft / 32 MiB hard on mobile, 32/64 MiB on larger targets, subject to phase-0 validation. These are not total GPU memory claims. Use byte-counted eviction, never rely on the GC to promptly release native images. Respect in-flight references; document and test the disposal contract with real renderer.
- Reserve a bounded motion envelope for moving lenses rather than reallocating each frame. Shrink pools after inactivity and release resources on scene removal/context reset. Handle texture dimension limits and memory-pressure notifications gracefully.
- On capture or shader failure: report reason, avoid retry loops, keep readable fallback, retry on meaningful state/capability change or bounded backoff. No repeated error spam or blank screen.

### 8.3 Quality controller (QLT-01, P1)

| Mode | Optical behavior | Managed textures only |
|---|---|---|
| Efficient | Preserve geometry and core refraction where supported; reduce optional dispersion/reflections and frost taps | Up to 0.5 scale for eligible blur/proxy textures |
| Balanced | Reference-like material with measured approximations and selective expensive optics | Up to 0.75 scale |
| High | Full supported optics; optimize invisible work without intended visual loss | Up to 1.0 scale |
| Reference | Pinned reference constants, full supported effect path, deterministic configuration | Full requested resolution; no automatic quality changes |
| Auto | Choose a viable plan/tier based on capabilities and sustained measured pressure | Bounded by user quality constraints |

Texture scales are initial policy suggestions, not assumptions about native filter resolution. Keep shape edges and foreground at native resolution where possible. The original profile remains the same across tiers; any visually lossy feature changes are disclosed. Reference mode must not silently adapt, and must identify unsupported features.

Implement a deterministic policy with injectable clock and frame samples. Start balanced or at user-specified default; collect a rolling window of real frame timing, distinguish UI bottlenecks from raster/GPU pressure as far as measurements allow. Proposed initial tuning: evaluate every 1 s after warmup, degrade after 2 consecutive windows over 90% of raster frame budget or meaningful jank, upgrade after 5 sustained healthy windows below 65%, minimum 3 s dwell; validate and revise through device tests. Avoid reacting to app startup, isolated long frames or background transitions. Detect actual refresh rate or accept explicit target with documented limitations; do not assume 120 Hz. Quality changes must preserve motion state, avoid discontinuities, and be observable. Do not claim access to continuous GPU counters in production unless APIs actually provide them. Auto quality must be opt-out and never drop below a caller's minimum without reporting unsupported performance/quality requirements.

### 8.4 Diagnostics (DIA-01, P0)

Provide low-overhead opt-in diagnostics, with release-safe disabled mode: active surfaces/groups/motions, backend and source type, quality and fallback reason, requested vs actual freshness/generation, logical/output/input bounds, estimated texture bytes, allocation/release counters, atlas fill/repack/capture counts, cache hit/miss, shader variant, planner reasons, UI/raster timing and benchmark markers. Distinguish known software operations from hardware-measured passes/copies; report unknown when not observable. Never log user content or image bytes by default. Provide a debug overlay and exportable JSON counters, not required dependencies for production.

## 9. Component requirements and parity matrix

All controls use the same primitives, shared material and motion model. The canonical names and SDK contracts in §4 are normative; this table groups their behavior and does not narrow the catalog. Where a standard Flutter counterpart exists, use its modern control semantics and familiar constructor vocabulary. Standard Flutter callbacks, controlled state, focus, keyboard, semantics, hit testing, RTL and themes are mandatory. Use `Semantics`, `FocusableActionDetector`, appropriate gesture recognizers and existing navigation/overlay infrastructure instead of reimplementing Flutter's application framework.

| ID | Component | Required behavior and variants | Priority |
|---|---|---|---|
| CMP-01 | DropletSurface | Passive arbitrary child; clear/frosted/tinted; shape and source configuration; crisp content | P0 |
| CMP-02 | DropletAnimatedLens | Movable lens with interpolated geometry, stretch, material coupling and clipping | P0 |
| CMP-03 | DropletGroup | Batch vs merge; z-order and shared material; separated/connected shape transitions | P0 |
| CMP-04 | DropletButton / DropletFilledButton / DropletOutlinedButton / DropletTextButton / DropletIconButton | Tap, press/release, hover, focus, disabled, loading, accessible label, icon/text variants | P1 (button used in P0 demo) |
| CMP-05 | DropletSwitch | Controlled boolean, drag/tap, lens over track, disabled, keyboard toggle, semantics | P1 |
| CMP-06 | DropletSlider / DropletRangeSlider | Controlled values, continuous/discrete, min/max, thumb drag, RTL, labels and keyboard | P1 |
| CMP-07 | DropletCheckbox / DropletRadio (standard RadioGroup) | Boolean/tristate where applicable, modern RadioGroup registration/selection/keyboard, disabled, semantics | P1 |
| CMP-08 | DropletSegmentedButton / DropletSlidingSegmentedControl / DropletTabBar | Controlled selection, traveling lens, resizing/reordering, disabled items, keyboard navigation | P1 |
| CMP-09 | DropletNavigationBar / DropletAppBar | Standard NavigationDestination, travel lens, PreferredSizeWidget app bar, safe areas, nested glass and scrolling body | P1 |
| CMP-10 | DropletCard / DropletSurface (panel composition) | Passive surfaces, optional interaction, responsive child, clipping | P1 |
| CMP-11 | DropletActionButton / DropletButtonGroup / DropletSlideToConfirm / DropletAnimatedMorph | Typed async action with pending/success/error, duplicate prevention and lifecycle; slide threshold/cancel; cohesive group/morph geometry, interruptions, focus restore | P1 |
| CMP-12 | DropletPopover / DropletDropdownMenu / DropletMenuAnchor / DropletPopupMenuButton | Anchor, viewport collision, overlay z-order, keyboard, dismiss, semantics and selectable items | P1 |
| CMP-13 | DropletDialog / DropletAlertDialog / DropletBottomSheet / typed modal helpers | Route lifecycle, focus trap, barrier, keyboard/safe areas, reduced motion | P1 |
| CMP-14 | DropletTextField / DropletTextFormField / DropletSearchBar / DropletSearchAnchor | Real Flutter text editing, selection, IME, validation, focus, accessible label and error | P1 |
| CMP-15 | DropletExpansionTile / DropletToast / DropletSnackBar / DropletBadge / DropletLinearProgressIndicator / DropletCircularProgressIndicator | Standard behavior and appropriate semantics; optical effects not forced on passive content | P1 |
| CMP-16 | DropletAnimatedGather / DropletAnimatedSweep | Preserve upstream page-level optical distortion and interruption; route-safe, no input capture leak | P2, promote to P1 if upstream parity audit requires it |

The phase-0 upstream inventory is authoritative for full parity. Add every actual upstream exported control/behavior to `docs/parity-matrix.md` with mapped Flutter API, source SHA, reference test and release priority; do not silently omit a control absent from this initial list. Explicitly document features that depend on unavailable APIs. All components must expose a builder or conventional child/slot interface where practical, with sensible default theme tokens. No separate shader per widget unless entry point specialization is genuinely required.

### 9.1 User stories and testable acceptance

| Story | Given / when | Then |
|---|---|---|
| US-01 | Developer places a single surface over a Flutter image on supported Impeller device | Background bends at the bevel, center/lighting match reference, child remains crisp; no global setup required |
| US-02 | User drags a switch, reverses midway, releases | Lens follows with original spring/drag tuning and settles without a jump; callback fires according to documented controlled-state contract |
| US-03 | Three independent controls share a compatible backdrop | Grouping never changes optical output; diagnostics and profiling verify whether capture work is reduced |
| US-04 | Two lenses move into merge range then separate | Continuous field, correct neck and silhouette, no overlap seam, flicker or stuck geometry |
| US-05 | Lens moves over a rapidly scrolling high-contrast backdrop | Freshness requirement is met or a disclosed fallback chosen; no unexplained one-frame lag |
| US-06 | Static wallpaper and a moving lens use retained source | Valid capture reused within envelope, no repeated static source recording, correct UV and clipping |
| US-07 | Shader filter unsupported / shader load fails | Controls remain readable and functional; fallback reason observable; no exception or blank surface |
| US-08 | Keyboard and screen-reader user navigates tabs/switch/menu | Roles, values, labels and focus order correct; selection works, no duplicate semantics |
| US-09 | User enables reduce motion or high contrast | Motion and material behavior adapt safely; interaction and selected state remain correct |
| US-10 | App rotates, changes DPR, switches themes, backgrounds/resumes or removes scene | No stale mapping, unbounded allocations, leaked timers, stale callback or missing content |
| US-11 | Developer renders 50 controls on constrained hardware | Coordinator chooses correct budgeted path; diagnostics reveal quality and actual work; no unbounded memory growth |
| US-12 | Developer supplies an external image or platform-view backdrop | Explicit supported source used where possible; unsupported capture is disclosed; protected content not bypassed |
| US-13 | Developer replaces a familiar Flutter button/switch/slider with its Liquid counterpart | Standard controlled state and callbacks continue working; no engine setup or additional layout framework |
| US-14 | Developer writes dot-shorthand or fully qualified configuration | Both compile and resolve equivalent typed values; normal analyzer completion works |
| US-15 | Developer uses DropletAppBar, DropletTabBar, DropletRadio and DropletTextFormField with standard Flutter infrastructure | Scaffold, TabController, RadioGroup and FormState contracts work with keyboard and semantics |
| US-16 | Developer combines DropletTheme and regular Flutter navigation, including modal routes | Inheritance, scope, lifecycle and typed route results are correct, no duplicate scene or focus leaks |

## 10. Platform and SDK support

### 10.1 Target capabilities (not claims of completed support)

| Target | P0/P1 baseline | Higher fidelity path | Verification |
|---|---|---|---|
| iOS | Functional controls; full reference optics on supported Impeller shader-filter device | Live, local, retained; optional GPU | Physical device, Metal capture, accessibility |
| Android | Functional controls; full reference optics on supported Impeller device | Live Vulkan/GLES as actually supported, local/retained | Physical low/midrange and high-end; actual backend reported |
| macOS | Functional controls, supported shader features | Runtime shader/live if capability permits | Native build, profile, physical validation |
| Windows | Functional controls and documented fallback | Explicit local/retained texture shader if supported | Native build, shader compile, device test |
| Linux | Functional controls and documented fallback | Explicit local/retained texture shader if supported | Native build, shader compile, device test |
| Web | Functional controls and documented fallback | Compatible runtime shader over explicit supplied/replayable texture | Supported web renderer/browser, profile and interaction tests |

P0 mobile support must not depend on optional Flutter GPU. P1 desktop/web support requires builds, functional tests and truthful capability documentation; full arbitrary live refraction on every desktop/web backend is not required or promised. Test platform views, videos, external textures and protected content individually; distinguish compatible Flutter-painted content from externally composed content. Use fallback on unsupported content without bypassing platform restrictions.

### 10.2 SDK policy

Use Flutter 3.50 / Dart 3.14 minimum baseline (§4.2); pin exact tested stable release, Dart version, engine revision and lockfiles in benchmark/example apps; libraries use valid dependency constraints. Support minimum stable version verified by smoke builds plus latest stable in CI. If adopting a newer API, check version compatibility; compile-time API presence cannot be inferred from runtime support. Keep preview GPU package on independently documented SDK range. CI may include beta/main as non-blocking early warnings, not production baseline. Use Linux for Android/web/Linux builds; macOS for iOS/macOS; Windows runner for Windows. Missing runners/device access remain explicit acceptance gaps. Do not claim platform support from `flutter analyze` alone.

## 11. Accessibility, usability, security and privacy

### 11.1 Accessibility (A11Y-01, P0/P1)

- Flutter semantics are source of truth; expose role, label, selected/toggled/value, enabled, actions and focus state. Preserve keyboard, switch access and screen-reader navigation; avoid duplicate nodes. Minimum intended interactive target 48 logical pixels where practical (at least native platform requirements); document layout exceptions and test hits.
- Ensure readability against dynamic backdrops using controlled tint/scrim or accessible opaque variant. Target WCAG 2.2 AA contrast ratios where applicable: 4.5:1 normal text, 3:1 large text and relevant non-text controls. Test adversarial bright/dark/busy backgrounds; no universal contrast guarantee without a suitable protective foreground/backer. Do not perform per-frame pixel readback to measure contrast.
- Support system reduce motion, disableAnimations/accessibility settings where available, high contrast and text scaling; preserve semantic state and functional controls. Test 1×, 1.5× and 2× text scale and RTL (including Arabic). Provide visible focus indication independent of glass highlight.
- Prevent purely decorative glass layers from absorbing pointer events or hiding semantics. Dialogs/menus restore focus, support dismiss, and respect modal accessibility behavior.

### 11.2 Security/privacy (SEC-01, P0)

Rendering is local and offline; no network service, telemetry, account, permission request or third-party analytics in runtime packages by default. Backdrop images may contain personal app content; keep them transient in memory, dispose on scene invalidation/removal, do not write to disk/upload/log without explicit developer opt-in. Benchmark/test screenshots use synthetic or licensed non-sensitive content. Do not capture protected surfaces or bypass platform security. Validate input ranges and texture budgets to avoid resource exhaustion; no untrusted dynamic shader source compilation at runtime. Review dependencies, licenses and supply chain; use minimal dependencies, no arbitrary post-install scripts or unapproved network calls in runtime. Build research tools may access public repos only as necessary and permitted.

## 12. Repository and tooling layout

```text
unified_liquid_glass/
├── PRD.md
├── README.md
├── LICENSE
├── NOTICE.md
├── CHANGELOG.md
├── analysis_options.yaml
├── pubspec.yaml                   # Dart workspace if supported by pinned SDK
├── pkg/
│   ├── liquid_glass_engine/        # provisional name
│   │   ├── pubspec.yaml
│   │   ├── lib/liquid_glass_engine.dart
│   │   ├── lib/src/
│   │   │   ├── model/             # immutable shape/material/source specs
│   │   │   ├── physics/           # pure Dart equations and scheduler logic
│   │   │   ├── geometry/          # bounds, gradients, shape groups
│   │   │   ├── scene/             # scope, registry, lifecycle
│   │   │   ├── plan/              # dependency and grouping planner
│   │   │   ├── backdrop/          # local, implicit, explicit retained
│   │   │   ├── execution/         # runtime shader and fallback adapters
│   │   │   ├── resources/         # programs, images, atlas, budgets
│   │   │   ├── quality/
│   │   │   ├── diagnostics/
│   │   │   └── primitives/
│   │   ├── shaders/
│   │   │   ├── core/              # authoritative GLSL modules
│   │   │   ├── adapters/          # runtime/explicit/advanced sampling ABI
│   │   │   ├── entrypoints/       # specialized variants
│   │   │   └── generated/         # packaged .frag assets
│   │   └── test/
│   ├── droplets_ui/                 # approved public package
│   │   ├── pubspec.yaml           # name: droplets_ui
│   │   ├── lib/droplets_ui.dart     # ordinary UI public exports
│   │   ├── lib/advanced.dart      # optional advanced public exports
│   │   ├── lib/src/{foundation,theme,controls,inputs,navigation,overlays,transitions}/
│   │   ├── test/api/              # compile fixtures, API snapshot, compatibility
│   │   └── test/                  # widgets, accessibility, lifecycle
│   └── liquid_glass_gpu/           # optional experimental extension
│       ├── pubspec.yaml
│       ├── lib/
│       ├── shaders/               # generated from shared authoritative GLSL
│       └── test/
├── example/                        # complete runnable gallery and playground
├── benchmarks/                     # independent benchmark app, not runtime dep
│   ├── lib/{scenarios,adapters,measurement}/
│   ├── integration_test/
│   └── results/                    # manifests + small summaries; large artifacts external
├── reference/
│   ├── upstream_manifest.json      # exact source commits, version, license
│   ├── material_parameters.json
│   ├── fixtures/
│   ├── motion_traces/
│   └── README.md                  # reproduction commands and asset rights
├── tool/
│   ├── generate_shaders.dart
│   ├── verify_shader_abi.dart
│   ├── reference_capture/         # isolated browser/reference tooling
│   └── compare_results/           # reproducible numerical comparisons
├── docs/
│   ├── STATUS.md
│   ├── architecture.md
│   ├── parity-matrix.md
│   ├── capabilities.md
│   ├── performance.md
│   ├── accessibility.md
│   ├── evidence-ledger.md
│   ├── flutter-api-compatibility.md
│   ├── api-migration.md
│   ├── acceptance.md
│   └── adr/
└── .github/workflows/
```

Keep GPU extension isolated from baseline resolution; if workspace resolution would pull preview-only dependencies into standard builds, exclude it from the default workspace and use a separate build. Publish shared generated shader assets with each necessary package without adding duplicate hand-maintained GLSL. Check generated output against shared source hash. Public package path/name `pkg/droplets_ui` / `droplets_ui` is fixed for development. Internal package names and license are working choices; confirm public registry availability and compatible third-party licenses before publishing. No package publication is authorized by this PRD alone.

### 12.1 Shader ABI and generation

Maintain machine-readable schema for each entry point: variant ID, reserved engine-bound uniforms, typed fields, units, float offsets, sampler slots, optional fields, shape limit and padding. Generate Dart packing bindings and shader declarations (or verify against declarations). Tests must catch insertion/reordering, sampler index mistakes, missing uniforms, arrays/packed matrix constraints and platform shader compilation. Cache immutable programs; never mutate one in-flight shader instance for another surface unless verified safe. Use Flutter package shader asset lookup paths and asset declaration from the pinned SDK; test consumption from a separate app. Include no generator dependency at runtime.

### 12.2 Quality tooling

Use `dart format`, `flutter analyze`, `flutter test`, integration tests, golden comparison tools and physical profiling. Prefer Dart SDK tooling for generation; offline Python/Node may be used for reference capture/analysis only, isolated from runtime. Do not require Melos, code generation frameworks or additional runtime libraries without justification. Add lint rules and docs for any public API; use semantic versioning and deprecation policy for stable symbols.

## 13. Fidelity and correctness acceptance

### 13.1 Reproducible reference corpus (FID-01, P0)

Freeze exact upstream commit, browser/version, rendering settings, assets, viewport, DPR, colors, theme, material tokens, shape geometry, pointer path, timing and screenshot frame timestamps. Run upstream demo in a controlled local environment after reviewing scripts. Prefer synthetic same-input scenes: checkerboard, RGB grid, text-free gradients, one-pixel lines, high-frequency stripes, transparent regions, bright/dark images and animated moving markers. Capture reference outputs, parameter values and motion traces with a deterministic fixture manifest. Obtain native Apple comparison recordings only via permitted methods if implementing P2 profiles; label them separately. No copying undocumented private Apple code or unlicensed assets.

### 13.2 Optical comparison (FID-02, P0)

Use same physical output dimensions, DPR, color conversion and source pixels; align only known coordinate conventions, not arbitrary warping that hides errors. Compare glass region with masks for interior, bevel, rim/shadow and unaffected background. Measure image similarity and per-channel error, shape silhouette/edge displacement, optical displacement on grid and color/alpha behavior. Keep foreground text comparisons separate to avoid browser/Flutter font-rasterization noise. Record differences and representative crops.

Initial **proposed** thresholds for deterministic synthetic scenes (freeze after baseline reference reproducibility check, before optimizing):

| Measure | Target for reference mode |
|---|---|
| Unaffected pixels outside documented support | No unintended changes; at most 1/255 per-channel rounding on controlled opaque fixture |
| Silhouette IoU | ≥ 0.98 on aligned static masks; verify thin edges separately |
| Optical displacement | p95 error ≤ 1 physical px on calibrated grid where measurement is well-defined |
| Color error | Mean absolute channel error ≤ 3/255 and p95 ≤ 10/255 on glass ROI, excluding only explicitly justified nondeterministic regions |
| Image structure | SSIM ≥ 0.98 on designated comparable fixture/ROI, supplement with edge and displacement tests |
| Merged bridge | Continuous silhouette/no visible seam; topology transition agrees with upstream within agreed tolerance |
| Alpha and clipping | No halos, black fringe, NaNs, wrong orientation or unintended transparent holes on controlled fixtures |

These are targets, not existing results. Before any claimed parity, validate reference repeatability, measurement sensitivity and GPU/browser differences. If a threshold is impractical, document measured cause and propose a revised gate with user/maintainer review; never quietly loosen it or hide failed fixtures. Include negative controls (plain blur, shifted UV, missing dispersion, broken merge) to show tests detect errors. Goldens from the new engine alone are regression checks, not proof of upstream fidelity.

### 13.3 Motion comparison (FID-03, P0)

Record state trajectories for press/release, drag, interruption, reverse, selection travel and merge. Replay same event timestamps against original and Flutter pure-Dart model; compare position, velocity, scale, deformation, settling time and state transitions. Initial targets: numeric solver agrees with analytical reference within 1e-6 for normalized state on well-conditioned cases; visual position p95 ≤ 1 logical px, scale absolute error ≤ 0.01, settle-time difference ≤ one reference frame or 16.7 ms (whichever is larger), using controlled input traces. Test critical/overdamped regimes, long pauses, dropped frames and retargeting. Record actual upstream tuning rather than inventing new spring constants. Motion parity and gesture responsiveness are separate metrics.

### 13.4 Required correctness fixtures

- UV quadrants, DPR 1/1.5/2/2.75/3 where possible, resize, nonzero origins, translated/rotated/scaled surfaces, transparent pixels, color-space and alpha handling.
- Single, independent batch, adjacent overlap, true merge, nested glass and z-order; blur/refraction bounds at screen and atlas slot edges.
- Source replacement, fast scrolling, moving image marker for frame-age detection, external texture refusal, current/previous/static policy, stale async completion rejection.
- Cache invalidation negative/positive controls, static reuse, quality change, shader ABI, allocation failure, max shapes/texture dimensions, repeated mount/unmount and dispose.
- Repaint isolation, no idle ticks, no per-frame source reload, semantics, keyboard, RTL, reduced motion and high contrast.

## 14. Performance validation and competitive benchmarks

### 14.1 Benchmark principles (PERF-01, P0/P1)

Performance is evaluated at equivalent optical quality, source coverage, freshness, motion and foreground content. Never declare a faster renderer from a simpler blur, stale texture, missing effect, lower resolution or absent feature without labeling the difference. Compare the original web project for fidelity and motion; compare Flutter competitors for native performance. Browser vs Flutter GPU costs may be reported separately under matched hardware and scenes, not used as direct proof without controlling differences.

Build a benchmark-only app with adapters for all five pinned packages and our engine. Isolate incompatible dependency versions into separate benchmark builds if needed. Include stock Material/no-glass control baseline and stock blur baseline. Record package version, flags, unsupported options and quality mapping. Run independent components individually and grouped. Do not modify competitor source to artificially degrade performance; apply documented recommended optimizations fairly. When no equivalent feature exists, mark N/A and report a separate comparable subset. For g1455-like replay paths, explicitly measure frame age rather than treating previous-frame and live as equivalent.

### 14.2 Benchmark scenarios

| ID | Scenario | Variations / objective |
|---|---|---|
| B01 | Single surface | Static/animated; minimum incremental overhead |
| B02 | Many independent surfaces | 10, 50, 100; distributed/dense; culling, grouping and scalability |
| B03 | Static wallpaper | Moving lens within/outside reserved region; capture reuse |
| B04 | Scrolling background | Slow/fast, text and contrast markers; live freshness and latency |
| B05 | Traveling selection lens | Repeated interruptions and reversals; frame pacing, paint isolation |
| B06 | Merge group | 2, 4 and supported larger groups; separating/merging; geometry load |
| B07 | Nested and overlapping glass | Correct source ancestry; actual pass/copy overhead |
| B08 | Dynamic/external background | Flutter animation and compatible video/texture separately; unsupported cases documented |
| B09 | Mixed real app | Scrollable cards, nav, controls, popovers, overlays; total cost |
| B10 | Cold start / first use | Shader load, pipeline warmup, first capture, first interaction |
| B11 | Lifecycle churn | 100 mount/unmount cycles, resize/rotation and background/resume; memory/lifetime |
| B12 | Sustained mixed workload | 30 minutes where device access permits; energy, thermal and throttling |
| B13 | Desktop and web | Equivalent local source, fallback behavior, responsiveness and portability |

Fixtures must specify exact dimensions, DPR, source, shape sizes, visible count, interaction script, tier, refresh rate and duration. Use deterministic repeatable seeds and timestamps. Benchmark representative loads separately from deliberately pathological stress cases.

### 14.3 Device matrix and reproducibility

Minimum P0 physical validation: at least one older/midrange Android phone and one supported iPhone for core mobile claim; P1 include a modern Android Vulkan device and 120 Hz-capable iOS or Android device. A Redmi Note 9T-class Mali device is a useful lower-end test candidate if available; confirm actual OS/backend. Add Adreno and Apple GPU diversity where possible. Desktop/web need native environments and supported browser versions. Emulators and CI software renderers are functional smoke tests, not mobile GPU evidence.

Record device model, SoC/GPU, RAM, OS, exact Flutter engine/Dart, renderer, package SHAs, build mode, screen dimensions/DPR/refresh, quality, scenario seed, battery/charging, thermal state, ambient conditions when relevant, process settings and measurement tool/version. Use profile or release builds, same screen/scene and device conditions, consistent warmup (suggest ≥5 s plus stable pipeline), at least 3 independent ≥30 s measured trials per short scenario; alternate run order and report dispersion. Run cold-start tests separately with documented cache state. Use longer sustained runs for energy/thermal. Keep raw traces and scripts; do not cherry-pick best trial.

### 14.4 Metrics and proposed budgets

| Metric | Measurement / target |
|---|---|
| Frame pacing | p50/p95/p99 UI and raster frame times; display presentation/missed deadlines where available; report actual refresh |
| Incremental GPU work | GPU timestamp/trace or hardware counters, relative to no-glass scene; distinguish raster CPU from GPU execution |
| 60 Hz core workload | p99 UI and raster each ≤16.67 ms on declared target, missed-frame fraction ≤1% in steady state; proposed incremental glass GPU p95 ≤3 ms |
| 90 Hz core workload | p99 each ≤11.11 ms where targeted; incremental GPU p95 ≤2 ms |
| 120 Hz core workload | p99 each ≤8.33 ms where targeted; incremental GPU p95 ≤1.5 ms |
| Idle static scene | Zero glass-driven animation ticks and capture requests after settle; no unexpected periodic repaint |
| Source freshness | Current live path samples correct frame/order on controlled marker test; previous-frame path reports age; no hidden stale frame |
| Interaction | Pointer-to-visible-response latency with available tracing/video; no extra frame attributable to a current-required proxy |
| Resource lifetime | No monotonically growing live image/shader/target count after repeated cycles; managed resources remain within configured budget and release on dispose |
| Shader budget | No per-frame program loading; no CPU readback; measured specialization/tap regression tests |
| Capture efficiency | Static retained source reused; counts and actual GPU passes measured when possible; no full-screen per-control capture by default |
| Thermal/energy | No sustained regression against matched competitor/baseline without documented fidelity or latency benefit; report observed temperatures/power when available |

Budgets are engineering targets for declared representative core workloads, not universal guarantees; define those workloads and devices before collecting results. FrameTiming UI/raster are not direct GPU time, and passing both independently does not prove presentation deadlines. Use DevTools/FrameTiming plus Perfetto, Android GPU Inspector, platform GPU profiler or Metal Instruments where supported. Include dropped frames, GPU frequency/cycles, texture traffic and power only when measured and label estimates as such. Do not sum independently pipelined thread times as actual end-to-end latency. Measure first-use stalls rather than promise shader compilation never occurs in engine.

### 14.5 Competitive acceptance (PERF-02, P1)

- For each supported comparable workload, produce a table of the five competitors and ours, quality/freshness, actual p95/p99 timing, jank, available GPU metric, memory, and limitations.
- Initial optimization objective: match the strongest measured competitor within a documented repeatability band (initial proposal 5%) on priority equivalent workloads, and target ≥10% improvement in at least two workload classes (e.g., static multi-surface and local controls) if feasible without quality loss. These are targets, not promised superiority.
- If no competitor meets comparable quality/freshness, disclose and compare against best meaningful baseline. No aggregate ranking by FPS alone. Prefer Pareto efficiency across GPU cost, quality, latency and memory. Record cases where another implementation wins.
- If retained/advanced path adds complexity but cannot demonstrate benefit on a representative workload, do not enable by default; retain as experiment or remove with ADR. If absolute target cannot be reached, disclose device/scenario/tier and reason; do not claim release gate passed without approval.

### 14.6 Result schema

Each benchmark output must include a machine-readable manifest and summaries, e.g.:

```json
{
  "schemaVersion": 1,
  "scenario": "B04",
  "implementation": "unified-runtime",
  "sourceCommit": "RESOLVE_AT_RUN_TIME",
  "sdk": {"flutter": null, "dart": null, "engine": null},
  "device": {"model": null, "gpu": null, "os": null, "backend": null, "refreshHz": null},
  "configuration": {"quality": "reference", "freshness": "current", "dpr": null, "seed": 42},
  "measurements": {"uiP95Ms": null, "rasterP99Ms": null, "gpuP95Ms": null, "missedFrameRate": null, "managedTextureBytes": null, "sourceAgeFrames": null},
  "status": "not_run",
  "limitations": [],
  "rawTrace": null
}
```

Null/not_run values are intentional placeholders, not measurements. Record unavailable metrics explicitly. Keep a script to generate Markdown/CSV reports from actual results.

## 15. Phased implementation plan — mandatory sequencing

The agent should implement vertical slices, compile early, and avoid building a complete widget catalog on an unvalidated rendering core. Each phase ends with source, tests, commands, evidence, status and a reviewable commit. Work not requiring a blocked prerequisite may continue independently, but do not mark the blocked requirement passed.

### Phase 0 — Discovery, toolchain and experimental feasibility

**Deliverables:** source/version/license manifest; upstream parity matrix; Flutter API compatibility inventory and compile fixtures; toolchain manifest; architecture decision records; minimal proof-of-capability app; baseline reference capture; benchmark specification.

Tasks:
1. Inspect workspace and verify clean integration branch; record `flutter --version --machine`, `dart --version`, `flutter doctor -v`, Git and available devices/runners. Pin exact stable patch and engine hash against the Flutter 3.50/Dart 3.14 baseline; build/analyze a public API contract spike including dot shorthand, primary constructors where suitable, RadioGroup, TabController and PreferredSizeWidget. Inventory SDK signatures and deliberate differences in docs/flutter-api-compatibility.md. Do not upgrade the user's global tooling or install heavy dependencies without permission.
2. Pin six repositories and inspect actual files in §2; record upstream component/token/physics manifest and license compatibility. Verify reference demo execution, fixture repeatability and shader equations.
3. Spike A: shader asset compilation and simple explicit texture draw with asymmetric quadrant fixture. Spike B: real `ImageFilter.shader` backdrop refraction over moving Flutter content, clip/padding, transform and engine input bindings. Spike C: local/retained capture and generation/latency observation using public APIs. Spike D: same-key nonoverlap/overlap and nested glass semantics. Optional spike E: Flutter GPU package build, render-to-texture, supported Flutter composition and resource lifecycle.
4. Establish no-glass and stock blur baselines on available devices; define realistic benchmark scenarios and freeze fidelity thresholds. If physical hardware unavailable, record pending measurements and build deterministic tests.
5. Write ADRs for SDK, coordinate conventions, material mapping, execution adapters, source freshness, licenses and package boundaries. Document any deviations from this PRD and approval needed.

**Exit gate:** actual compiled local and supported live shader proof, exact source pins or explicit blocker, testable reference fixtures, selected API path with evidence. If live shader capability is unavailable in the current host, perform local proof and prepare target-device test; keep live gate pending. No speculative implementation relying on private APIs.

### Phase 1 — Shared core and shader ABI

Implement immutable material/shape/motion/source specs, units and validation, analytic SDFs/gradients, smooth union and upstream cohesion, pure-Dart springs, shader source generation/ABI, capability descriptors and deterministic test fixtures. Implement explicit local renderer for simple lens, compare optical and numeric results. Keep material and spring constants traceable to exact upstream sources.

**Exit gate:** core tests, analytic vs numerical gradient tests, motion trace tests, shader packing and actual shader compile tests; single local lens matches controlled reference criteria or discrepancies explicitly tracked. No per-widget duplicate optics.

### Phase 2 — Production live renderer and core primitives

Build `DropletSurface`, `DropletAnimatedLens`, `DropletGroup`, `DropletTheme` / `DropletThemeData`, optional advanced `DropletScene`, custom paint/render/layer integration, geometry bounds, foreground isolation, active-motion scheduler and compatibility fallback. Implement native filter path, batch vs merge, nested ordering tests, source selection and capability diagnostics. Ship a first runnable gallery with a glass button, traveling lens and merge demo.

**Exit gate:** supported mobile live lens over moving content, group visual correctness, no idle ticks, shader error fallback, lifecycle and semantics smoke tests; clean consumer imports `droplets_ui.dart` without initialization, core API/shorthand fixtures pass. Profile B01, B04, B05, B06, B07 when devices available. Core alpha only when its P0 evidence is satisfied; otherwise label experimental.

### Phase 3 — Retained capture, resource planning and optimization

Add explicit scoped retained sources, generation tracking, stale policy, independent cache invalidation, byte-counted resource pool, padded atlas layout and optional shared prefilter. Use measured planner rules to choose local/live/retained. Start with one region then pack multiple; compare to independent captures. Add quality tiers/hysteresis and diagnostics. Implement shader fast paths after reference parity, using static and real performance tests.

**Exit gate:** static source not recaptured during in-envelope lens motion; scroll freshness protected; stale result and slot-boundary tests; memory limits/release; benchmark evidence for enabled atlas/prefilter optimizations; disabled/experimental otherwise. B02/B03/B09/B11 measured. This is the core beta optimization milestone.

### Phase 4 — Competitive benchmark and fidelity audit

Integrate the five package adapters with exact versions and matched fixtures. Run benchmarks, compare image/motion/freshness, identify actual GPU bottlenecks, iterate on high-value optimizations, and record baseline vs optimized traces. Verify no loss in reference mode. Add CI regression checks and raw result schema. Do not claim fastest package until evidence supports the specific workload/device.

**Exit gate:** reproducible benchmark harness and reports, competitive table with N/A and unsupported cases, measured optimization rationale, target device evidence or explicit outstanding hardware blockers. No fabricated or copied competitor metrics presented as local tests.

### Phase 5 — Full widget toolkit and app integration

Implement remaining P1 controls from the canonical §4 catalog using existing primitives and standard Flutter state/focus/navigation semantics. Validate conventional constructor names and types, state-dependent ButtonStyle, RadioGroup, standard FormState, TabController, AppBar PreferredSizeWidget, route helpers and DropletGroup identity morphing. Add previews and compile fixtures for each. Complete themes, accessibility, RTL, safe areas, dynamic layout, popovers and nested glass. Include example screens for settings, bottom navigation, control panel, gallery, search and overlays. Implement advanced original transitions as required by parity audit, after core stable. Test all controlled/uncontrolled behavior, keyboard/touch and state cancellation.

**Exit gate:** component parity matrix and Flutter API compatibility matrix complete for approved release scope, widget/integration tests, compile fixtures for all public API examples, screen-reader/manual accessibility checklist, responsive example and all target builds with documented fidelity.

### Phase 6 — Optional Flutter GPU extension

Proceed only with a valid phase-0 GPU spike and demonstrated bottleneck. Implement explicit cached geometry and/or multipass prefilter using shared GLSL and resource contracts, plus capability and execution adapter. Keep baseline independent. Measure conversion, allocation, extra passes and memory. Validate parity against production path and benchmarks with feature toggles.

**Exit gate:** independent build/package validation, verified public API resource path, measured improvement on defined complex workload without fidelity/freshness loss. If not beneficial or API unstable, leave extension experimental or defer; core release remains unaffected. No claims of universal framebuffer access or automatic acceleration.

### Phase 7 — Release hardening and handoff

Run full CI, physical tests, sustained benchmark, dependency/license audit, docs, packaging/dry run, API examples and compatibility matrix. Freeze stable Liquid-prefixed public API via reviewed export/constructor snapshot; produce migration notes and known limitations. Verify no draft Glass-prefixed aliases or preview GPU dependencies leak into the regular entry point. Create source release candidate and reproducible artifact manifest; publish only after explicit authorization.

**Exit gate:** acceptance matrix with all P0/P1 gates satisfied for approved scope, signed-off exceptions only, evidence links and exact reproduction commands. Hardware/CI gaps must remain clearly pending rather than release-ready claims.

## 16. Automated tests, CI and build commands

### 16.1 Test layers

| Layer | Coverage |
|---|---|
| Pure Dart unit | SDF values/signs, analytic gradients, union, bounds, transforms, spring regimes and retargeting, validation, planner, quality hysteresis, cache keys/leases |
| Shader ABI/source tests | Generated source reproducibility, uniform packing, compile variants, optional feature fast paths, sample-budget guards and numeric comparison |
| API contract/consumer compile | Every §4 snippet, shorthand + qualified syntax, null callbacks, standard controller/route types, public export snapshot, clean consumer with no required setup |
| Widget tests | Material/theme propagation, controlled callbacks, hit areas, focus, semantics, RTL, reduced motion, layout and lifecycle |
| Golden/fixture tests | Deterministic local and fallback paths; reference images by explicitly configured renderer; alpha/color/UV/clip/merge correctness |
| Integration tests | Real shader-filter rendering, live/retained freshness, nested compositing, app lifecycle, memory pressure, resource ownership and error recovery |
| Performance tests | Paint isolation, idle scheduling, cache invalidation, texture allocation counts, scenario timing and physical GPU traces |
| Packaging/compatibility | Clean consumer app imports shaders; minimum/latest stable; optional extension absent from baseline; native and web builds |

Use deterministic clocks and fakes only for logic tests. Shader-rendering goldens from a software test environment do not replace real Impeller output. Assertions should include failure/negative controls. Target ≥85% line coverage for testable pure-Dart core, with all public invariants and high-risk branches covered; do not chase coverage at expense of integration tests. Generate regression tests for every important bug fixed.

### 16.2 CI matrix

- Every PR: format check, analyze (including public API fixtures, no new deprecated usage), API snapshot diff, deterministic shader generation diff, unit/widget tests, source/ABI validation, example build smoke, license/dependency checks.
- Linux: Android build, web build, Linux build where dependencies available, pure tests. macOS: iOS no-codesign build and macOS build. Windows: Windows native build. Use pinned stable plus minimum-supported version, where APIs permit; optional preview job independent and non-blocking for baseline.
- Scheduled or release candidate: real device benchmark jobs where available, cross-backend image fixtures, lifecycle stress, golden review, pub dry-run and clean consumer integration. No use of private signing credentials in logs or artifacts.
- Store raw test logs, manifest, trace files and generated reports with provenance. Separate expected capability failures from actual regressions. If job skipped, report skipped, not passed.

### 16.3 Command templates

Adapt paths to actual created workspace and pinned SDK; these commands are templates, not statements that they were run. Record exact working directory, flags and exit codes in `docs/STATUS.md`. Do not use `flutter clean` or destructive reset as a routine workaround.

```sh
# Phase 0: verify tools and devices
flutter --version --machine
dart --version
flutter doctor -v
flutter devices
git status --short --branch

# Research checkout: perform in an approved separate research directory
# Repeat for the five reference repositories; record actual SHAs and licenses.
git clone https://github.com/bilalgursen/liquid-glass.git upstream-liquid-glass
git -C upstream-liquid-glass rev-parse HEAD

# Run from workspace root after implementation
# Use the pinned SDK and workspace resolution strategy documented by the agent.
flutter pub get
dart run tool/generate_shaders.dart
dart run tool/verify_shader_abi.dart
dart format --output=none --set-exit-if-changed .
flutter analyze

# From each baseline package directory
flutter test
flutter test --coverage

# From example app directory
flutter build apk --profile
flutter build web --release
flutter run --profile -d <device-id>

# Platform-specific builds from example (run only on appropriate hosts)
flutter build ios --profile --no-codesign
flutter build macos --release
flutter build windows --release
flutter build linux --release

# From benchmark app directory — agent implements corresponding scenario harness
flutter test integration_test -d <device-id>
flutter run --profile -d <device-id> --dart-define=GLASS_SCENARIO=B04

# From each package directory, after package metadata and assets are ready
flutter pub publish --dry-run
```

`<device-id>` is a placeholder, replace with real device. Benchmark execution and raw artifact export commands must be fully implemented and documented before claiming reproducibility; a debug integration test does not automatically provide profile-mode timing. If a workspace command is not supported by the pinned SDK, use per-package equivalent. No actual publish, push or signing without permission.

## 17. Acceptance matrix and definition of done

All items initially **NOT RUN**. Agent updates `docs/acceptance.md` with status (PASS / FAIL / BLOCKED / NOT RUN / N/A), actual commit, test/trace link, device, date, limitations and remediation. N/A requires rationale. A test failure is not N/A. The following matrix summarizes minimum evidence; detailed clauses remain normative.

| Requirement | Priority | Required evidence | Initial status |
|---|---|---|---|
| API-01–05/07 | P0 | `pkg/droplets_ui`, naming/export audit, typed shorthand and conventional constructors, clean consumer, theme and style fixtures | NOT RUN |
| API-06/08 | P0/P1 | Standard route, control, controller, compatibility, lifecycle, accessibility and example compile tests; documented API snapshot | NOT RUN |
| ARCH-01/02 | P0 | Dependency checks, shared GLSL/physics, public API boundary and ADR | NOT RUN |
| Research and license | P0 | Exact six source pins, licenses, parity/source ledger | NOT RUN |
| OPT-01/02/03 | P0 | Reference parameter manifest, shader ABI/compile, UV/color/alpha and optical fixture reports | NOT RUN |
| GEO-01 | P0 | SDF/gradient numeric tests, bounds/merge/nested visual tests | NOT RUN |
| MOT-01–04 | P0 | Analytical motion traces, interruption/gesture/lifecycle tests, idle ticks | NOT RUN |
| SRC-01 | P0 | Typed implicit/explicit source binding, capability and freshness tests | NOT RUN |
| RND-01/02/05 | P0 | Actual local/live rendering, planner tests, grouping/ordering and unsupported fallback | NOT RUN |
| RND-03 | P1 | Atlas correctness, generation/invalidation, budgets and measured benefit or reviewed scope exception | NOT RUN |
| RND-04 | P2 | Optional GPU spike, independent build, parity and performance | NOT RUN |
| RES-01/02 | P0/P1 | Resource lifecycle, static cache reuse, memory stress and bounded allocations | NOT RUN |
| QLT-01 | P1 | Hysteresis tests, real device adaptation, reference-mode invariance | NOT RUN |
| DIA-01 | P0 | Actual backend/source/quality/freshness counters and failure diagnostics | NOT RUN |
| CMP-01–03 | P0 | Surface/lens/group demo and tests | NOT RUN |
| CMP-04–16 | P1/P2 | Approved parity matrix, controlled interaction, semantics and reference comparisons | NOT RUN |
| FID-01–03 | P0 | Reproducible fixture manifest, reference image/motion comparisons and thresholds | NOT RUN |
| PERF-01/02 | P0/P1 | Core physical performance and competitive report with raw traces; honest limitations | NOT RUN |
| A11Y-01 | P0/P1 | Semantics, focus, contrast, reduced motion, text scaling and RTL tests | NOT RUN |
| SEC-01 | P0 | Offline runtime, capture disposal, license/dependency review | NOT RUN |
| Platform support | P0/P1 | Real builds/device capability matrix and functional behavior | NOT RUN |
| Release quality | P1 | Clean consumer, docs, CI, publish dry-run, reproducible source release | NOT RUN |

A feature is done when its implementation is reachable through real public APIs, its acceptance tests exercise both normal and failure modes, it uses the shared model, it has no known blocking regression, its limitations are documented, and relevant execution evidence is attached. A release is done only when the approved scope meets its gates. No completion claims based on TODOs, code generation alone, mocked GPU traces or screenshots from a separate implementation.

## 18. Risk register and mitigation

| Risk | Impact | Mitigation / decision trigger |
|---|---|---|
| Runtime filter unsupported or unavailable | No arbitrary live refraction on target | Probe SDK and runtime; explicit local path or accessible fallback; publish capability matrix |
| Implicit capture larger than expected | Excess GPU bandwidth | Measure actual passes; constrain clips/support; group compatible input or use explicit source |
| Retained texture latency | Ghosting during scroll/drag | Generation tracking, strict freshness policy, live path for current-required content |
| Atlas replay more expensive than live | Optimization regresses performance | Compare at equivalent quality and freshness; disable default if no gain |
| Atlas slot bleed/UV mismatch | Visible seams, wrong refraction | Texel-aligned mapping, padding and edge fixtures; exact source transforms |
| Shader ABI/backend compilation | Black screens or invalid values | Generated schema, capability tests, separate variants, graceful failure |
| Complex merge cost scales with shape count | GPU frame overruns | Profile analytic vs cached geometry, enforce capacities, partition only valid disconnected groups |
| Flutter GPU API churn | Future SDK incompatibility | Optional isolated extension, pinned SDK, no preview dependencies in core |
| GPU resource lifetime errors | Leaks, crashes, use-after-dispose | Exclusive leases, retirement policy, lifecycle stress, adapter tests |
| Platform views/external textures | Incorrect or absent content | Explicit supported provider or fallback; never promise protected capture |
| Reference mismatch from color/DPR | Misleading fidelity numbers | Controlled synthetic fixtures, alignment rules, color contract, raw artifacts |
| Adaptive quality oscillates | Visual flicker or hidden degradation | Hysteresis, dwell, user min quality, diagnostics and reference-mode lock |
| Large widget catalog before core validated | Rework and duplicated rendering | Enforce phased gates and primitives-first plan |
| License incompatibility or source change | Distribution/maintenance risk | Pin and audit exact revisions, notices, independent implementation where needed |
| No physical hardware or remote access | Unverifiable performance | Complete local correctness, export reproducible harness, mark physical gates BLOCKED |

## 19. Documentation and final handoff requirements

Deliver at minimum:

1. `README.md`: short install and usage, one `droplets_ui.dart` import, Flutter-to-Liquid widget name mapping, dot-shorthand and qualified examples, real examples, capability matrix, no misleading claims. Include `docs/flutter-api-compatibility.md`, public API snapshot and migration examples; all examples must compile.
2. `docs/architecture.md`: dependency graph, source semantics, material/geometry/physics model, shader ABI, render plan, lifecycle and cache policies, diagrams and ADR links.
3. `docs/parity-matrix.md`: upstream control/effect mapping and actual fidelity evidence; `docs/evidence-ledger.md`: exact source pins/licenses and adopted techniques.
4. `docs/performance.md`: methods, device/SDK versions, comparable scenes, actual tables, raw trace references, measured improvements and regressions, recommendations for developers.
5. `docs/capabilities.md`: per-platform actual build/test/backend status, explicit and implicit source limits, external content and fallback behavior, optional GPU status.
6. `docs/accessibility.md`: keyboard/semantics, reduced motion, contrast, text scaling, RTL and manual test checklist.
7. `docs/STATUS.md` and `docs/acceptance.md`: phase progress, exact commands, tests run/not run, unresolved bugs, blockers, evidence, continuation steps. Update at each commit.
8. Runnable example app, isolated benchmark app, deterministic fixtures/goldens, generated shader source and generator, license/NOTICE, CHANGELOG, CI config and package dry-run reports.

At handoff, supply exact Git branch/commit SHA, clean/dirty status, file map, setup commands, how to reproduce each test/benchmark, raw artifact location/checksums for external artifacts, and the highest-priority remaining task. Explain every scope or architectural deviation, especially any fallback replacing real optics. Do not include credentials or personal captured app content.

## 20. Open decisions to resolve with evidence (not excuses to stall)

| Decision | Default / resolution method |
|---|---|
| Exact Flutter patch and engine hash | Flutter 3.50 / Dart 3.14 minimum baseline fixed; confirm exact stable patch and verify builds in phase 0 |
| Internal package names and distribution license | Public `pkg/droplets_ui` fixed; internal names provisional; audit licenses and pub.dev availability; publication requires authorization |
| Upstream source pin / constants / full inventory | Resolve exact commits and extract; never invent |
| Initial supported full-fidelity devices | Supported Impeller iOS/Android, verified physical hardware; others functional fallback until evidence |
| Retained capture technique | Public APIs only; select on latency, correctness and measured replay cost |
| Shared blur strategy | Engine blur composition or explicit prefilter only if parity, padding and performance validated |
| Geometry prepass crossover | Determine with measured shape-count/animation scenarios; analytic is default |
| Flutter GPU extension timing | Optional; after production path and proven bottleneck |
| Quality thresholds and budgets | Proposed starting values in §§8,13,14; freeze/approve with reference reproducibility and target devices |
| Native iOS profiles | Secondary P2; no claim without separate permitted native reference measurements |

## 21. Initial agent work order

Copy this document into the project root as `PRD.md`. Start Phase 0 and proceed through authorized local work without waiting on nonessential choices. Use this order:

- Establish exact source and toolchain evidence, then implement the minimal compile/run optical spike and public API fixture for `pkg/droplets_ui` against the approved SDK baseline.
- Verify the live filter contract and explicit texture path with asymmetric test inputs before implementing production abstractions.
- Port the upstream spring/optical/geometry model into shared source and build the three foundational primitives.
- Measure before adding atlas or GPU extension complexity; optimize with the reference quality fixed.
- Complete the component catalog only on the validated shared core, and package the stable path independently of experimental GPU code.

**Final architectural invariant:** one optical engine, one geometry model, one physics model, one scene coordinator, one dependency-driven planner; multiple legal input bindings and thin execution adapters only where Flutter's actual capabilities require them. Performance and fidelity claims must be earned through reproducible evidence.
