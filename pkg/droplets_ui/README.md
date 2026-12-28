# Droplets UI

[Explore the live interactive Droplets UI Gallery and documentation](https://droplets.makerr.site).

A high-fidelity, GPU-accelerated Droplets UI design system for Flutter
inspired by [bilalgursen/liquid-glass](https://github.com/bilalgursen/liquid-glass),
with real calibrated edge/radial/bezel refraction, 1-read prefiltered Gaussian
frost, smooth-min SDF cohesion, page-level Gather/Sweep optics, and idiomatic
Flutter controls.

Requires **Flutter 3.50.4+ / Dart 3.14.4+**. **0.2.0-dev.1** is a source preview. For the former Liquid API use the 0.1 packages.

Read the [agent index](llms.txt) in this checkout or fetch [the Gallery’s plain-text index](https://droplets.makerr.site/llms.txt). It links each supported control to its install command and real Dart usage; no JavaScript is required.

## Compose an interaction

```dart
DropletSettingsCard(
  initialValue: .75,
  onSave: saveBrightness,
  onCompleted: refreshPreview,
  onError: reportFailure,
)
```

A settings card owns its draft. Its save button and slider share one controller. Use DropletActionButton or DropletSlideToConfirm directly when you already own the form. Return a Future from onPressed or onConfirm and keep side effects in onCompleted and onError. Override contentBuilder only for custom labels.

For playback, checkout and slides see DropletMediaToolbar, DropletCheckoutConfirmation and DropletGalleryCarousel. Use DropletAnimatedSwap for changing keyed children, DropletAnimatedCounter for formatted values and DropletAnimatedReveal for disclosure. Use size, variant and DropletButton.styleFrom for common visual overrides.

## Quick start

In an existing Flutter application:

```sh
flutter pub add droplets_ui --path=/absolute/path/to/droplets_ui/pkg/droplets_ui
```

Or set the dependency in `pubspec.yaml`:

```yaml
dependencies:
  droplets_ui:
    path: /absolute/path/to/droplets_ui/pkg/droplets_ui
```

Run `flutter pub get`. For editable source instead, see the [source installer](https://pub.dev/packages/droplets_ui_cli). The package and CLI are independent alternatives. A development prerelease constraint is intentional. For repository contributors, the checkout Gallery still runs against the local working tree.

Native macOS, Chromium and iOS-simulator evidence is not proof of physical mobile devices or native Windows/Linux performance.

The ordinary `package:droplets_ui/droplets_ui.dart` import runs on Flutter Widgets without depending on Material or Cupertino. Give `GlassDemo` a Navigator/Overlay, e.g. as a `WidgetsApp` page. For unscoped snack bars/toasts, wrap the navigator with `DropletNotificationHost` using `WidgetsApp.builder`. Keep page Gather inside a page, beneath the navigator overlay, so it never paints over a live toast. Embedding under a host app’s own Material or Cupertino navigator remains supported.

```dart
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

class GlassDemo extends StatelessWidget {
  const GlassDemo({super.key});

  @override
  Widget build(BuildContext context) {
    return DropletTheme(
      data: const DropletThemeData(),
      child: DropletPageOpticsHost(
        child: DropletToastScope(
          rippleTarget: .rootHost,
          useOverlay: true,
          child: DropletScene(
            background: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFE0ECFF), Color(0xFFFFE4F2)],
                ),
              ),
            ),
            child: Center(
              child: DropletSurface(
                material: .clear,
                quality: .reference,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: const Text('Liquid Glass'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

### Action Button with Full-Page Optical Sweep

Place this button under a `DropletPageOpticsHost` and supply your own
`Future<void> runDeploy()` callback.

```dart
DropletActionButton(
  onPressed: runDeploy,
  sweep: const DropletActionSweep(from: .center, root: true),
  onCompleted: () => debugPrint('Deployment complete'),
  child: const Text('Deploy to production'),
)
```

### Apple HIG Glass Dialog

```dart
await showDropletDialog<bool>(
  context: context,
  builder: (context) => DropletAlertDialog(
    title: const Text('Discard draft?'),
    content: const Text('Unsaved changes will be permanently lost.'),
    actions: [
      DropletDialogAction(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      DropletDialogAction(
        role: .destructive,
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Discard'),
      ),
    ],
  ),
);
```

---

## Key Capabilities

- **Calibrated Optical Shaders (`shaders/optics.glsl`)**: Edge, radial, and
  spectral bezel refraction, press/cursor specular rim lighting, sibling color
  reflection (`surface_edge_*_press_reflection.frag`), and bounded smooth-min
  SDF cohesion (`cohesion_edge_*.frag`).
- **1-Read Separable Prefiltered Frost**: `DropletScene` and explicit
  `DropletImageSource` surfaces prefilter frosted backdrops via hardware linear
  Gaussian taps (`128–384` fragment reads/px down to `1–3` reads/px).
- **Scoped Page Optics (`DropletPageOpticsHost`)**: Wrap your root viewport or
  any parent card to drive Gather ripples (`DropletToastScope` with
  `DropletToastRippleTarget`) and synchronized Gather -> Strike -> Wave sweeps
  (`DropletActionButton` + `DropletActionSweep`).
- **Complete Control Suite**: Buttons (including `.tonal`/`.tonalIcon`), Action
  Button, Button Group, Slide to Confirm, Tabs (`.secondary`), Switch,
  Checkbox, Radio, Slider, Range Slider, Segmented Controls, Material-free
  Email/Text Inputs (`DropletInputErrorPill`), Layered Search, Select, Dropdown
  Menu, Menu + Submenus, Popover, Dialogs (`DropletDialogAction`), Bottom Sheet,
  Accordion, Badge (`.marquee`), Progress Indicators, Toast, and Date Reel.
- **Portable Architecture**: `package:droplets_ui` has zero hard dependency on
  `flutter_gpu` and runs on Desktop, Mobile, and Web. The optional native
  experimental backend lives separately in `pkg/droplets_ui_gpu`.

---

## Documentation & Commands

- Full API guide: [`docs/public-api.md`](https://github.com/joedexdev/droplets_ui/blob/main/docs/public-api.md)
- Flutter compatibility & contracts: [`docs/flutter-api-compatibility.md`](https://github.com/joedexdev/droplets_ui/blob/main/docs/flutter-api-compatibility.md)
- Renderer & performance benchmarks: [`docs/performance.md`](https://github.com/joedexdev/droplets_ui/blob/main/docs/performance.md), [`docs/adr/0001-renderer-selection.md`](https://github.com/joedexdev/droplets_ui/blob/main/docs/adr/0001-renderer-selection.md)
- Latest overhaul & status: [`docs/STATUS.md`](https://github.com/joedexdev/droplets_ui/blob/main/docs/STATUS.md), [`docs/fidelity-overhaul-status.md`](https://github.com/joedexdev/droplets_ui/blob/main/docs/fidelity-overhaul-status.md)

```bash
# From the repository root, run package tests and analysis
cd pkg/droplets_ui
flutter pub get
flutter analyze
flutter test

# Launch the interactive docs gallery (live previews + copyable code)
cd example
flutter run -d macos -t lib/main.dart    # normal docs, with diagnostics launcher
# docs-only: lib/docs_main.dart; diagnostics-only: lib/diagnostics_main.dart
```

## Credits and licenses

Original project code is MIT licensed (Youssef Dawoud, 2026). See [Credits & attribution](Credits.md) for the people and projects behind the Flutter port and their source links, and NOTICE.md for applicable third-party terms. See the linked license ledger for source provenance. The development prerelease is not production acceptance.
