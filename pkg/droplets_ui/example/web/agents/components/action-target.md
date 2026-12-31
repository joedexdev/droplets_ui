# action-target

> Make a custom target usable as an action.

## Use it

Package: import `package:droplets_ui/droplets_ui.dart`. For **editable source instead**, from the Flutter app root:

```sh
droplet add action-target --dry-run
droplet add action-target
```

The local entry is `lib/ui/droplet/action_target.dart`. Use the package import printed for your app, not a relative internal implementation path.

## Source and usage

- [Dart implementation: droplet_action_target.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_action_target.dart). Inspect the actual type, constructor and options here; import the public entry in your app.

Gallery examples below use the package import. The command beside each example lists **all** editable ingredients for that particular composition. Demo state, icons, labels and backgrounds belong to the Gallery, not the installer.

- [badge_basic_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/badge_basic_demo.dart) — `droplet add badge action-target`.
- [tab_bar_basic_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/tab_bar_basic_demo.dart) — `droplet add tabs action-target`.
- [slide_to_confirm_mirror_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/slide_to_confirm_mirror_demo.dart) — `droplet add slide-to-confirm action-target`.
- [tab_bar_lens_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/tab_bar_lens_demo.dart) — `droplet add tabs action-target`.
- [More recipes](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui_cli/gallery_commands.json).

### Supporting Dart files

Keep these paths relative to the Gallery's `lib/` directory when copying examples.

- [`catalog_appearance.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_appearance.dart)
- [`catalog_demos/reference_button_icon.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_demos/reference_button_icon.dart)
- [`catalog_demos/reference_button_stage.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_demos/reference_button_stage.dart)
- [`catalog_icons.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_icons.dart)
- [`catalog_text.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_text.dart)
- [`catalog_variants/badge_demo_support.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/badge_demo_support.dart)
- [`catalog_variants/tab_bar_support.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart)

[Installation and scene setup](https://droplets.makerr.site/agents/getting-started.md) · [All components](https://droplets.makerr.site/llms.txt)
