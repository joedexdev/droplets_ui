# Advanced exports and IconButton compatibility (RC1 candidate)

Scope: additive API-03/05/07 increment against the pinned Flutter 3.50 /
Dart 3.14 family. This is not the complete API compatibility matrix.
Executable candidates: `pkg/liquidglass_ui/test/api/advanced_and_icon_api_test.dart`.
No runtime acceptance is implied by the source changes.

| Public API | Contract and deliberate difference |
| --- | --- |
| `liquidglass_ui/advanced.dart` | Narrow re-exports of existing retained scene, scene controller, explicit image source, renderer preference, capabilities, material/optics and adaptive quality policy. Same Dart type identities as the main import; no change to existing main exports. |
| `LiquidDiagnostics.enabled / snapshot()` | Opt-in, read-only, recursively immutable copy of actual isolate-local Dart event aggregates. Disabled reports only its disabled status. No reset, counter mutation, shader handle, GPU time, frame presentation or memory claim. Existing benchmark-only `diagnostics.dart` remains unchanged. |
| `LiquidIconButton.iconSize` | Uses native `ButtonStyle.iconSize`, precedence explicit style > explicit iconSize > Liquid theme style > native defaults. Explicit Icon.size still overrides inherited IconTheme. No changes when the new argument is omitted. |
| `LiquidIconButton.isSelected / selectedIcon` | Same caller-controlled nullable selection convention as native IconButton: null is ordinary action, true chooses selectedIcon if supplied, false uses icon. Selected is forwarded to native selection semantics and WidgetState.selected so normal state-resolving styles work. Callback does not change the supplied value. Existing 48px default button target and native keyboard/disabled dispatch remain. No promise of identical Material selected colors; use standard ButtonStyle. |

Native contract reference: pinned SDK Material IconButton implementation,
https://api.flutter.dev/flutter/material/IconButton-class.html.
The current SDK uses the extracted `material_ui` library.

Still outstanding: general `LiquidBackdropSource` freshness/mapping contract,
group-scoped identity and automatic cohesion, optical route transitions and
complete API snapshot/compatibility inventory. No aliases are introduced for
those missing behaviors. Diagnostics do not provide per-control backend or
freshness status beyond the actual published aggregates.
