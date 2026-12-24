#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER="${FLUTTER:-flutter}"
RESULT_DIR="${1:?Usage: verify_linux_gpu.sh <result_dir>}"

mkdir -p "$RESULT_DIR"
RESULT_DIR="$(cd "$RESULT_DIR" && pwd)"
cd "$ROOT/pkg/liquidglass_ui/example"

"$FLUTTER" test integration_test/linux_gpu_suite_test.dart -d linux \
  --reporter expanded \
  --dart-define="LIQUID_REFERENCE_DIR=$ROOT/reference/captures" \
  --dart-define="LIQUID_RESULT_DIR=$RESULT_DIR" \
  --dart-define=LIQUID_CHECKBOX_CAP_NATIVE=true \
  --dart-define=LIQUID_REFERENCE_TRACK_NATIVE=true \
  --dart-define=LIQUID_SLIDE_MEMBRANE_NATIVE=true "${@:2}"
