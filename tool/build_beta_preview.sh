#!/usr/bin/env bash
# Build an internal gallery preview without publishing it.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter="${FLUTTER:-flutter}"
for program in "$flutter" ditto zip unzip shasum; do
  command -v "$program" >/dev/null || { echo "Missing $program" >&2; exit 1; }
done
cd pkg/liquidglass_ui/example
mkdir -p build
out="$(mktemp -d "$PWD/build/preview.XXXXXX")"
git rev-parse HEAD > "$out/revision.txt"
git status --short -- .. >> "$out/revision.txt"
"$flutter" --version >> "$out/revision.txt"
"$flutter" pub get --enforce-lockfile
"$flutter" build web --release --no-pub --no-web-resources-cdn \
  --no-wasm-dry-run -t lib/docs_main.dart --output "$out/web"
(cd "$out/web" && zip -qr "$out/Liquid-UI-beta-preview-web.zip" .)
"$flutter" build macos --release --no-pub -t lib/docs_main.dart
ditto -c -k --keepParent build/macos/Build/Products/Release/liquidglass_ui_example.app \
  "$out/Liquid-UI-beta-preview-macOS.zip"
(
  cd "$out"
  for archive in *.zip; do unzip -tq "$archive"; done
  shasum -a 256 ./*.zip > SHA256SUMS
  shasum -a 256 -c SHA256SUMS
)
echo "$out"
