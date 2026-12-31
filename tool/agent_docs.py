"""Generate the Gallery's no-JavaScript agent docs and package discovery indices."""
import argparse
import json
import re
import runpy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CORE = ROOT / "pkg/droplets_ui"
CLI = ROOT / "pkg/droplets_ui_cli"
GALLERY = CORE / "example"
WEB = GALLERY / "web"
SITE = "https://droplets.makerr.site"
RAW = "https://raw.githubusercontent.com/joedexdev/droplets_ui/feature/droplet-0.2/"
# Editorial intent only. Install IDs, entry libraries, demo paths, requirements
# and versions are read from the sources that the package actually ships.
INTENT = {
    "accordion": "Reveal or collapse a section of content.",
    "action-button": "Show an action and its changing state in the same button.",
    "action-target": "Make a custom target usable as an action.",
    "app-bar": "Place actions and a title above a page.",
    "badge": "Show a short status label.",
    "button": "Trigger one action on press.",
    "button-group": "Present related actions as one control.",
    "card": "Place content on a glass surface.",
    "checkbox": "Select or clear one option in a form.",
    "date-reel": "Scroll through date or time values.",
    "dialog": "Present a modal decision or a short form.",
    "dropdown-menu": "Open a compact list of actions from a trigger.",
    "glyph": "Draw the library's small interface symbols.",
    "group": "Group nearby glass surfaces for optical merging.",
    "input": "Edit text and show validation feedback.",
    "menu": "Anchor directional or nested menus.",
    "popover": "Show a small contextual surface beside an anchor.",
    "progress": "Display progress or a pending state.",
    "range-slider": "Choose two bounds with two thumbs; not a single value.",
    "search": "Enter a query in a search field.",
    "select": "Choose a value from a dropdown.",
    "slide-to-confirm": "Require a deliberate drag before committing an action.",
    "slider": "Adjust one continuous value with one thumb; not a range.",
    "sweep": "Transition page content using a moving optical band.",
    "switch": "Turn a setting on or off.",
    "tabs": "Move the selected indicator between segments.",
    "toast": "Show a temporary notification, optionally with an action.",
    "tooltip": "Label or explain a control on focus or hover.",
}

INTENT.update(runpy.run_path(str(CLI / "tool/build_registry.py"))["DESCRIPTIONS"])


def raw(path):
    p = ROOT / path
    if not p.is_file():
        raise ValueError(f"Missing documented source: {p.relative_to(ROOT)}")
    return RAW + p.relative_to(ROOT).as_posix()


def field(path, name):
    text = path.read_text()
    return re.search(rf"^{name}:\s*(\S+)", text, re.M)[1]


def gallery_helpers(examples):
    """Collect local Dart support files for the linked Gallery examples."""
    pending = [GALLERY / name for name, _ in examples]
    seen = set(pending)
    helpers = []
    while pending:
        source = pending.pop()
        for uri in re.findall(r"""^(?:import|export|part)\s+['"]([^'"]+)['"]""",
                              source.read_text(), re.MULTILINE):
            if ":" in uri:
                continue
            dependency = (source.parent / uri).resolve()
            if not dependency.is_relative_to(GALLERY / 'lib') or not dependency.is_file():
                raise ValueError(f"Invalid Gallery dependency in {source.name}: {uri}")
            if dependency not in seen:
                seen.add(dependency)
                helpers.append(dependency)
                pending.append(dependency)
    return sorted(helpers)


def build():
    registry = runpy.run_path(str(CLI / "tool/build_registry.py"))
    roots = registry["ROOTS"]
    if set(roots) != set(INTENT):
        raise ValueError(f"Component intent mismatch: {sorted(set(roots) ^ set(INTENT))}")
    recipes = json.loads((CLI / "gallery_commands.json").read_text())
    for path, ids in recipes.items():
        raw(GALLERY / path)
        if not ids or set(ids) - set(roots):
            raise ValueError(f"Unknown component in recipe {path}: {ids}")
    runtime = field(CORE / "pubspec.yaml", "version")
    cli = field(CLI / "pubspec.yaml", "version")
    manifest = (CORE / "pubspec.yaml").read_text()
    dart = re.search(r"^  sdk: (.+)$", manifest, re.M)[1]
    flutter = re.search(r"^  flutter: '([^']+)'$", manifest, re.M)[1]
    base = SITE + "/agents/"
    index = [
        "# Droplets UI for Flutter",
        "",
        "> Native Flutter glass controls. Choose a component by what it does, then use the package or install its editable Dart source.",
        "",
        f"Development prereleases: droplets_ui {runtime}, droplets_ui_cli {cli}. Runtime constraints: Flutter {flutter}, Dart {dart}. Not a production/RC1 acceptance claim.",
        "",
        "## Start here",
        f"- [Install and run a real Flutter example]({base}getting-started.md): package dependency versus editable sources; imports, scene setup, and verification.",
        f"- [Complete Gallery recipes]({raw(CLI / 'gallery_commands.json')}): map each real demo source path to all the CLI IDs it needs.",
        "",
        "## Components",
    ]
    pages = {}
    for slug in sorted(roots):
        intent = INTENT[slug]
        index.append(f"- [{slug}]({base}components/{slug}.md): {intent}")
        entries = roots[slug]
        entry = registry["barrel"](slug)
        selected = [(p, ids) for p, ids in recipes.items() if slug in ids]
        selected.sort(key=lambda pair: (pair[1][0] != slug, len(pair[1]), "basic" not in pair[0], pair[0]))
        body = [
            f"# {slug}", "", f"> {intent}", "",
            "## Use it", "",
            "Package: import `package:droplets_ui/droplets_ui.dart`. "
            "For **editable source instead**, from the Flutter app root:", "",
            "```sh", f"droplet add {slug} --dry-run", f"droplet add {slug}", "```", "",
            f"The local entry is `{entry}`. Use the package import printed for your app, not a relative internal implementation path.", "",
            "## Source and usage", "",
        ]
        for path in entries:
            body.append(f"- [Dart implementation: {Path(path).name}]({raw(CORE / 'lib/src' / path)}). Inspect the actual type, constructor and options here; import the public entry in your app.")
        if entries[0].startswith("blocks/"):
            body.extend(["", "## Run the example", "", f"`droplet add {slug} --example` installs a runnable example alongside the editable block."])
        body.extend(["", "Gallery examples below use the package import. The command beside each example lists **all** editable ingredients for that particular composition. Demo state, icons, labels and backgrounds belong to the Gallery, not the installer.", ""])
        for path, ids in selected[:4]:
            body.append(f"- [{Path(path).stem}]({raw(GALLERY / path)}) — `droplet add {' '.join(ids)}`.")
        if len(selected) > 4:
            body.append(f"- [More recipes]({raw(CLI / 'gallery_commands.json')}).")
        helpers = gallery_helpers(selected[:4])
        if helpers:
            body.extend(["", "### Supporting Dart files", "",
                         "Keep these paths relative to the Gallery's `lib/` directory when copying examples.", ""])
            for helper in helpers:
                relative = helper.relative_to(GALLERY / "lib").as_posix()
                body.append(f"- [`{relative}`]({raw(helper)})")
        body.extend(["", f"[Installation and scene setup]({base}getting-started.md) · [All components]({SITE}/llms.txt)"])
        pages[WEB / f"agents/components/{slug}.md"] = "\n".join(body) + "\n"
    index += ["", "## Optional",
              f"- [Runtime widget guide]({raw(CORE / 'README.md')}): integration notes, notifications and host interoperability.",
              f"- [CLI reference]({raw(CLI / 'README.md')}): ownership, dry runs, receipts, conflicts and local development.",
              f"- [Release status]({raw('docs/STATUS.md')}): measured configurations and outstanding gates.",
              f"- [MIT license]({raw('LICENSE')}): original project code.",
              f"- [Third-party notices]({raw('NOTICE.md')}): attribution and third-party terms shipped with the code."]
    text = "\n".join(index) + "\n"
    for dest in [ROOT, CORE, CLI, WEB]:
        pages[dest / "llms.txt"] = text
    example = ROOT / "experiments/widgets_consumer/lib/main.dart"
    pages[WEB / "agents/getting-started.md"] = f"""# Use Droplets UI in Flutter

> Choose **one** ownership model for a control. The normal dependency is convenient; the CLI is for developers who want to own its real editable Dart and shader files.

## A. Import the package

In an existing Flutter app (Flutter `{flutter}`, Dart `{dart}`):

```sh
flutter pub add droplets_ui --path=/absolute/path/to/droplets_ui/pkg/droplets_ui
```

The [WidgetsApp example]({raw(example)}) opens an account menu and shows a notification after selection.

```dart
{example.read_text().rstrip()}
```

The runtime is Widgets-only; it can also live inside an existing Material or Cupertino host. A Navigator/Overlay is needed for routes and overlays. For unscoped notifications wrap the navigator with `DropletNotificationHost` via the app builder. Consult the [widget guide]({raw(CORE / 'README.md')}) for the complete host and notification example. The [smoke test]({raw('experiments/widgets_consumer/test/widgets_consumer_test.dart')}) exercises this Widgets-only consumer.

## B. Install editable sources instead

Install the separate CLI from the checkout root. Run the remaining commands from your existing Flutter application root.

```sh
dart install "droplets_ui_cli@{{path: $PWD/pkg/droplets_ui_cli}}"
cd /path/to/your/flutter_app
droplet list
droplet add slider --dry-run
droplet add slider
```

Use the import printed for your app. A package named `shop` gets `package:shop/ui/droplet/slider.dart`. Keep the generated receipt, Dart files, shader entries and notices; respect local edits. Inspect changes with `droplet diff slider` before updating. There is no remote shadcn registry or npm step. Do not mix package and source-installed types for the same component.

There are {len(roots)} installable IDs; a Gallery composition can use several. For example, see the index's separate entries for `slider` (one thumb), `range-slider` (two), and `slide-to-confirm` (commit a gesture). Read the linked live-demo Dart for its exact API rather than inferring names from the React original.

## Verify and scope

Run `flutter analyze` and your widget tests in the consuming app. This preview uses the matching runtime and CLI from the checkout. Refer to the [migration guide]({raw('docs/migration-0.2.md')}) and [acceptance status]({raw('docs/STATUS.md')}). Inspect the source links for the 0.2 preview branch; when locked to an older package, consult that release's files/API instead. Original code is [MIT]({raw('LICENSE')}); retain the applicable [third-party notices]({raw('NOTICE.md')}).

[Return to the component index]({SITE}/llms.txt).
"""
    return pages


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--check", action="store_true", help="Check tracked outputs without writing.")
    args = p.parse_args()
    expected = build()
    stale = set((WEB / "agents").rglob("*.md")) - expected.keys()
    for path, content in expected.items():
        if args.check:
            if not path.exists() or path.read_text() != content:
                stale.add(path)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
    if stale:
        sys.exit("Stale agent docs (regenerate and remove retired pages): " +
                 ", ".join(str(p.relative_to(ROOT)) for p in sorted(stale)))
    print(f"Agent docs: {len(INTENT)} components, {len(expected)} files {'verified' if args.check else 'written'}.")


if __name__ == "__main__":
    main()
