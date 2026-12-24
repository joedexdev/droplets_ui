"""Summarize host observations without confusing them with GPU execution time.

Samples are relative to owned process launch, not the internal Flutter
measurement interval. Never present these as a matched thermal experiment.
"""

import argparse
import json
import math
import re
import statistics
from datetime import datetime
from pathlib import Path


METRICS = {
    "cpuPercent": r"\processor(_total)\% processor time",
    "availableMiB": r"\memory\available mbytes",
    "committedBytes": r"\memory\committed bytes",
    "commitLimitBytes": r"\memory\commit limit",
    "pagesInputPerSecond": r"\memory\pages input/sec",
    "pagesOutputPerSecond": r"\memory\pages output/sec",
    "pagefileUsagePercent": r"\paging file(_total)\% usage",
}
GPU = re.compile(r"\\gpu engine\(pid_(\d+)_(.+)_engtype_(.+)\)\\utilization percentage$")


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def stats(values):
    return {"count": len(values), "min": min(values), "median": statistics.median(values),
            "max": max(values)} if values else {"count": 0, "min": None, "median": None, "max": None}


def valid(counter):
    value = counter["Value"]
    # PDH_CSTATUS_VALID_DATA / PDH_CSTATUS_NEW_DATA.
    return counter["Status"] in (0, 1) and isinstance(value, (int, float)) and math.isfinite(value)


def sample_values(sample, pid):
    values = {}
    engines = {"owned": {}, "other": {}}
    for counter in sample["Counters"]:
        if not valid(counter):
            continue
        path = counter["Path"].lower()
        for name, suffix in METRICS.items():
            if path.endswith(suffix):
                values[name] = counter["Value"]
        match = GPU.search(path)
        if match:
            process, engine, engine_type = match.groups()
            group = "owned" if int(process) == pid else "other"
            # Preserve physical engine identity, grouping only instances on
            # that same engine. Never sum percentages across distinct engines.
            key = (engine, engine_type)
            engines[group][key] = engines[group].get(key, 0) + counter["Value"]
    for group, entries in engines.items():
        if entries:
            values[f"{group}BusiestSampledEnginePercent"] = max(entries.values())
    return values


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.output.exists():
        raise ValueError("Refusing to overwrite a prior resource summary")
    config = read(args.batch / "run-config.json")
    status = read(args.batch / "batch-status.json")
    if not config.get("ObserveResources"):
        raise ValueError("Not a resource observation batch")
    entries = read(args.batch / "index.json")
    if isinstance(entries, dict):
        entries = [entries]
    trials = []
    for entry in entries:
        suffix = "-before" if entry["Version"] == "before" else ""
        name = f'{entry["Case"]}-{entry["Mode"]}-{entry["Trial"]}{suffix}.json'
        path = args.batch / f"{name}.resources.json"
        if not path.exists():
            trials.append({"report": name, "status": entry["Status"], "observationsUnavailable": True})
            continue
        samples = read(path)
        if isinstance(samples, dict):
            samples = [samples]
        prelaunch, observed, duration, errors = {}, {}, [], []
        for sample in samples:
            elapsed = sample["ElapsedSeconds"]
            seconds = (datetime.fromisoformat(sample["CompletedUtc"].replace("Z", "+00:00")) -
                       datetime.fromisoformat(sample["Utc"].replace("Z", "+00:00"))).total_seconds()
            duration.append(seconds)
            errors.extend(sample["Errors"])
            values = sample_values(sample, entry["ProcessId"])
            target = prelaunch if elapsed < 0 else observed
            for metric, value in values.items():
                target.setdefault(metric, []).append(value)
        trials.append({"report": name, "case": entry["Case"], "mode": entry["Mode"],
                       "version": entry["Version"], "trial": entry["Trial"], "status": entry["Status"],
                       "sampleCount": len(samples), "sampleDurationSeconds": stats(duration),
                       "prelaunch": {k: stats(v) for k, v in prelaunch.items()},
                       "processLifetime": {k: stats(v) for k, v in observed.items()},
                       "errors": sorted(set(errors))})
    result = {"batchStatus": status, "rankingEligible": False, "trials": trials,
              "notes": ["Process lifetime includes preflight, warmup, measurement and drain; no exact measurement alignment.",
                        "Sample collection itself adds unquantified workload.",
                        "Pages input/sec includes file-backed hard faults, not solely pagefile reads.",
                        "GPU counters are per sampled engine; busiest engine is not GPU execution time or an overall GPU percentage.",
                        "Missing or invalid samples are unavailable, not zero; no thermal causality claim."]}
    args.output.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
