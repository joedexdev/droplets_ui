"""Read actual instrumented production reports; never rank renderer speed.

Usage: python -B tool/summarize_render_diagnostics.py BATCH NEW_JSON
Optionally compare instrumentation overhead against a completed, same-input
uninstrumented batch with --control BATCH. Different frame delivery and
thermal conditions make this an overhead observation, not a causal estimate.
"""
import argparse
import hashlib
import json
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def require(value, message):
    if not value:
        raise ValueError(message)


def natural(value):
    return type(value) is int and value >= 0


def ratio(a, b):
    return a / b if b else None


def load_batch(root, enabled):
    config = read(root / "run-config.json")
    status = read(root / "batch-status.json")
    index = read(root / "index.json")
    require(status["Status"] == "completed" and status["Trials"] == len(index), "Incomplete batch")
    require(bool(config.get("Diagnostics", False)) == enabled, "Unexpected build instrumentation")
    reports = {}
    for item in index:
        if item["Version"] != "after":
            continue
        require(item["Status"] == "completed" and item["ProcessExit"] == 0, "Failed trial")
        key = (item["Case"], item["Mode"], item["Trial"])
        require(key not in reports, "Duplicate trial")
        path = root / f"{key[0]}-{key[1]}-{key[2]}.json"
        report = read(path)
        require(report["pid"] == item["ProcessId"] and report["status"] == "completed", "Identity mismatch")
        require(report.get("diagnosticsEnabled", False) is enabled, "Wrong diagnostic state")
        require(report["elapsedUs"] >= config["Seconds"] * 1_000_000, "Short trial")
        require(report["preflight"]["passed"], "Failed preflight")
        reports[key] = (report, path)
    require(reports, "No completed current trials")
    return config, reports


def summarize(report):
    d = report["diagnostics"]
    require(d["enabled"] is True and d["schema"] == 1, "Diagnostic schema mismatch")
    counts = d["counts"]
    require(all(natural(v) for v in counts.values()), "Invalid counter")
    freq = d["clockTicksPerSecond"]
    require(natural(freq) and freq > 0, "Invalid timer frequency")
    timers = {}
    for name, t in d["wallTimers"].items():
        n, total, maximum, cross = (t[k] for k in ("samples", "totalTicks", "maxTicks", "crossWindowCompletions"))
        require(all(natural(v) for v in (n, total, maximum, cross)), "Invalid timer")
        require(maximum <= total <= n * maximum, "Inconsistent timer totals")
        timers[name] = {"samples": n, "totalUs": total * 1e6 / freq,
                        "maxUs": maximum * 1e6 / freq,
                        "meanUs": ratio(total * 1e6 / freq, n),
                        "crossWindowCompletions": cross}
    c = counts
    def synchronous(timer, counter):
        require(timers[timer]["samples"] == c[counter] and
                timers[timer]["crossWindowCompletions"] == 0,
                f"Mismatched synchronous timer/counter: {timer}")
    for timer, counter in [("liveResolveWall", "liveResolve"),
                           ("liveTransformWall", "liveTransformCalls"),
                           ("liveBindAndFilterWall", "liveFilterCreated"),
                           ("sceneRegionWall", "sceneRegionResolve"),
                           ("sceneBindWall", "sceneBindingMiss"),
                           ("explicitBindWall", "explicitBind")]:
        synchronous(timer, counter)
    require(c["liveResolve"] == c["liveRootRejected"] + c["liveBindingHit"] + c["liveBindingMiss"], "Live resolve accounting")
    require(c["liveResolve"] == c["liveBackdropPush"] + c["liveBackdropSkip"], "Live submission accounting")
    require(c["liveBindingMiss"] == c["liveShaderCreated"] == c["liveFilterCreated"], "Live allocation accounting")
    require(c["scenePaint"] == c["sceneOpticalDraw"] + c["sceneTintDraw"], "Scene paint accounting")
    require(c["sceneOpticalDraw"] == c["sceneBindingHit"] + c["sceneBindingMiss"], "Scene binding accounting")
    require(c["captureAttempt"] == c["captureStarted"] + c["captureIneligible"], "Capture attempt accounting")
    require(c["capturePublishedWhileDirty"] <= c["capturePublished"], "Invalid dirty publication count")
    # A capture can start before this window or finish after it. Timer epoch
    # accounting deliberately distinguishes these from same-window spans.
    lifecycle = timers["captureLifecycleWall"]
    require(lifecycle["samples"] <= c["captureStarted"], "Unexpected lifecycle span")
    require(c["capturePublished"] <= c["captureStarted"] + lifecycle["crossWindowCompletions"], "Unaccounted publication")
    elapsed = report["elapsedUs"]
    phases = len(report["cycles"])
    return {"counts": counts, "wallTimers": timers,
            "committedPhases": phases, "elapsedUs": elapsed,
            "observations": {
                "transformsPerResolve": ratio(c["liveTransformCalls"], c["liveResolve"]),
                "boundarySearchVisitsPerResolve": ratio(c["liveAncestorVisits"], c["liveResolve"]),
                "filterAllocationsPerResolve": ratio(c["liveFilterCreated"], c["liveResolve"]),
                "bindingHitFraction": ratio(c["liveBindingHit"], c["liveBindingHit"] + c["liveBindingMiss"]),
                "transformShareOfResolveWall": ratio(timers["liveTransformWall"]["totalUs"], timers["liveResolveWall"]["totalUs"]),
                "bindShareOfResolveWall": ratio(timers["liveBindAndFilterWall"]["totalUs"], timers["liveResolveWall"]["totalUs"]),
                "scenePaintsPerCommittedPhase": ratio(c["scenePaint"], phases),
                "sceneBindingHitFraction": ratio(c["sceneBindingHit"], c["sceneOpticalDraw"]),
                "capturesPublishedPerSecond": c["capturePublished"] * 1e6 / elapsed,
                "capturePublishedPixelsPerSecond": c["capturePublishedPixels"] * 1e6 / elapsed,
            }}


def pixels(path, phase):
    suffix = "preflight" if phase == 30 else f"phase-{phase}"
    return hashlib.sha256(Path(f"{path}.{suffix}.rgba").read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--control", type=Path)
    args = parser.parse_args()
    require(not args.output.exists(), "Never replace historical evidence")
    config, reports = load_batch(args.batch, True)
    controls = None
    if args.control:
        control_config, controls = load_batch(args.control, False)
        require(read(args.batch / "input-hashes.json") == read(args.control / "input-hashes.json"), "Control source identities differ")
        require(all(config[k] == control_config[k] for k in ("Quality", "Seconds", "Warmup")), "Control duration or quality differs")
    result = []
    for key, (report, path) in reports.items():
        trial = {"case": key[0], "mode": key[1], "trial": key[2], **summarize(report)}
        if controls is not None and key in controls:
            control, control_path = controls[key]
            require(all(report[k] == control[k] for k in ("case", "mode", "quality", "display", "scene", "material")), "Control configuration differs")
            phases = [p["phase"] for p in report["preflightPhases"]]
            require(phases == [p["phase"] for p in control["preflightPhases"]], "Control phases differ")
            trial["instrumentationObservation"] = {
                "exactSampledPixels": all(pixels(path, p) == pixels(control_path, p) for p in phases),
                "controlRasterP95Us": control["summary"]["rasterUs"]["p95"],
                "instrumentedRasterP95Us": report["summary"]["rasterUs"]["p95"],
                "controlBuildP95Us": control["summary"]["buildUs"]["p95"],
                "instrumentedBuildP95Us": report["summary"]["buildUs"]["p95"],
                "controlPhasesPerSecond": control["summary"]["committedPhasesPerSecond"],
                "instrumentedPhasesPerSecond": report["summary"]["committedPhasesPerSecond"],
            }
        elif controls is not None:
            trial["instrumentationObservation"] = {"available": False, "reason": "No matching control workload/trial"}
        result.append(trial)
    args.output.write_text(json.dumps({"rankingEligible": False, "trials": result,
        "notes": ["Actual isolate-local events and monotonic wall time; nested timers overlap.",
                  "No GPU-time, memory-allocation or presentation measurement.",
                  "Instrumented comparisons are overhead observations, never renderer rankings."]}, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
