# Use Droplets UI in Flutter

> Choose **one** ownership model for a control. The normal dependency is convenient; the CLI is for developers who want to own its real editable Dart and shader files.

## A. Import the package

In an existing Flutter app (Flutter `>=3.50.4`, Dart `^3.14.4`):

```sh
flutter pub add 'droplets_ui:^0.1.0-dev.2'
```

This is the full [hosted consumer example](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/examples/hosted_demo/lib/main.dart), not pseudocode. It renders a button on a scene in a WidgetsApp. Replace its label, background and callback with your app's content.

```dart
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() => runApp(
  WidgetsApp(
    color: const Color(0xff18181b),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    home: const GlassDemo(),
  ),
);

class GlassDemo extends StatelessWidget {
  const GlassDemo({super.key});

  @override
  Widget build(BuildContext context) {
    return LiquidTheme(
      data: const LiquidThemeData(material: LiquidMaterial.clear),
      child: LiquidScene(
        background: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xffc6dffd), Color(0xffffd8ec)],
            ),
          ),
        ),
        child: Center(
          child: LiquidButton(
            onPressed: () {},
            child: const Text('Droplets UI'),
          ),
        ),
      ),
    );
  }
}
```

The runtime is Widgets-only; it can also live inside an existing Material or Cupertino host. A Navigator/Overlay is needed for routes and overlays. For unscoped notifications wrap the navigator with `LiquidNotificationHost` via the app builder. Consult the [widget guide](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/pkg/droplets_ui/README.md) for the complete host and notification example. The [smoke test](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/examples/hosted_demo/test/hosted_demo_test.dart) checks the button and a real packaged shader.

## B. Install editable sources instead

Install the separate CLI with Dart, then run these commands from the **existing Flutter application root**:

```sh
dart install droplets_ui_cli@0.1.0-dev.3
droplet list
droplet add slider --dry-run
droplet add slider
```

Use the import printed for your app. A package named `shop` gets `package:shop/ui/liquid/slider.dart`. Keep the generated receipt, Dart files, shader entries and notices; respect local edits. Inspect changes with `droplet diff slider` before updating. There is no remote shadcn registry or npm step. Do not mix package and source-installed types for the same component.

There are 28 installable IDs; a Gallery composition can use several. For example, see the index's separate entries for `slider` (one thumb), `range-slider` (two), and `slide-to-confirm` (commit a gesture). Read the linked live-demo Dart for its exact API rather than inferring names from the React original.

## Verify and scope

Run `flutter analyze` and your widget tests in the consuming app. The [published runtime](https://pub.dev/packages/droplets_ui/versions/0.1.0-dev.2) and [CLI](https://pub.dev/packages/droplets_ui_cli/versions/0.1.0-dev.3) are development prereleases; see [acceptance status](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/docs/STATUS.md). Inspect the source links for the current main branch; when locked to an older package, consult that release's files/API instead. Original code is [MIT](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/LICENSE); retain the applicable [third-party notices](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/NOTICE.md).

[Return to the component index](https://droplets.makerr.site/llms.txt).
