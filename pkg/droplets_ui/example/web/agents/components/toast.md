# toast

> Show a temporary notification, optionally with an action.

## Use it

Package: import `package:droplets_ui/droplets_ui.dart`. For **editable source instead**, from the Flutter app root:

```sh
droplet add toast --dry-run
droplet add toast
```

The local entry is `lib/ui/droplet/toast.dart`. Use the package import printed for your app, not a relative internal implementation path.

## Source and usage

- [Dart implementation: droplet_toast.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_toast.dart). Inspect the actual type, constructor and options here; import the public entry in your app.
- [Dart implementation: droplet_snack_bar.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_snack_bar.dart). Inspect the actual type, constructor and options here; import the public entry in your app.

Gallery examples below use the package import. The command beside each example lists **all** editable ingredients for that particular composition. Demo state, icons, labels and backgrounds belong to the Gallery, not the installer.

- [toast_basic_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_remaining_variants/toast_basic_demo.dart) — `droplet add toast button`.
- [toast_custom_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_remaining_variants/toast_custom_demo.dart) — `droplet add toast button`.
- [toast_types_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_remaining_variants/toast_types_demo.dart) — `droplet add toast progress button`.

### Supporting Dart files

Keep these paths relative to the Gallery's `lib/` directory when copying examples.

- [`catalog_demos/reference_button_stage.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_demos/reference_button_stage.dart)
- [`catalog_remaining_variants/toast_demo_icon.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_remaining_variants/toast_demo_icon.dart)

[Installation and scene setup](https://droplets.makerr.site/agents/getting-started.md) · [All components](https://droplets.makerr.site/llms.txt)
