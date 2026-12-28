# Use Droplets UI in Flutter

> Choose **one** ownership model for a control. The normal dependency is convenient; the CLI is for developers who want to own its real editable Dart and shader files.

## A. Import the package

In an existing Flutter app (Flutter `>=3.50.4`, Dart `^3.14.4`):

```sh
flutter pub add droplets_ui --path=/absolute/path/to/droplets_ui/pkg/droplets_ui
```

The [WidgetsApp example](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/experiments/widgets_consumer/lib/main.dart) opens an account menu and shows a notification after selection.

```dart
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() => runApp(const ConsumerApp());

class ConsumerApp extends StatelessWidget {
  const ConsumerApp({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
    color: const Color(0xff18181b),
    pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
      settings: settings,
      pageBuilder: (context, _, _) => builder(context),
    ),
    builder: (_, navigator) => DropletNotificationHost(child: navigator!),
    home: Builder(
      builder: (context) => Center(
        child: DropletPopupMenuButton<String>(
          itemBuilder: (_) => const [
            DropletPopupMenuItem(value: 'notice', child: Text('Show notice')),
          ],
          onSelected: (_) =>
              const DropletSnackBar(content: Text('Saved')).show(context),
          child: const Text('Account menu'),
        ),
      ),
    ),
  );
}
```

The runtime is Widgets-only; it can also live inside an existing Material or Cupertino host. A Navigator/Overlay is needed for routes and overlays. For unscoped notifications wrap the navigator with `DropletNotificationHost` via the app builder. Consult the [widget guide](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/README.md) for the complete host and notification example. The [smoke test](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/experiments/widgets_consumer/test/widgets_consumer_test.dart) exercises this Widgets-only consumer.

## B. Install editable sources instead

Install the separate CLI from the checkout root. Run the remaining commands from your existing Flutter application root.

```sh
dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"
cd /path/to/your/flutter_app
droplet list
droplet add slider --dry-run
droplet add slider
```

Use the import printed for your app. A package named `shop` gets `package:shop/ui/droplet/slider.dart`. Keep the generated receipt, Dart files, shader entries and notices; respect local edits. Inspect changes with `droplet diff slider` before updating. There is no remote shadcn registry or npm step. Do not mix package and source-installed types for the same component.

There are 38 installable IDs; a Gallery composition can use several. For example, see the index's separate entries for `slider` (one thumb), `range-slider` (two), and `slide-to-confirm` (commit a gesture). Read the linked live-demo Dart for its exact API rather than inferring names from the React original.

## Verify and scope

Run `flutter analyze` and your widget tests in the consuming app. This preview uses the matching runtime and CLI from the checkout. Refer to the [migration guide](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/docs/migration-0.2.md) and [acceptance status](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/docs/STATUS.md). Inspect the source links for the 0.2 preview branch; when locked to an older package, consult that release's files/API instead. Original code is [MIT](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/LICENSE); retain the applicable [third-party notices](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/NOTICE.md).

[Return to the component index](https://droplets.makerr.site/llms.txt).
