#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FLUTTER="${FLUTTER:-flutter}"
OUT_DIR="${1:?Usage: run_linux_benchmarks.sh <out_dir>}"
SECONDS_PER_TRIAL="${2:-6}"
WARMUP_SECONDS="${3:-2}"

mkdir -p "$OUT_DIR"

echo "=== Building Linux AOT profile benchmark ==="
(cd "$ROOT/pkg/liquidglass_ui/example" && "$FLUTTER" build linux --profile --target lib/production_benchmark.dart)

BIN="$ROOT/pkg/liquidglass_ui/example/build/linux/x64/profile/bundle/liquidglass_ui_example"

for spec in \
  "scene multi reference scene_multi_ref" \
  "scene multi efficient scene_multi_eff" \
  "explicit large reference explicit_large_ref" \
  "live multi reference live_multi_ref"
do
  read -r mode case_name quality tag <<<"$spec"
  echo "=== Running $tag ($mode/$case_name/$quality) ==="
  "$BIN" \
    --bench-mode="$mode" \
    --bench-case="$case_name" \
    --bench-quality="$quality" \
    --bench-seconds="$SECONDS_PER_TRIAL" \
    --bench-warmup="$WARMUP_SECONDS" \
    --bench-output="$OUT_DIR/bench_${tag}.json"
done

python3 -B - "$OUT_DIR" <<'PY'
import glob, json, sys
out = sys.argv[1]
print("\n=== BENCHMARK SUMMARY ===")
print(f"{'Trial':<22} {'Build p50/p95 (µs)':<22} {'Raster p50/p95/max (µs)':<28} {'Total p50/p95 (µs)':<22} {'Peak RSS (MB)':<14}")
for path in sorted(glob.glob(f"{out}/bench_*.json")):
    d = json.load(open(path))
    s = d['summary']
    name = path.split('/')[-1].replace('bench_', '').replace('.json', '')
    b = s['buildUs']; r = s['rasterUs']; t = s['totalUs']; rss = s['rssBytes']['max'] / 1e6
    print(f"{name:<22} {b['p50']:>6}/{b['p95']:<14} {r['p50']:>6}/{r['p95']:<6}/{r['max']:<12} {t['p50']:>6}/{t['p95']:<14} {rss:>6.1f}")
PY
