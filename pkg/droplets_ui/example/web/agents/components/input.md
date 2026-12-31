# input

> Edit text and show validation feedback.

## Use it

Package: import `package:droplets_ui/droplets_ui.dart`. For **editable source instead**, from the Flutter app root:

```sh
droplet add input --dry-run
droplet add input
```

The local entry is `lib/ui/droplet/input.dart`. Use the package import printed for your app, not a relative internal implementation path.

## Source and usage

- [Dart implementation: droplet_editable_text.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_editable_text.dart). Inspect the actual type, constructor and options here; import the public entry in your app.
- [Dart implementation: droplet_text_field.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_text_field.dart). Inspect the actual type, constructor and options here; import the public entry in your app.
- [Dart implementation: droplet_input_feedback.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_input_feedback.dart). Inspect the actual type, constructor and options here; import the public entry in your app.
- [Dart implementation: droplet_selection.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_selection.dart). Inspect the actual type, constructor and options here; import the public entry in your app.

Gallery examples below use the package import. The command beside each example lists **all** editable ingredients for that particular composition. Demo state, icons, labels and backgrounds belong to the Gallery, not the installer.

- [input_basic_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_remaining_variants/input_basic_demo.dart) — `droplet add input button`.
- [dialog_basic_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_remaining_variants/dialog_basic_demo.dart) — `droplet add dialog glyph input button`.
- [select_search_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/select_search_demo.dart) — `droplet add select popover button input`.
- [sweep_options_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_remaining_variants/sweep_options_demo.dart) — `droplet add sweep dialog action-button glyph input tabs button`.

### Supporting Dart files

Keep these paths relative to the Gallery's `lib/` directory when copying examples.

- [`catalog_appearance.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_appearance.dart)
- [`catalog_choice.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_choice.dart)
- [`catalog_demos/optical_page_demo.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_demos/optical_page_demo.dart)
- [`catalog_demos/reference_button_stage.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_demos/reference_button_stage.dart)
- [`catalog_icons.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_icons.dart)
- [`catalog_text.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_text.dart)

[Installation and scene setup](https://droplets.makerr.site/agents/getting-started.md) · [All components](https://droplets.makerr.site/llms.txt)
