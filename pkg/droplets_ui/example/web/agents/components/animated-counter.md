# animated-counter

> Roll a formatted number through each digit.

## Use it

Package: import `package:droplets_ui/droplets_ui.dart`. For **editable source instead**, from the Flutter app root:

```sh
droplet add animated-counter --dry-run
droplet add animated-counter
```

The local entry is `lib/ui/droplet/animated_counter.dart`. Use the package import printed for your app, not a relative internal implementation path.

## Source and usage

- [Dart implementation: droplet_animated_counter.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_animated_counter.dart). Inspect the actual type, constructor and options here; import the public entry in your app.

Gallery examples below use the package import. The command beside each example lists **all** editable ingredients for that particular composition. Demo state, icons, labels and backgrounds belong to the Gallery, not the installer.

- [animated_counter_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_demos/animated_counter_demo.dart) — `droplet add animated-counter action-target tabs`.
- [tabs_custom_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/tabs_custom_demo.dart) — `droplet add tabs animated-counter`.
- [tabs_basic_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/tabs_basic_demo.dart) — `droplet add tabs action-target animated-counter`.

### Supporting Dart files

Keep these paths relative to the Gallery's `lib/` directory when copying examples.

- [`catalog_appearance.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_appearance.dart)
- [`catalog_demos/reference_button_icon.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_demos/reference_button_icon.dart)
- [`catalog_icons.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_icons.dart)
- [`catalog_variants/tab_bar_support.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart)

[Installation and scene setup](https://droplets.makerr.site/agents/getting-started.md) · [All components](https://droplets.makerr.site/llms.txt)
