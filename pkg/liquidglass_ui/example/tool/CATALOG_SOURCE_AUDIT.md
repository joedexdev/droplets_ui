# Gallery source and CLI coverage

The Gallery’s **Get started → Source CLI** guide explains the optional private source installer. Every component and variant article has a glass copy button beside **Source**. It copies the exact install recipe, including the other public controls a composite preview uses. Normal package users do not need this command.

**Preview → Code** reads the compiled Dart entry file from the bundled assets, not a lookalike snippet. The file buttons also expose its Gallery-local source dependencies, including appearance, choice, icons and text. **Usage** is intentionally a shorter, typed example; its callbacks/state are caller-owned. The CLI installs editable control sources and their runtime requirements, not the surrounding Gallery stage and illustrative artwork. Use the imports the CLI prints for your own app.

Run from `pkg/liquidglass_ui/example` on the merged Gallery/CLI checkout:

```sh
python3 tool/sync_cli_commands.py --check
dart run tool/check_catalog_snippets.dart
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub --dart-define=LIQUID_AUDIT_NARROW=true test/catalog_route_source_audit_test.dart
flutter test -d macos --no-pub --dart-define=LIQUID_CAPTURE=true integration_test/catalog_source_registry_test.dart
```

- Registry commands are generated from `pkg/liquidglass_ui_cli/gallery_commands.json`. Run the sync script without `--check` after intentional catalog changes. The checked-in generated map lets a normal Gallery build run without a CLI install or network connection.
- The route suite covers all five guides, 22 component articles, and 55 variant placements (54 distinct variants, one shared Button group). Those 77 routes exercise 56 distinct compiled entry files and 70 distinct source files including their transitive local imports. It copies the actual Markdown/CLI and compares the Code tab and bundled assets to the source on disk; set `LIQUID_CATALOG_REPORT=/absolute/path/report.json` for a per-route inventory. Run it at both the desktop and compact widths.
- The snippet audit supplies typed caller state, analyzes every displayed Dart usage or guide snippet, and checks the article property identifiers against the reviewed public API inventory. YAML and terminal examples are instructions, not Dart snippets.
- The native macOS test opens the real Gallery and Source CLI guide, copies the Button command, switches from Button preview to an actual helper file, and copies the six-control Sweep Options command at 393 logical pixels. It can save four PNGs and prints their directory. It intercepts clipboard writes only for the test; the user's clipboard is preserved.
- This checks Gallery correctness and local CLI coverage, not optical identity to React, public registry publication, or physical-device acceptance.
