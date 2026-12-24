"""Summarize frozen-binary pairs; refuse rankings without pixel acceptance.

Run: python tool/compare_paired_benchmark.py <batch directory> <new json>
Only reads the reports and captures retained by run_production_benchmark.ps1.
Reference-quality pairs must be pixel-identical for an unqualified ranking.
"""
import argparse
import hashlib
import json
import math
import statistics
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def require(condition, message):
    if not condition:
        raise ValueError(message)


def pixel_diff(a, b, width, height):
    require(len(a) == len(b) == width * height * 4, "Wrong RGBA length")
    histogram = [0] * 256
    changed = 0
    alpha_max = 0
    for i in range(0, len(a), 4):
        rgb = [abs(a[i + c] - b[i + c]) for c in range(3)]
        changed += any(rgb)
        alpha_max = max(alpha_max, abs(a[i + 3] - b[i + 3]))
        for delta in rgb:
            histogram[delta] += 1
    n = width * height * 3
    cumulative = 0
    p95 = 0
    for p95, count in enumerate(histogram):
        cumulative += count
        if cumulative >= math.ceil(n * .95):
            break
    return {"fullFrameRgbMae": sum(i * n for i, n in enumerate(histogram)) / n,
            "fullFrameRgbP95": p95, "changedRgbPixels": changed,
            "maxAlphaError": alpha_max, "exact": a == b}


METRICS = {
    "committedPhasesPerSecond": ("committedPhasesPerSecond",),
    "rasterP50Us": ("rasterUs", "p50"),
    "rasterP95Us": ("rasterUs", "p95"),
    "rasterP99Us": ("rasterUs", "p99"),
    "buildP95Us": ("buildUs", "p95"),
    "totalP95Us": ("totalUs", "p95"),
    "captureP50Us": ("captureUs", "p50"),
    "composeP95Us": ("compositionUiUs", "p95"),
    "cycleP95Us": ("cycleUs", "p95"),
    "peakSampledRssBytes": ("rssBytes", "max"),
}


def metric(report, path):
    value = report["summary"]
    for name in path:
        value = value[name]
    require(isinstance(value, (float, int)) and math.isfinite(value), "Invalid metric")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    batch = args.batch
    require(not args.output.exists(), "Do not replace a previous summary")
    config = read(batch / "run-config.json")
    status = read(batch / "batch-status.json")
    entries = read(batch / "index.json")
    recorded_pairs = read(batch / "paired-preflights.json")
    require(status["Status"] == "completed" and status["Trials"] == len(entries), "Incomplete batch")
    require(config.get("BeforeDirectory"), "Not a paired frozen-binary batch")
    require(not config.get("Diagnostics", False), "Instrumented runs are diagnostic only")
    indexed = {}
    for entry in entries:
        key = (entry["Case"], entry["Mode"], entry["Trial"], entry["Version"])
        require(key not in indexed, "Duplicate trial")
        require(entry["Status"] == "completed" and entry["ProcessExit"] == 0, "Unaccepted trial")
        indexed[key] = entry
    groups = {}
    for case, mode, trial, version in indexed:
        if version != "after":
            continue
        key = (case, mode, trial)
        reports = {}
        paths = {}
        for v in ("before", "after"):
            entry = indexed[(*key, v)]
            suffix = "-before" if v == "before" else ""
            path = batch / f"{case}-{mode}-{trial}{suffix}.json"
            report = read(path)
            require(report["pid"] == entry["ProcessId"] and report["status"] == "completed", "Report identity mismatch")
            require(report["elapsedUs"] >= config["Seconds"] * 1000000, "Short trial")
            require(report["measurementSeconds"] == config["Seconds"] and report["warmupSeconds"] == config["Warmup"], "Duration mismatch")
            reports[v], paths[v] = report, path
        before, after = reports["before"], reports["after"]
        require(not before.get("diagnosticsEnabled", False) and not after.get("diagnosticsEnabled", False),
                "Instrumented runs are diagnostic only")
        require(all(before[k] == after[k] for k in ("case", "mode", "quality", "display", "scene", "material")), "Unmatched configuration")
        require(before["quality"] != "auto", "Adaptive trials are diagnostic only")
        phases = [p["phase"] for p in after["preflightPhases"]]
        require(phases == [p["phase"] for p in before["preflightPhases"]], "Mismatched phases")
        recorded = [p for p in recorded_pairs if (p["Case"], p["Mode"], p["Trial"]) == key]
        require(len(recorded) == 1 and recorded[0]["MatchedConfiguration"], "Unmatched recorded pair")
        phase_metrics = []
        for old, new in zip(before["preflightPhases"], after["preflightPhases"]):
            phase = new["phase"]
            require(old["passed"] and new["passed"] and old["width"] == new["width"] and old["height"] == new["height"], "Invalid preflight")
            suffix = "preflight" if phase == 30 else f"phase-{phase}"
            data = {v: Path(f"{path}.{suffix}.rgba").read_bytes() for v, path in paths.items()}
            hashes = {v: hashlib.sha256(raw).hexdigest().upper() for v, raw in data.items()}
            custody = [p for p in recorded[0]["Phases"] if p["Phase"] == phase]
            require(len(custody) == 1 and custody[0]["Before"] == hashes["before"] and custody[0]["After"] == hashes["after"], "Preflight hash mismatch")
            phase_metrics.append({"phase": phase, **pixel_diff(data["before"], data["after"], new["width"], new["height"])})
        exact = all(p["exact"] for p in phase_metrics)
        require(exact == recorded[0]["ExactPixelGate"], "Exact gate mismatch")
        group = groups.setdefault((case, mode), [])
        group.append({"trial": trial, "exactPixelGate": exact, "phases": phase_metrics,
                      "metrics": {name: {v: metric(report, path) for v, report in reports.items()} for name, path in METRICS.items()}})
    require(len(indexed) == 2 * sum(len(g) for g in groups.values()), "Unpaired entries")
    result = []
    for (case, mode), trials in groups.items():
        require(len(trials) == config["Repetitions"], "Missing repetitions")
        exact = all(t["exactPixelGate"] for t in trials)
        sustained = len(trials) >= 3 and config["Seconds"] >= 30 and config["Warmup"] >= 5
        summary = {}
        for name in METRICS:
            b = statistics.median(t["metrics"][name]["before"] for t in trials)
            a = statistics.median(t["metrics"][name]["after"] for t in trials)
            summary[name] = {"beforeMedian": b, "afterMedian": a,
                             "medianChangePercent": (a / b - 1) * 100 if b else None}
        result.append({"case": case, "mode": mode, "sustainedProtocol": sustained,
                       "exactPixelGate": exact, "rankingEligible": sustained and exact and not config.get("ObserveResources", False),
                       "summary": summary, "trials": sorted(trials, key=lambda t: t["trial"])})
    output = {"config": config, "groups": result,
              "notes": ["Full-frame differences are diagnostics, not interior optical acceptance.",
                        "Ranking eligible only for exact sampled pixels and sustained pairs without host counter sampling; no continuous freshness proof.",
                        "Host counter sampling is observational until its overhead is bounded; missing counters are not zero.",
                        "Raster wall time is not GPU time; committed phases are not presentation FPS; RSS is process memory."]}
    args.output.write_text(json.dumps(output, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
