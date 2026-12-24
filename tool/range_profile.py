"""Run fresh native range processes and preserve per-launch timing evidence."""
import argparse
import gzip
import hashlib
import json
import math
import os
from pathlib import Path
import platform
from statistics import median
import subprocess


def summarize(result):
    frames = result["frames"]
    hz = result["display"][3]
    if not frames or hz <= 0:
        raise ValueError("Missing timings or display refresh rate")
    row = {"frames": len(frames), "cycles": result["cycles"]}
    for column, name in enumerate(("build", "raster", "total"), 1):
        samples = sorted(frame[column] for frame in frames)
        for p in (50, 95, 99):
            row[f"{name}P{p}Us"] = samples[math.ceil(len(samples) * p / 100) - 1]
    row["rasterOverBudget"] = sum(f[2] * hz > 1_000_000 for f in frames)
    row["rasterOverFraction"] = row["rasterOverBudget"] / len(frames)
    return row


def export_evidence(directory, destination):
    """Keep framework samples and diagnostic counts without VM service logs."""
    report = json.loads((directory / "summary.json").read_text())
    results = {}
    for trial in report["trials"]:
        name = trial["trial"]
        lines = (directory / f"{name}.log").read_text().splitlines()
        (payload,) = [s.removeprefix("RANGE_RESULT ") for s in lines
                      if s.startswith("RANGE_RESULT ")]
        result = json.loads(payload)
        if (result["status"] != "completed" or result["idleFrames"]
                or name in results or {"trial": name, **summarize(result)} != trial):
            raise ValueError(f"Invalid or mismatched evidence for {name}")
        results[name] = result
        if report["diagnostics"]:
            trial["counts"] = {
                k: v for k, v in result["render"]["counts"].items()
                if k.startswith(("explicit", "track"))
            }
    data = gzip.compress(json.dumps(results, separators=(",", ":")).encode(), mtime=0)
    report["rawSha256"] = hashlib.sha256(data).hexdigest()
    with destination.with_suffix(".json.gz").open("xb") as stream:
        stream.write(data)
    with destination.with_suffix(".json").open("x") as stream:
        stream.write(json.dumps(report, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seconds", type=int, default=30)
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--controls", type=int, choices=(1, 8), default=8)
    parser.add_argument("--modes", nargs="+", choices=("shared", "distinct", "moving"),
                        default=["shared", "distinct", "moving"])
    parser.add_argument("--compare-boundary", action="store_true")
    args = parser.parse_args()
    if args.runs < 1 or not 1 <= args.seconds <= 120:
        parser.error("Use positive runs and 1–120 seconds")
    app = args.executable.resolve(strict=True)
    args.output.mkdir(parents=True, exist_ok=False)
    # The Flutter AOT code is a separate binary from the desktop runner.
    payload = [app, app.parent / "data/app.so",
               app.parent.parent / "Frameworks/App.framework/App"]
    hashes = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
              for p in payload if p.is_file()}
    report = {
        "host": platform.platform(),
        "checkoutAtRun": subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip(),
        "sha256": hashes, "seconds": args.seconds, "controls": args.controls,
        "columns": ["vsyncUs", "buildUs", "rasterUs", "totalUs"], "trials": [],
    }
    groups = {}
    summary = args.output / "summary.json"
    for i in range(args.runs):
        for mode in args.modes:
            order = (i % 2, 1 - i % 2) if args.compare_boundary else (0,)
            for boundary in order:
                key = f"{mode}-b{boundary}"
                trial = f"{len(report['trials'])+1:02d}-{key}"
                env = dict(os.environ, RANGE_COUNT=str(args.controls), RANGE_MODE=mode,
                           RANGE_SECONDS=str(args.seconds), RANGE_BOUNDARY=str(boundary))
                print(trial, flush=True)
                log = args.output / f"{trial}.log"
                with log.open("w") as stream:
                    proc = subprocess.run([str(app)], env=env, stdout=stream,
                                          stderr=subprocess.STDOUT, timeout=args.seconds + 60)
                rows = [line.partition("RANGE_RESULT ")[2]
                        for line in log.read_text().splitlines() if line.startswith("RANGE_RESULT ")]
                if proc.returncode or len(rows) != 1:
                    raise SystemExit(f"Invalid launch, retained {log}")
                data = json.loads(rows[0])
                if (data["status"] != "completed" or data["controls"] != args.controls
                        or data["mode"] != mode or data["boundary"] != bool(boundary)
                        or data["warmupUs"] < 5_000_000 or data["idleFrames"]
                        or data["elapsedUs"] < args.seconds * 1_000_000):
                    raise SystemExit(f"Invalid workload, retained {log}")
                for field in ("display", "diagnostics", "sdk"):
                    if report.setdefault(field, data[field]) != data[field]:
                        raise SystemExit(f"Changed {field}, retained {log}")
                row = summarize(data)
                groups.setdefault(key, []).append(row)
                report["trials"].append({"trial": trial, **row})
                report["medians"] = {
                    name: {k: median(r[k] for r in group) for k in group[0]}
                    for name, group in groups.items()
                }
                summary.write_text(json.dumps(report, indent=2) + "\n")
                print(row, flush=True)
    export_evidence(args.output, args.output / "evidence")


if __name__ == "__main__":
    main()
