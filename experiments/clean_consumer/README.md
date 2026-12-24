# Independent consumer fixture

This is a separate non-published Flutter package, not a test inside the
library or its example. It resolves dependencies independently. The ordinary
app and control tests use only `package:liquidglass_ui/liquidglass_ui.dart` from the
library; a separate advanced test uses `package:liquidglass_ui/advanced.dart`.
It imports the ordinary
Material and Cupertino libraries for Flutter 3.50.0: `material_ui` 1.13.0
and `cupertino_ui` 1.1.8 (the SDK's old `flutter/material.dart` and
`flutter/cupertino.dart` entry points are deprecated in this exact SDK).
There are no overrides, internal imports, custom shader assets or optional
GPU dependencies. The ordinary app remains initialization-free and uses no
explicit scene. The advanced test deliberately opts into a real retained
scene and observes its public source-selection results.

From the repository root, with the pinned Flutter 3.50.0 / Dart 3.14.0:

```sh
cd experiments/clean_consumer
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
```

The path dependency points to the sibling production package, not an
example or fake library. The fixture works without generating platform
runners: the widget-test compiler builds the independent app and its
dependency assets. For a clean external checkout/copy, preserve this
relative path (or set the path to the exact candidate package).

The fixture has its own retained lockfile. Use `flutter pub get
--enforce-lockfile` for subsequent serial acceptance and check drift/custody.
The direct Material/Cupertino versions match the existing production package
lock.

## Additional public API coverage

- `test/consumer_test.dart`: existing Material and Cupertino app contracts.
- `test/group_public_test.dart`: ordinary scoped `glassId` on an icon and
  search field, caller-owned editing/focus and callbacks, and a shadow-free
  vertical group with actual native tap/keyboard actions and a passive gap.
  These deliberately use no scene and high contrast; they validate the
  public API and independent fallback, not shader merging or optical morphs.
- `test/advanced_public_test.dart`: actual asynchronous retained scene
  capture using the public owner declaration, source-selection result
  fields (coverage, pixel region, ownership, quality, capture sequence
  and UTC request/publication timestamps), current vs explicitly unverified
  freshness, stale/wrong-source rejection, controller revocation and
  recovery on a distinct declaration. The native foreground stays usable
  across available/unavailable requests. No mock frame, pixel readback,
  GPU instrumentation or shader-loading assertion is used. High contrast
  makes source-selection eligibility independent of compiled optical assets.

The new fixtures are authored, not executed by the implementation worker.
Serial analysis and test acceptance against the exact successor remain
pending. No claim of full constructor coverage, current displayed-frame
freshness, optical fidelity, device or shader performance acceptance.

See [compatibility matrix](../../docs/flutter-api-compatibility.md).
