"""Validate a frozen adaptive workload batch; summarize policy behavior only.

Usage: python tool/compare_adaptive_workload.py BATCH NEW_SUMMARY.json
No external dependencies. No equal-optical-quality performance ranking.
"""

import argparse
import hashlib
import json
import math
import ntpath
import statistics
import struct
import sys
import zlib
from collections import Counter
from datetime import datetime
from pathlib import Path


STAGES = ("pressure", "recovery")
TIERS = ("efficient", "balanced", "high")
CAPTURES = ("fixed-before", "initial", "pressure", "recovery", "fixed-after")
SOURCE = "one retained explicit image; independent overlaps; no captures in timed stages"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, f"Duplicate JSON key: {key} in {path}")
            result[key] = value
        return result

    def nonfinite(value):
        raise ValueError(f"Nonfinite JSON number {value} in {path}")

    return json.loads(path.read_text(encoding="utf-8-sig"),
                      object_pairs_hook=unique, parse_constant=nonfinite)


def integer(value, name, minimum=0):
    require(type(value) is int and value >= minimum, f"Invalid {name}: {value}")
    return value


def positive(value, name):
    require(type(value) in (int, float) and math.isfinite(value) and value > 0,
            f"Invalid {name}: {value}")
    return value


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def verify_manifest(root, manifest, expected):
    require(isinstance(manifest, list), "Manifest must be an array")
    observed = set()
    for record in manifest:
        name = record["Path"]
        require(isinstance(name, str) and name in expected and name not in observed,
                f"Unexpected/duplicate artifact: {name}")
        observed.add(name)
        path = root / name
        require(path.is_file() and not path.is_symlink(), f"Missing file: {path}")
        require(path.stat().st_size == integer(record["Bytes"], "file size"),
                f"Size mismatch: {path}")
        require(sha256(path) == record["SHA256"], f"Hash mismatch: {path}")
    require(observed == expected, f"Incomplete manifest in {root}")


def winpath(path):
    require(isinstance(path, str) and ntpath.isabs(path), "Expected absolute Windows path")
    return ntpath.normcase(ntpath.normpath(path))


def stats(values):
    ordered = sorted(values)
    require(ordered, "Empty timing sample set")
    n = len(ordered)
    return {"count": n, **{f"p{q}": ordered[(n * q + 99) // 100 - 1]
                            for q in (50, 95, 99)}, "max": ordered[-1]}


def png_pixels(path, expected_width, expected_height):
    """Decode ordinary Flutter 8-bit RGB/RGBA PNGs without optional libraries.

    Verify chunk CRCs, dimensions, noninterlaced format, filters and complete
    image data. Return canonical RGBA bytes, so encoding metadata cannot make
    equal pixel witnesses appear different.
    """
    data = path.read_bytes()
    require(data[:8] == b"\x89PNG\r\n\x1a\n", f"Invalid PNG signature: {path}")
    offset = 8
    header = None
    chunks = []
    ended = False
    while offset < len(data):
        require(offset + 12 <= len(data), f"Truncated PNG: {path}")
        length, kind = struct.unpack_from(">I4s", data, offset)
        end = offset + 12 + length
        require(end <= len(data), f"Truncated PNG chunk: {path}")
        body = data[offset + 8:end - 4]
        crc, = struct.unpack_from(">I", data, end - 4)
        require(zlib.crc32(kind + body) == crc, f"PNG CRC mismatch: {path}")
        if kind == b"IHDR":
            require(header is None and offset == 8 and length == 13,
                    f"Invalid PNG header: {path}")
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            require(header is not None, f"PNG data before header: {path}")
            chunks.append(body)
        elif kind == b"IEND":
            require(length == 0 and end == len(data), f"Invalid PNG end: {path}")
            ended = True
            break
        offset = end
    require(ended and header is not None and chunks, f"Incomplete PNG: {path}")
    width, height, depth, color, compression, filtering, interlace = header
    require((width, height) == (expected_width, expected_height),
            f"Unexpected PNG dimensions {width}x{height}: {path}")
    require(depth == 8 and color in (2, 6) and (compression, filtering, interlace) == (0, 0, 0),
            f"Unsupported PNG format: {path}")
    channels = 3 if color == 2 else 4
    stride = width * channels
    size = (stride + 1) * height
    decoder = zlib.decompressobj()
    raw = decoder.decompress(b"".join(chunks), size + 1)
    require(len(raw) == size and decoder.eof and not decoder.unused_data
            and not decoder.unconsumed_tail, f"Wrong PNG data size: {path}")
    pixels = bytearray(width * height * 4)
    prior = bytearray(stride)
    for y in range(height):
        start = y * (stride + 1)
        mode = raw[start]
        require(mode <= 4, f"Invalid PNG filter: {path}")
        row = bytearray(raw[start + 1:start + 1 + stride])
        if mode:
            for x in range(stride):
                a = row[x - channels] if x >= channels else 0
                b = prior[x]
                c = prior[x - channels] if x >= channels else 0
                if mode == 1:
                    pred = a
                elif mode == 2:
                    pred = b
                elif mode == 3:
                    pred = (a + b) // 2
                else:
                    p = a + b - c
                    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                    pred = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
                row[x] = (row[x] + pred) & 255
        dest = y * width * 4
        if channels == 4:
            pixels[dest:dest + width * 4] = row
        else:
            pixels[dest:dest + width * 4:4] = row[0::3]
            pixels[dest + 1:dest + width * 4:4] = row[1::3]
            pixels[dest + 2:dest + width * 4:4] = row[2::3]
            pixels[dest + 3:dest + width * 4:4] = b"\xff" * width
        prior = row
    return pixels


def validate_trial(batch, entry, config, report):
    quality = entry["Quality"]
    seconds = config["SecondsPerStage"]
    require(report["schema"] == 1 and report["profile"] is True
            and report["status"] == "completed", "Not a completed Profile report")
    require(report["quality"] == quality and report["secondsPerStage"] == seconds
            and report["pid"] == integer(entry["ProcessId"], "pid", 1)
            and winpath(report["executable"]) == winpath(config["Executable"]),
            "Report identity mismatch")
    require(report["sourcePolicy"] == SOURCE, "Different workload source policy")
    display = report["display"]
    dpr = positive(display["dpr"], "DPR")
    require(positive(display["physicalWidth"], "physical width") / dpr >= 640
            and positive(display["physicalHeight"], "physical height") / dpr >= 360,
            "Window too small")
    refresh = display["refreshHz"]
    budget = 16667 if refresh is None else math.floor(1000000 / positive(refresh, "refresh") + .5)
    policy = report["policy"]
    require(policy == {"frameBudgetUs": budget, "windowSize": 30,
                       "downWindows": 2, "upWindows": 4,
                       "source": "actual Flutter FrameTiming callbacks"},
            "Unexpected adaptive policy")

    cycles, frames, transitions = (report[k] for k in ("cycles", "frameTimings", "transitions"))
    require(all(isinstance(x, list) for x in (cycles, frames, transitions)), "Invalid sample arrays")
    stage_order = {"warmup": 0, "pressure": 1, "recovery": 2}
    for samples, key in ((cycles, "stage"), (frames, "callbackStage")):
        require(all(s[key] in STAGES for s in samples), "Unexpected measured stage")
        require([stage_order[s[key]] for s in samples] ==
                sorted(stage_order[s[key]] for s in samples), "Out-of-order stages")

    last_tier, last_time, last_stage, last_phase = "high", -1, 0, -1
    for t in transitions:
        stage = stage_order[t["stage"]]
        elapsed = integer(t["elapsedUs"], "transition elapsed")
        phase = integer(t["phase"], "transition phase")
        tier = t["quality"]
        require(tier in TIERS and abs(TIERS.index(tier) - TIERS.index(last_tier)) == 1,
                "Policy transition must move one tier")
        require(elapsed >= last_time and stage >= last_stage
                and (stage > last_stage or phase >= last_phase), "Out-of-order transition")
        last_tier, last_time, last_stage, last_phase = tier, elapsed, stage, phase
    if quality == "high":
        require(not transitions, "Fixed high must not observe adaptive transitions")

    metrics = {}
    gates = []
    for stage in STAGES:
        sc = [c for c in cycles if c["stage"] == stage]
        sf = [f for f in frames if f["callbackStage"] == stage]
        require(len(sc) >= 30 and len(sf) >= 30, f"Insufficient real samples in {stage}")
        preceding = [t for t in transitions if stage_order[t["stage"]] < stage_order[stage]]
        entry_tier = preceding[-1]["quality"] if preceding else "high"
        stage_transitions = [t for t in transitions if t["stage"] == stage]
        require(all(t["phase"] <= len(sc) for t in stage_transitions),
                f"Transition references nonexistent phase in {stage}")
        observed_tiers = {entry_tier, *(t["quality"] for t in stage_transitions)}
        transition_index = 0
        tier = entry_tier
        elapsed = 0
        rss = []
        for i, c in enumerate(sc, 1):
            require(integer(c["phase"], "phase", 1) == i, "Missing committed cycle")
            now = integer(c["elapsedUs"], "cycle elapsed", 1)
            cycle = integer(c["cycleUs"], "cycle duration", 1)
            require(now > elapsed and cycle <= now - elapsed + 1, "Invalid cycle clock")
            elapsed = now
            # A callback during the same phase can arrive before or after
            # recording this cycle. Earlier phases must already have applied.
            while (transition_index < len(stage_transitions) and
                   stage_transitions[transition_index]["phase"] < i):
                tier = stage_transitions[transition_index]["quality"]
                transition_index += 1
            possible = {tier}
            j = transition_index
            while j < len(stage_transitions) and stage_transitions[j]["phase"] == i:
                possible.add(stage_transitions[j]["quality"])
                j += 1
            require(c["quality"] in possible, "Cycle tier contradicts transition log")
            if i % 30 == 0:
                rss.append(integer(c["rssBytes"], "RSS", 1))
            else:
                require("rssBytes" not in c, "Unexpected RSS sample cadence")
        require(elapsed >= seconds * 1000000, f"Short measured stage {stage}")
        require(sc[-2]["elapsedUs"] < seconds * 1000000,
                f"Stage {stage} continues past stop boundary")
        previous_vsync = -1
        for f in sf:
            vsync = integer(f["vsyncUs"], "vsync timestamp")
            require(vsync >= previous_vsync, "Out-of-order engine frame timestamps")
            previous_vsync = vsync
            build, raster, total = (integer(f[k], k) for k in ("buildUs", "rasterUs", "totalUs"))
            require(total >= max(build, raster) and total > 0, "Invalid engine frame duration")
            require(f["callbackQuality"] in observed_tiers, "Callback tier not observed in stage")
        expected = {
            "committedCycles": len(sc),
            "rasterUs": stats([f["rasterUs"] for f in sf]),
            "buildUs": stats([f["buildUs"] for f in sf]),
            "cycleUs": stats([c["cycleUs"] for c in sc]),
        }
        require(report["summary"][stage] == expected, f"Raw/summary mismatch: {stage}")
        counts = Counter(c["quality"] for c in sc)
        metrics[stage] = {
            **expected,
            "totalUs": stats([f["totalUs"] for f in sf]),
            "lastElapsedUs": elapsed,
            "committedCyclesPerSecond": len(sc) * 1000000 / elapsed,
            "cycleObservedTierCounts": dict(counts),
            "callbackObservedTierCounts": dict(Counter(f["callbackQuality"] for f in sf)),
            "firstCycleTier": sc[0]["quality"],
            "lastCycleTier": sc[-1]["quality"],
            "overBudgetFrameSamples": sum(max(f["buildUs"], f["rasterUs"]) > budget for f in sf),
            "peakSampledRssBytes": max(rss),
        }

    # Full policy replay is impossible: warmup and some drain/capture samples
    # are intentionally unreported. Validate observed behavior, not guessed
    # frame-to-tier assignment or exact hysteresis threshold crossing times.
    if quality == "auto":
        if not any(t["stage"] in ("warmup", "pressure") and t["quality"] != "high"
                   for t in transitions):
            gates.append("no actual downgrade during warmup/pressure")
        pressure = metrics["pressure"]["cycleObservedTierCounts"]
        if sum(pressure.get(t, 0) for t in TIERS[:-1]) < policy["windowSize"]:
            gates.append("fewer than one policy window of lower-tier pressure cycles")
        if not any(t["stage"] == "recovery" and t["quality"] == "high" for t in transitions):
            gates.append("no actual recovery transition to high")
        if last_tier != "high" or metrics["recovery"]["lastCycleTier"] != "high":
            gates.append("did not finish recovery at high")
    else:
        require(all(set(metrics[s]["cycleObservedTierCounts"]) == {"high"} and
                    set(metrics[s]["callbackObservedTierCounts"]) == {"high"} for s in STAGES),
                "Fixed high samples changed tier")

    witness = report["fixedWitness"]
    before_builds = integer(witness["buildsBefore"], "witness builds before", 1)
    after_builds = integer(witness["buildsAfter"], "witness builds after", 1)
    captures = {}
    name = entry["Report"]
    for suffix in CAPTURES:
        width, height = (140, 104) if suffix.startswith("fixed-") else (640, 360)
        pixels = png_pixels(batch / f"{name}.{suffix}.png",
                            math.ceil(width * dpr), math.ceil(height * dpr))
        captures[suffix] = hashlib.sha256(pixels).hexdigest()
    if (witness["bytesIdentical"] is not True or before_builds != after_builds or
            captures["fixed-before"] != captures["fixed-after"]):
        gates.append("fixed reference witness changed in pixels or rebuild count")
    return {"trial": entry["Trial"], "quality": quality, "metrics": metrics,
            "transitions": transitions, "fixedWitness": witness,
            "capturePixelHashes": captures, "gates": gates,
            "display": display, "policy": policy}


def analyze(batch):
    config = read(batch / "run-config.json")
    status = read(batch / "batch-status.json")
    entries = read(batch / "index.json")
    require(config["Schema"] == 1 and config["Target"] == "lib/adaptive_workload.dart"
            and config["Repetitions"] == 3 and config["SecondsPerStage"] == 30
            and config["WarmupSeconds"] == 5 and config["OpticalRankingEligible"] is False,
            "Not the required three-pair, 30-second-per-stage workload")
    require(status["Status"] == "completed" and status["Trials"] == 6
            and status["FinalManifestVerified"] is True and len(entries) == 6,
            "Incomplete or changed bundle batch")
    bundle = batch / "profile-bundle"
    expected = {p.relative_to(bundle).as_posix() for p in bundle.rglob("*") if p.is_file()}
    require({"liquidglass_ui_example.exe", "flutter_windows.dll", "data/app.so",
             "data/icudtl.dat"} <= expected, "Missing actual Profile bundle")
    require(any(p.startswith("data/flutter_assets/packages/liquidglass_ui/shaders/")
                for p in expected), "Missing shader assets")
    verify_manifest(bundle, read(batch / "profile-bundle-hashes.json"), expected)
    first = config["FirstQuality"]
    require(first in ("auto", "high"), "Invalid starting quality")
    other = "high" if first == "auto" else "auto"
    order = [(i, q) for i in range(1, 4)
             for q in ((first, other) if i % 2 else (other, first))]
    require([(e["Trial"], e["Quality"]) for e in entries] == order, "Wrong pair order")
    results = []
    previous_exit = None
    for entry in entries:
        trial, quality = entry["Trial"], entry["Quality"]
        name = f"{quality}-{trial}.json"
        require(entry["Report"] == name and entry["Status"] == "completed"
                and entry["ProcessExit"] == 0, "Failed or misnamed trial")
        args = entry["Arguments"]
        require(len(args) == 3 and args[1:] == [quality, "30"]
                and ntpath.basename(args[0]) == name
                and ntpath.dirname(winpath(args[0])) ==
                ntpath.dirname(ntpath.dirname(winpath(config["Executable"]))),
                "Wrong positional arguments/output path")
        started, exited = (datetime.fromisoformat(entry[k]) for k in ("StartedUtc", "ExitedUtc"))
        require(started.tzinfo is not None and exited.tzinfo is not None
                and (exited - started).total_seconds() >= 65
                and (previous_exit is None or started >= previous_exit),
                "Short or overlapping native processes")
        previous_exit = exited
        artifacts = {name, f"{name}.stdout.log", f"{name}.stderr.log",
                     *(f"{name}.{suffix}.png" for suffix in CAPTURES)}
        verify_manifest(batch, entry["Artifacts"], artifacts)
        results.append(validate_trial(batch, entry, config, read(batch / name)))
    require(all(r["display"] == results[0]["display"] and r["policy"] == results[0]["policy"]
                for r in results), "Display or policy changed between processes")
    failures = [{"trial": r["trial"], "quality": r["quality"], "reason": reason}
                for r in results for reason in r["gates"]]
    if len({r["capturePixelHashes"]["initial"] for r in results}) != 1:
        failures.append({"reason": "initial captures differ across trials; starting pixels unmatched"})
    if len({r["capturePixelHashes"]["fixed-before"] for r in results}) != 1:
        failures.append({"reason": "fixed reference witness differs across trials"})

    aggregate = {}
    for q in ("auto", "high"):
        aggregate[q] = {}
        for s in STAGES:
            runs = [r["metrics"][s] for r in results if r["quality"] == q]
            aggregate[q][s] = {
                "medianOfTrialCommittedCyclesPerSecond": statistics.median(
                    r["committedCyclesPerSecond"] for r in runs),
                "medianOfTrialP95Us": {metric: statistics.median(
                    r[metric]["p95"] for r in runs)
                    for metric in ("rasterUs", "buildUs", "totalUs", "cycleUs")},
                "medianOfTrialPeakSampledRssBytes": statistics.median(
                    r["peakSampledRssBytes"] for r in runs),
            }
    return {
        "schema": 1, "status": "passed" if not failures else "policy-gate-failed",
        "policyGatesPassed": not failures,
        "opticalRankingEligible": False,
        "limitations": [
            "Auto deliberately changes optical quality; never rank against fixed high as equal-quality.",
            "FrameTiming quality/stage labels are callback-time observations, not exact per-frame tier attribution.",
            "Warmup/drain/capture observations are incomplete; full policy replay is unavailable.",
            "Pressure and recovery captures use final committed phases, which vary by run; no matched moving pixel comparison.",
            "Initial/fixed captures check starting pixels and reference witness only, not adaptive optical equivalence.",
            "The report does not expose diagnostics compile flag or build-target provenance; retain the actual build command separately.",
            "Timings are Flutter build/raster/total and committed cycles, not hardware GPU or presented FPS.",
            "RSS is sampled every 30 cycles, not true peak memory.",
        ],
        "failures": failures, "trials": results,
        "descriptiveTimingByPolicy": aggregate,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.output.exists():
        parser.error("Output must be new; do not overwrite retained evidence")
    try:
        result = analyze(args.batch)
    except (ValueError, KeyError, TypeError, IndexError, AttributeError, OSError,
            OverflowError, zlib.error, struct.error) as error:
        result = {"schema": 1, "status": "invalid-evidence", "policyGatesPassed": False,
                  "opticalRankingEligible": False, "error": str(error)}
    with args.output.open("x", encoding="utf-8") as stream:
        json.dump(result, stream, indent=2, allow_nan=False)
        stream.write("\n")
    print(f"{result['status']}: {args.output}")
    return 0 if result["policyGatesPassed"] else 1


if __name__ == "__main__":
    sys.exit(main())
