# slide-to-confirm

> Require a deliberate drag before committing an action.

## Use it

Package: import `package:droplets_ui/droplets_ui.dart`. For **editable source instead**, from the Flutter app root:

```sh
droplet add slide-to-confirm --dry-run
droplet add slide-to-confirm
```

The local entry is `lib/ui/droplet/slide_to_confirm.dart`. Use the package import printed for your app, not a relative internal implementation path.

## Source and usage

- [Dart implementation: droplet_slide_to_confirm.dart](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/lib/src/controls/droplet_slide_to_confirm.dart). Inspect the actual type, constructor and options here; import the public entry in your app.

Gallery examples below use the package import. The command beside each example lists **all** editable ingredients for that particular composition. Demo state, icons, labels and backgrounds belong to the Gallery, not the installer.

- [slide_to_confirm_compact_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/slide_to_confirm_compact_demo.dart) — `droplet add slide-to-confirm`.
- [slide_to_confirm_mirror_demo](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_variants/slide_to_confirm_mirror_demo.dart) — `droplet add slide-to-confirm action-target`.

### Supporting Dart files

Keep these paths relative to the Gallery's `lib/` directory when copying examples.

- [`catalog_appearance.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_appearance.dart)
- [`catalog_icons.dart`](https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/pkg/droplets_ui/example/lib/catalog_icons.dart)

[Installation and scene setup](https://droplets.makerr.site/agents/getting-started.md) · [All components](https://droplets.makerr.site/llms.txt)
