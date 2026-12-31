#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER="${FLUTTER:-flutter}"
DART="${DART:-dart}"

for executable in "$FLUTTER" "$DART" node python3; do
  if ! command -v "$executable" >/dev/null; then
    echo "Missing executable: $executable (see README.md for setup)" >&2
    exit 1
  fi
done
python3 -c 'import sys; sys.version_info >= (3, 11) or sys.exit("Verification requires Python 3.11+ for hashlib.file_digest")'

cd "$ROOT"
echo "=== 1. Shader generation checks ==="
"$DART" tool/generate_shaders.dart --check
"$DART" tool/generate_cohesion_shader.dart --check
"$DART" tool/generate_merged_shader.dart --check
"$DART" tool/frost_optimization/check_arithmetic_generator.dart
"$DART" tool/frost_optimization/backdrop_buckets.dart --check
"$DART" tool/benchmark_search.dart --check

echo "=== 2. Registry, generated Gallery recipes and notice checks ==="
python3 -B tool/agent_docs.py --check
python3 -B pkg/droplets_ui_cli/tool/build_registry.py --check
python3 -B pkg/droplets_ui/example/tool/sync_cli_commands.py --check
python3 -B tool/check_notice_custody.py --require-tracked-locks
python3 -B pkg/droplets_ui/example/tool/check_font_coverage.py

echo "=== 3. Node & Python tool tests ==="
node --test tool/compare_gallery_readiness_test.mjs tool/gallery_motion_test.mjs tool/stage_error_test.mjs tool/benchmark_gallery_test.mjs pkg/droplets_ui/example/tool/*_test.mjs
python3 -B -m unittest discover -s tool -p 'test_*.py'

echo "=== 4. Flutter analyze (package, example, interop and pure Widgets consumers) ==="
(cd pkg/droplets_ui && "$FLUTTER" pub get --enforce-lockfile && "$FLUTTER" analyze --no-pub)
(cd pkg/droplets_ui/example && "$FLUTTER" pub get --enforce-lockfile && "$FLUTTER" analyze --no-pub)
(cd experiments/clean_consumer && "$FLUTTER" pub get --enforce-lockfile && "$FLUTTER" analyze --no-pub)
(cd experiments/widgets_consumer && "$FLUTTER" pub get --enforce-lockfile && "$FLUTTER" analyze --no-pub)

(cd pkg/droplets_ui/example && "$DART" run tool/check_web_worker.dart)

echo "=== 5. Pinned Dart formatting, Gallery snippets and source CLI ==="
(cd pkg/droplets_ui && "$DART" format --output=none --set-exit-if-changed lib test example/lib example/test example/integration_test example/tool)
(cd pkg/droplets_ui/example && "$DART" run tool/check_catalog_snippets.dart)
(cd pkg/droplets_ui_cli && "$DART" pub get --enforce-lockfile && "$DART" analyze && "$DART" test)

echo "=== 6. Flutter unit/widget tests ==="
(cd pkg/droplets_ui && "$FLUTTER" test --no-pub)
(cd pkg/droplets_ui/example && "$FLUTTER" test --no-pub)
(cd experiments/clean_consumer && "$FLUTTER" test --no-pub)
(cd experiments/widgets_consumer && "$FLUTTER" test --no-pub)

echo "=== ALL CHECKS PASSED ==="
