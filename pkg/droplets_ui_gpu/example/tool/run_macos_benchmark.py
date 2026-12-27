"""Run the fixed-quality GPU comparison against an already built Profile app."""

import argparse
import hashlib
import json
import plistlib
import shutil
import statistics
import subprocess
import tempfile
from pathlib import Path

TOOL = Path(__file__).resolve().parent
BUNDLE = TOOL.parents[1] / "shaders/production.shaderbundle"
MODES = ("explicit", "gpu", "atlas")
CASES = ("multi", "direct", "pipelined", "zeroCopy", "retained", "stationary")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def remove_saved_state(bundle_id, container):
    for state_dir in (
        Path.home() / "Library/Saved Application State",
        container / "Data/Library/Saved Application State",
    ):
        if not state_dir.is_dir():
            continue
        for marker in state_dir.glob(f"*{bundle_id}*.savedState"):
            if marker.is_symlink() or not marker.is_dir():
                marker.unlink(missing_ok=True)
            else:
                shutil.rmtree(marker)


def configure_restoration(bundle_id, container):
    domains = (
        bundle_id,
        str(container / "Data/Library/Preferences" / bundle_id),
    )
    for domain in domains:
        for key, value in (
            ("ApplePersistenceIgnoreState", "YES"),
            ("NSQuitAlwaysKeepsWindows", "NO"),
        ):
            subprocess.run(
                ["defaults", "write", domain, key, "-bool", value],
                check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )


def prepare_launch(bundle_id, container):
    remove_saved_state(bundle_id, container)
    configure_restoration(bundle_id, container)


def measure(executable, output, case, mode, trial, args, bundle_id, container):
    path = output / f"{case}-{mode}-{trial}.json"
    print(f"Measuring {path.stem}", flush=True)
    command = [
        str(executable), f"--bench-case={case}", f"--bench-mode={mode}",
        "--bench-quality=reference", f"--bench-warmup={args.warmup}",
        f"--bench-seconds={args.seconds}", f"--bench-output={path}",
    ]
    prepare_launch(bundle_id, container)
    try:
        with path.with_suffix(".log").open("w") as log:
            subprocess.run(command, check=True, stdout=log, stderr=subprocess.STDOUT,
                           timeout=args.seconds + args.warmup + 60)
    finally:
        remove_saved_state(bundle_id, container)
    data = json.loads(path.read_text())
    if (data.get("status") != "completed" or not data["frameTimings"]
            or not data["cycles"] or data["entrypointArgs"] != command[1:]
            or not 0 <= data["elapsedUs"] - args.seconds * 1_000_000 < 1_000_000
            or data["summary"]["cycleUs"]["max"] >= 1_000_000):
        raise RuntimeError(f"Incomplete or interrupted measurement in {path}")
    return path, data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--seconds", type=int, default=30)
    parser.add_argument("--warmup", type=int, default=5)
    parser.add_argument("--trials", type=int, default=3)
    parser.add_argument("--cases", nargs="+", choices=CASES, default=CASES)
    args = parser.parse_args()
    if min(args.seconds, args.trials) < 1 or args.warmup < 0:
        parser.error("Seconds and trials must be positive and warmup nonnegative")
    contents = args.app.resolve() / "Contents"
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    executable = contents / "MacOS" / info["CFBundleExecutable"]
    framework = contents / "Frameworks/App.framework"
    assets = framework / "Resources/flutter_assets/packages/droplets_ui_gpu"
    if digest(assets / "shaders/production.shaderbundle") != digest(BUNDLE):
        raise RuntimeError("Rebuild the app with the current shader bundle")
    bundle_id = info["CFBundleIdentifier"]
    container = Path.home() / "Library/Containers" / bundle_id
    output = Path(tempfile.mkdtemp(prefix="liquid-atlas-", dir=container / "Data/tmp"))
    print(f"Output directory {output}", flush=True)
    summary = {
        "artifactSha256": {"executable": digest(executable), "AOT": digest(framework / "App"),
                           "nativeShaderBundle": digest(BUNDLE)},
        "measurementSeconds": args.seconds, "warmupSeconds": args.warmup,
        "trials": args.trials, "quality": "reference",
        "metrics": "Median of process p95 in microseconds and median committed phases/s. "
                   "GPU stage is app wall time including import, render or reuse, and export.",
        "cases": {}, "preflights": {},
    }
    for case in args.cases:
        rows = {mode: [] for mode in MODES}
        checks = {"gpu": [], "atlas": []}
        baseline, data = measure(executable, output, case, "baseline", 1, args,
                                 bundle_id, container)
        summary["display"] = data["display"]
        for index in range(args.trials):
            paths = {}
            offset = index % len(MODES)
            for mode in MODES[offset:] + MODES[:offset]:
                paths[mode], data = measure(executable, output, case, mode, index + 1,
                                            args, bundle_id, container)
                rows[mode].append(data)
            for mode in checks:
                gate = output / f"{case}-{mode}-{index + 1}-gate.json"
                with gate.open("w") as log:
                    subprocess.run(["dart", TOOL / "compare_production_benchmark.dart",
                                    baseline, paths["explicit"], paths[mode]], check=True, stdout=log)
                checks[mode].extend(json.loads(gate.read_text())["phases"])
        for mode, phases in checks.items():
            summary["preflights"][f"{case}-{mode}"] = {
                key: max(p[key] for p in phases) for key in ("rgbMae", "rgbP95", "alphaMax")
            }
        result = summary["cases"][case] = {}
        for mode, reports in rows.items():
            result[mode] = {
                key: statistics.median(r["summary"][key]["p95"] for r in reports)
                for key in ("gpuRenderUs", "rasterUs", "buildUs", "cycleUs", "captureUs", "rssBytes")
            }
            result[mode]["phasesPerSecond"] = statistics.median(
                r["summary"]["committedPhasesPerSecond"] for r in reports)
            result[mode]["committed"] = [len(r["cycles"]) for r in reports]
        (output / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
        print(case, result, flush=True)

    if "multi" in args.cases:
        for case in ("direct", "pipelined", "zeroCopy"):
            if case not in args.cases:
                continue
            for mode in ("baseline", *MODES):
                for trial in range(1, (1 if mode == "baseline" else args.trials) + 1):
                    suffix = f"{mode}-{trial}"
                    gate = output / f"{case}-{suffix}-source-gate.json"
                    with gate.open("w") as log:
                        subprocess.run(["dart", TOOL / "compare_source_strategies.dart",
                                        output / f"multi-{suffix}.json", output / f"{case}-{suffix}.json"],
                                       check=True, stdout=log)
                    print(f"Matched multi and {case} pixels for {suffix}", flush=True)


if __name__ == "__main__":
    main()
