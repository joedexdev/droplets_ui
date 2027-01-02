# Liquid Glass gallery

This is the interactive example for the local `droplets_ui` Flutter package. The normal entry point opens the docs gallery, with live controls, source code, and the optional optical diagnostics. It doesn't install the component registry in your app.

## Run the gallery on macOS

With Flutter 3.50.4 and Dart 3.14.4 or compatible:

```sh
# From the repository root
cd pkg/droplets_ui/example
flutter pub get
flutter run -d macos -t lib/main.dart
```

Search for **Range slider**, open its article, then choose **Source**. The Code tab shows selectable, highlighted Dart from the actual bundled demo; **Copy source** copies that file's text rather than the rendered markup. Examples on the **Installation** page distinguish Dart, YAML and terminal commands. Use the gallery’s appearance control to compare light and dark. Search for **Accordion** to try its Tiles variant, or **Button** to see Scrim over a dark backdrop.

## Use Liquid Glass in another Flutter app

- **Whole package:** add a path dependency on `pkg/droplets_ui`, run `flutter pub get` and import `package:droplets_ui/droplets_ui.dart`. There's no Material UI or Shiki dependency required for the app's controls. `shiki_flutter` is a gallery-only dependency.
- **Editable source:** the [source CLI](../../droplets_ui_cli/README.md) supports 38 installable items and 71 distinct demo recipes across 33 component pages. Every component and variant page has a copyable command beside **Source**, and **Get started → Source CLI** explains the workflow. From this repository root, run `dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"` once. In your consumer app, run `droplet add button date-reel`. It prints the exact local import and wires required helpers and shaders; don't install the whole package as well for those copied controls.

The full Gallery is a working-tree development and verification app. The runtime and CLI development prereleases are available on pub.dev; ordinary consumer apps use their hosted dependencies.

## Credits and licenses

Original project code is MIT licensed (Youssef Dawoud, 2026). See [Credits & attribution](Credits.md) for the people and projects behind the Flutter port and their source links, and NOTICE.md for applicable third-party terms. See the license ledger for source provenance. The dev prerelease is not production acceptance.

The full Gallery intentionally uses a **local path dependency** on the parent package so development, visual comparisons, examples, and CI exercise the working tree. Consumer apps use the published development prerelease instead. See [standalone hosted example](../../../examples/hosted_demo/README.md).
