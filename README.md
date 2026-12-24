# Liquid Glass UI for Flutter

**Glass that bends, blends and reacts.** Native Flutter widgets for expressive optical interfaces, with calibrated refraction, editable source components, and a real documentation Gallery.

> **Development preview · 0.1.0-dev.1 (planned)** — source is available in Git; neither Dart package has been published to pub.dev yet. This is not a production/RC1 claim.

![Actual Liquid Glass Button preview, source installer and notification in the native macOS Gallery](docs/media/gallery-button.png)

## Two ways to use it

**Import the package.** Clone this repository beside your Flutter app. On Flutter **3.50.4 / Dart 3.14.4** (tested baseline), use a local path in your existing app's pubspec:

```yaml
dependencies:
  liquidglass_ui:
    path: ../liquidglass_ui/pkg/liquidglass_ui
```

Run `flutter pub get`. The runtime uses native Flutter Widgets, not Material or Cupertino.

```dart
import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

// Inside your LiquidTheme and LiquidScene:
LiquidButton(
  onPressed: () {},
  child: const Text('Continue'),
)
```

See the [complete runnable widget example](pkg/liquidglass_ui/README.md).

**Own the source instead.** The separate CLI copies real component Dart and shader dependencies into your app. From the clone root:

```sh
dart install "liquidglass_ui_cli@{path: $PWD/pkg/liquidglass_ui_cli}"
```

Then from the existing Flutter app's root:

```sh
liquid add button date-reel
liquid list
```

Use the import printed by the installer and edit the source in your own app. The tool protects local edits and covers 22 component families / 28 registry entries. [Source CLI guide](pkg/liquidglass_ui_cli/README.md).

## Explore the Gallery

```sh
cd pkg/liquidglass_ui/example
flutter pub get
flutter run -d macos -t lib/main.dart
```

77 routes/placements: live demo previews, Shiki-highlighted source, copyable installation commands, and credits. Web: `flutter run -d chrome -t lib/main.dart`.

## Repository

| Path | Purpose |
|---|---|
| [pkg/liquidglass_ui](pkg/liquidglass_ui) | Native Widgets-only runtime, controls and shader optics |
| [pkg/liquidglass_ui_cli](pkg/liquidglass_ui_cli) | Editable-source installer and deterministic registry |
| [pkg/liquidglass_ui_gpu](pkg/liquidglass_ui_gpu) | Optional experimental Flutter GPU implementation |
| [experiments](experiments) | Consumer fixtures, GPU probes and production candidate |
| [experiments/archive](experiments/archive) | Historical performance experiment and owned benchmark source |
| [experiments/results](experiments/results) | Curated historical measured data and evidence hashes |
| [tool](tool) | Shader generation, verification and benchmark tooling |
| [docs](docs/README.md) | API, architecture, evaluations and next steps |

## Develop and verify

Install Flutter/Dart, Node 24 and Python 3.13, then run `bash tool/verify_all.sh` at the root. See [Contributing](CONTRIBUTING.md) and [current status](docs/STATUS.md). The native macOS, Chromium and iOS simulator evidence is limited to the recorded configurations; physical mobile, Windows/Linux native and sustained performance/thermal acceptance remain open. No blanket visual parity claim is made.

## Credit and license

Inspired by Bilal Abdullah Gürşen's [React Liquid Glass](https://github.com/bilalgursen/liquid-glass). See [Credits](Credits.md) and [NOTICE](NOTICE.md) for the people and projects behind this work and applicable third-party terms.

Original project code: [MIT](LICENSE), copyright Youssef Dawoud. Historical own experiment source and publishable numeric results are available. Raw private captures, unverified reference media and the old private Git history are not included.
