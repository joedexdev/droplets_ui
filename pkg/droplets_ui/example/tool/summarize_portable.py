"""Validate rotated profile trials and summarize timings and optional memory data."""
import argparse
import json
from pathlib import Path
from statistics import median


def summarize(run):
    modes = ["independent", "grouped", "captured", "painted"]
    samples = run["samples"]
    if not any(row["mode"] == "independent" for row in samples):
        modes = modes[2:]
    if any(row["mode"] == "paintedLimited" for row in samples):
        modes.append("paintedLimited")
    expected = [(i, mode) for i in range(len(modes))
                for mode in modes[i:] + modes[:i]]
    if [(r["round"], r["mode"]) for r in samples] != expected:
        raise ValueError("Missing, duplicated or out-of-order trial")
    for row in samples:
        elapsed = row["elapsedUs"] / 1e6
        if not 2.95 <= elapsed <= 3.5 or row["frames"] <= 0:
            raise ValueError(f"Invalid measurement window {row}")
        if not 0 <= row.get("overBudget", 0) <= row["frames"]:
            raise ValueError("Invalid over-budget frame count")
        if (row["captures"] > 0) != (row["mode"] == "captured"):
            raise ValueError(f"Unexpected widget capture count {row}")
    metrics = ("buildP95Us", "rasterP95Us", "totalP95Us", "captures")
    for metric in ("overBudget", "pssKiB", "rssKiB"):
        if all(metric in row for row in samples):
            metrics += (metric,)
    summary = {}
    for mode in modes:
        rows = [row for row in samples if row["mode"] == mode]
        summary[mode] = {key: median(row[key] for row in rows) for key in metrics}
        summary[mode]["framesPerSecond"] = round(median(
            row["frames"] * 1e6 / row["elapsedUs"] for row in rows), 3)
    return {"medianOfTrials": summary, **run}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    args = parser.parse_args()
    marker = "PORTABLE_RESULTS "
    results = [line.partition(marker)[2] for line in args.log.read_text().splitlines()
               if marker in line]
    if len(results) != 1:
        parser.error("Expected one complete PORTABLE_RESULTS line")
    print(json.dumps(summarize(json.loads(results[0])), indent=2))
