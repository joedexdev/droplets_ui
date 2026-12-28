## 0.2.0-dev.1

Breaking change. Added installable blocks and runnable examples, item inspection, migration, conflict checks and lifecycle commands. New source installs use ui/droplet and a version 2 receipt.

## Unreleased

- Refresh editable sources and shaders for the new scene and control APIs.

## 0.1.0-dev.3

- Synchronize the source registry with runtime 0.1.0-dev.2, including the smooth icon-button label size transition. The installed executable remains `droplet`.

## 0.1.0-dev.2

- Rename the executable from `liquid` to `droplet`. Reinstall this CLI version and use `droplet add button`; no changes to runtime APIs, source paths, shaders or existing installation receipts are required.
- Align help, errors, Gallery copy commands and guides with the new executable.

## 0.1.0-dev.1

- Initial public development prerelease of droplets_ui_cli; executable remains liquid.
- 28 offline source entries: 22 component families and six shared ingredients.
- Real editable source and shaders; idempotent install, conflict-safe preflight, local changes preserved, dry-run and diff inspection.
- Requires Flutter 3.50.4 / Dart 3.14.4 consumer baseline. Not production acceptance.
