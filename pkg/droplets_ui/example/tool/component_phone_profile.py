#!/usr/bin/env python3
"""Collect the component_phone_benchmark profile run from an attached phone.

The runner reads only the benchmark process's own `flutter` log stream and
captures process PSS/RSS, battery/thermal context, and (when root adb is
available) read-only MediaTek GED GPU counters. It never clears app data,
changes system settings or writes full system logs. Serial numbers and PIDs
are kept out of the saved report. adbd is restored to its original root state.
"""
import argparse
import hashlib
import json
import math
import re
import statistics
import subprocess
import threading
import time
from datetime import datetime, timezone
from pathlib import Path

GED_FREQ = "/sys/kernel/ged/hal/current_freqency"
GED_UTIL = "/sys/kernel/ged/hal/gpu_utilization"
DEFAULT_PACKAGE = "com.example.droplets_ui_bench"


def adb(serial, *args, timeout=12, check=True):
    command = ["adb", "-s", serial, *args]
    result = subprocess.run(
        command, text=True, capture_output=True, timeout=timeout
    )
    if check and result.returncode != 0:
        raise RuntimeError(
            f"adb {' '.join(args[:2])} failed: {result.stderr.strip()[:200]}"
        )
    return result.stdout.strip()


def parse_display(text):
    """Extract physical size and refresh context without identifiers."""
    size = re.search(r"(\d+)\s*x\s*(\d+)", text)
    rate = re.search(r"renderFrameRate\s+([\d.]+)", text)
    if rate is None:
        rate = re.search(r"fps=([\d.]+)", text)
    return {
        "physicalWidth": int(size.group(1)) if size else None,
        "physicalHeight": int(size.group(2)) if size else None,
        "renderFrameRate": float(rate.group(1)) if rate else None,
    }


def parse_ged(freq_text, util_text):
    """GED: utilization starts with active %, frequency is kHz (or idx kHz).

    Matches the proven private regional_phone_profile.py parser: the first
    utilization field is the active/loading percentage and frequency is the
    first value >= 10000 (kHz), else the last value.
    """
    freq_numbers = [int(value) for value in re.findall(r"\d+", freq_text)]
    util_numbers = [int(value) for value in re.findall(r"\d+", util_text)]
    if not freq_numbers or not util_numbers:
        raise ValueError("Unparseable GED counters")
    freq_candidates = [value for value in freq_numbers if value >= 10000]
    return {
        "frequencyKHz": freq_candidates[0] if freq_candidates else freq_numbers[-1],
        "loadingPercent": util_numbers[0],
        "utilizationRaw": util_numbers[:3],
    }


def parse_battery(text):
    def number(pattern):
        match = re.search(pattern, text)
        return int(match.group(1)) if match else None

    return {
        "levelPercent": number(r"\blevel:\s*(\d+)"),
        "temperatureC": (
            number(r"\btemperature:\s*(\d+)") / 10.0
            if re.search(r"\btemperature:\s*(\d+)", text)
            else None
        ),
        "status": number(r"\bstatus:\s*(\d+)"),
        "voltageMv": number(r"\bvoltage:\s*(\d+)"),
    }


def parse_thermal(text):
    status = re.search(r"Thermal Status:\s*(-?\d+)", text)
    temperatures = {}
    for value, name in re.findall(
        r"Temperature\{mValue=(-?[\d.]+),\s*mType=\d+,\s*mName=([^,}]+)",
        text,
    ):
        if name in {"CPU", "GPU", "SKIN", "NPU"} and name not in temperatures:
            temperatures[name] = float(value)
    return {
        "thermalStatus": int(status.group(1)) if status else None,
        "temperaturesC": temperatures,
    }


def parse_meminfo(text):
    # Read only after a measurement window. PSS includes memory shared
    # proportionally with other processes. GPU resident bytes may be missing.
    match = re.search(r"TOTAL PSS:\s+(\d+)\s+TOTAL RSS:\s+(\d+)", text)
    if not match:
        return {}
    return {
        "pssKiB": int(match.group(1)),
        "rssKiB": int(match.group(2)),
    }


def summarize_ged(samples, start, end):
    inside = [
        sample for sample, at in samples if start <= at <= end
    ]
    if not inside:
        return {"samples": 0, "medianMHz": None, "medianLoadingPercent": None}
    return {
        "samples": len(inside),
        "medianMHz": statistics.median(
            sample["frequencyKHz"] for sample in inside
        )
        / 1000.0,
        "medianLoadingPercent": statistics.median(
            sample["loadingPercent"] for sample in inside
        ),
    }


def percentile(values, fraction):
    if not values:
        return None
    ordered = sorted(values)
    index = max(0, min(len(ordered) - 1, math.ceil(fraction * len(ordered)) - 1))
    return ordered[index]


def summarize_rows(rows):
    """Aggregate rotated rounds per component/state without hiding spread."""
    grouped = {}
    for row in rows:
        grouped.setdefault((row["component"], row["state"]), []).append(row)
    summary = []
    for (component, state), group in sorted(grouped.items()):
        group = sorted(group, key=lambda row: row.get("round", 0))
        entry = {
            "component": component,
            "state": state,
            "rounds": len(group),
            "framesTotal": sum(row.get("frames", 0) for row in group),
            "missedBudgetTotal": sum(row.get("missedBudget", 0) for row in group),
            "missedToleranceTotal": sum(
                row.get("missedTolerance", 0) for row in group
            ),
            "hostBuildsTotal": sum(row.get("hostBuilds", 0) for row in group),
        }
        for metric in (
            "buildP50Us", "buildP95Us", "buildP99Us",
            "rasterP50Us", "rasterP95Us", "rasterP99Us",
            "totalP50Us", "totalP95Us", "totalP99Us",
        ):
            values = [
                row[metric] for row in group
                if row.get("frames", 0) > 0 and metric in row
            ]
            entry[f"{metric}Median"] = (
                round(statistics.median(values)) if values else None
            )
        for metric in ("pssKiB", "rssKiB"):
            values = [row[metric] for row in group if metric in row]
            entry[f"{metric}Median"] = (
                round(statistics.median(values)) if values else None
            )
        for metric in ("medianMHz", "medianLoadingPercent"):
            values = [
                row["gpu"][metric] for row in group
                if row.get("gpu", {}).get(metric) is not None
            ]
            entry[f"gpu{metric[0].upper()}{metric[1:]}"] = (
                round(statistics.median(values), 2) if values else None
            )
        entry["framesByRound"] = [row.get("frames", 0) for row in group]
        entry["missedToleranceByRound"] = [
            row.get("missedTolerance", 0) for row in group
        ]
        summary.append(entry)
    return summary


class GedSampler(threading.Thread):
    def __init__(self, serial):
        super().__init__(daemon=True)
        self.serial = serial
        self.samples = []
        self.errors = 0
        self.running = threading.Event()
        self.running.set()
        self._stop_event = threading.Event()
        self.lock = threading.Lock()

    def run(self):
        while self.running.is_set():
            try:
                out = adb(
                    self.serial, "shell",
                    f"cat {GED_FREQ}; cat {GED_UTIL}",
                    timeout=4,
                )
                lines = [line.strip() for line in out.splitlines() if line.strip()]
                parsed = parse_ged(lines[0], " ".join(lines[1:]))
                with self.lock:
                    self.samples.append((parsed, time.monotonic()))
            except Exception:
                self.errors += 1
            self._stop_event.wait(0.45)

    def window(self, start, end):
        with self.lock:
            return summarize_ged(self.samples, start, end)

    def stop(self):
        self.running.clear()
        self._stop_event.set()
        self.join(timeout=5)


def consume_protocol_line(line, parts):
    """Return (tag, payload) when a protocol message is complete.

    The Python side receives raw logcat message lines. Long messages may be
    split by the logger, so the app emits `COMPONENT_PHONE_PART tag i n chunk`
    lines. Short messages still arrive as `COMPONENT_PHONE_TAG {json}`.
    """
    raw = line.rstrip("\r\n")
    if raw.startswith("COMPONENT_PHONE_PART "):
        pieces = raw.split(" ", 4)
        if len(pieces) != 5:
            raise ValueError("Malformed protocol chunk")
        _, tag, index_text, total_text, chunk = pieces
        index, total = int(index_text), int(total_text)
        entry = parts.setdefault(tag, {"total": total, "chunks": {}})
        if entry["total"] != total or index in entry["chunks"]:
            raise ValueError("Inconsistent protocol chunk sequence")
        entry["chunks"][index] = chunk
        if len(entry["chunks"]) != total:
            return None
        payload = "".join(entry["chunks"][i] for i in range(total))
        del parts[tag]
        return f"COMPONENT_PHONE_{tag}", payload
    if not raw.startswith("COMPONENT_PHONE_"):
        return None
    tag, _, payload = raw.partition(" ")
    return tag, payload


def load_source_meta(path, apk):
    meta = {}
    if path:
        meta.update(json.loads(Path(path).read_text()))
    if apk:
        digest = hashlib.sha256()
        with open(apk, "rb") as handle:
            for chunk in iter(lambda: handle.read(1 << 20), b""):
                digest.update(chunk)
        meta["apkSha256"] = digest.hexdigest()
    return meta


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--serial", default=None)
    parser.add_argument("--package", default=DEFAULT_PACKAGE)
    parser.add_argument("--apk", type=Path, default=None)
    parser.add_argument("--source-meta", type=Path, default=None)
    parser.add_argument("--timeout", type=int, default=900)
    parser.add_argument("--keep-root", action="store_true",
                        help="Do not restore adbd if it was originally non-root")
    args = parser.parse_args()
    if args.output.exists():
        parser.error("Choose a new output file")
    serial = args.serial
    if not serial:
        devices = [
            line.split()[0]
            for line in subprocess.check_output(
                ["adb", "devices"], text=True
            ).splitlines()[1:]
            if line.strip().endswith("device")
        ]
        if len(devices) != 1:
            parser.error("Attach exactly one device or pass --serial")
        serial = devices[0]

    original_root = adb(serial, "shell", "getprop", "service.adb.root") == "1"
    original_uid = adb(serial, "shell", "id")
    run = {
        "schema": "component-phone-profile/1",
        "capturedAt": datetime.now(timezone.utc).isoformat(),
        "device": {
            "model": adb(serial, "shell", "getprop", "ro.product.model"),
            "device": adb(serial, "shell", "getprop", "ro.product.device"),
            "hardware": adb(serial, "shell", "getprop", "ro.hardware"),
            "platform": adb(serial, "shell", "getprop", "ro.board.platform"),
            "androidRelease": adb(serial, "shell", "getprop", "ro.build.version.release"),
            "sdk": adb(serial, "shell", "getprop", "ro.build.version.sdk"),
        },
        "display": parse_display(adb(serial, "shell", "dumpsys display")),
        "adbd": {
            "originalRoot": original_root,
            "originalShell": original_uid.startswith("uid=2000"),
            "rootUsed": False,
            "restored": False,
        },
        "artifacts": load_source_meta(args.source_meta, args.apk),
        "collector": {},
        "samples": [],
        "stages": [],
    }
    if run["display"]["renderFrameRate"] is None:
        run["display"]["renderFrameRate"] = _display_rate(serial)

    root_ready = original_root
    if not original_root:
        try:
            adb(serial, "root", timeout=15)
            adb(serial, "wait-for-device", timeout=20)
            root_ready = adb(serial, "shell", "id").startswith("uid=0")
        except Exception:
            root_ready = False
    run["adbd"]["rootUsed"] = root_ready

    try:
        if args.apk:
            install = subprocess.run(
                ["adb", "-s", serial, "install", "-r", str(args.apk)],
                text=True, capture_output=True, timeout=180,
            )
            if install.returncode != 0:
                raise RuntimeError(f"Install failed: {install.stderr.strip()[:200]}")
        adb(serial, "shell", "input", "keyevent", "KEYCODE_WAKEUP", check=False)
        adb(serial, "shell", "wm", "dismiss-keyguard", check=False)
        wake_before = adb(serial, "shell", "dumpsys power", check=False)
        run["collector"]["awakeAtStart"] = "mWakefulness=Awake" in wake_before
        if root_ready:
            sampler = GedSampler(serial)
            sampler.start()
        else:
            sampler = None

        # Attach the Flutter-tag stream before launching, retain only our
        # benchmark protocol lines, and never save a system log dump.
        proc = subprocess.Popen(
            [
                "adb", "-s", serial, "logcat",
                "-v", "raw", "-T", "1", "flutter:I", "*:S",
            ],
            stdout=subprocess.PIPE, text=True,
        )
        time.sleep(1.0)
        adb(serial, "shell", "am", "force-stop", args.package, check=False)
        adb(
            serial, "shell", "am", "start", "-S", "-W", "-n",
            f"{args.package}/.MainActivity",
        )
        pid = adb(serial, "shell", "pidof", "-s", args.package)
        if not pid.isdigit():
            raise RuntimeError("No benchmark process")
        start_context = {
            "battery": parse_battery(adb(
                serial, "shell", "dumpsys", "battery", check=False,
            )),
            "thermal": parse_thermal(adb(
                serial, "shell", "dumpsys", "thermalservice", check=False,
            )),
        }
        timed_out = threading.Event()

        def stop_stream():
            timed_out.set()
            proc.terminate()

        timer = threading.Timer(args.timeout, stop_stream)
        timer.daemon = True
        timer.start()
        state = {
            "app_meta": None,
            "results": None,
            "window_start": None,
            "window_end": None,
            "done": False,
        }
        pending = {}
        stages = []
        parts = {}

        def handle(tag, payload):
            if "Unhandled Exception:" in payload:
                raise RuntimeError("Flutter unhandled exception in benchmark")
            if tag == "COMPONENT_PHONE_WINDOW_START":
                state["window_start"] = time.monotonic()
            elif tag == "COMPONENT_PHONE_WINDOW_END":
                pending["windowEndMonotonic"] = time.monotonic()
            elif tag == "COMPONENT_PHONE_STAGE":
                stages.append(json.loads(payload))
            elif tag == "COMPONENT_PHONE_START":
                state["app_meta"] = json.loads(payload)
            elif tag == "COMPONENT_PHONE_TRIAL":
                row = json.loads(payload)
                row.update(parse_meminfo(adb(
                    serial, "shell", "dumpsys", "meminfo", "-s", pid,
                    check=False,
                )))
                end = pending.get("windowEndMonotonic", time.monotonic())
                window_start = state["window_start"]
                if sampler and window_start is not None:
                    row["gpu"] = sampler.window(window_start, end)
                if window_start is not None:
                    row["windowHostStartS"] = round(
                        window_start - run_started, 3
                    )
                    row["windowHostEndS"] = round(end - run_started, 3)
                run["samples"].append(row)
                print(
                    f"{row['component']}/{row['state']} r{row['round']} "
                    f"frames={row['frames']} "
                    f"ui50={row['buildP50Us']/1000:.2f} "
                    f"raster95={row['rasterP95Us']/1000:.2f} "
                    f"total95={row['totalP95Us']/1000:.2f} "
                    f"missTol={row['missedTolerance']} "
                    f"pss={row.get('pssKiB')}",
                    flush=True,
                )
                state["window_start"] = None
            elif tag == "COMPONENT_PHONE_ERROR":
                raise RuntimeError("Benchmark error: " + payload[:300])
            elif tag == "COMPONENT_PHONE_RESULTS":
                state["results"] = json.loads(payload)
                state["done"] = True

        try:
            for line in proc.stdout:
                if not line.startswith("COMPONENT_PHONE_"):
                    continue
                message = consume_protocol_line(line, parts)
                if message is None:
                    continue
                handle(*message)
                if state["done"]:
                    break
            else:
                if timed_out.is_set():
                    raise RuntimeError("Benchmark timed out")
                raise RuntimeError("Log stream stopped before completion")
            app_meta = state["app_meta"]
            results = state["results"]
            if results is None:
                raise RuntimeError("Missing benchmark results")
            if app_meta is None:
                app_meta = {
                    key: results[key] for key in (
                        "logicalWidth", "logicalHeight", "dpr", "refreshHz",
                        "budgetUs", "toleranceUs", "rounds", "trials",
                    ) if key in results
                }
                app_meta["sdk"] = "reconstructed from results (start line missed)"
                app_meta["os"] = "android"
                app_meta["trialCount"] = results.get("trials")
                app_meta["metric"] = "Flutter FrameTiming build/raster/total; not browser rAF"
                app_meta["order"] = []
        finally:
            timer.cancel()
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
        wake_after = adb(serial, "shell", "dumpsys power", check=False)
        end_context = {
            "battery": parse_battery(adb(
                serial, "shell", "dumpsys", "battery", check=False,
            )),
            "thermal": parse_thermal(adb(
                serial, "shell", "dumpsys", "thermalservice", check=False,
            )),
        }
        run["context"] = {"start": start_context, "end": end_context}
        run["collector"].update({
            "awakeAtEnd": "mWakefulness=Awake" in wake_after,
            "gedPollErrors": sampler.errors if sampler else 0,
            "gedUsed": sampler is not None,
            "logLinesFilteredToBenchmarkProtocol": True,
            "unrootedBeforeRun": not original_root,
        })
        run["app"] = app_meta
        run["results"] = results
        run["stages"] = stages
        run["summary"] = summarize_rows(run["samples"])
        run["validity"] = {
            "interrupted": False,
            "sampleCount": len(run["samples"]),
            "expectedTrials": results.get("trials"),
            "allRoundsPresent": len(run["samples"]) == results.get("trials"),
            "refreshHzApp": app_meta.get("refreshHz"),
            "refreshHzDisplay": run["display"]["renderFrameRate"],
            "budgetUs": app_meta.get("budgetUs"),
            "toleranceUs": app_meta.get("toleranceUs"),
            "metric": app_meta.get("metric"),
        }
        args.output.write_text(json.dumps(run, indent=2) + "\n")
    finally:
        subprocess.run(
            ["adb", "-s", serial, "shell", "am", "force-stop", args.package],
            capture_output=True, timeout=10,
        )
        if "sampler" in locals() and sampler:
            sampler.stop()
        if not original_root and not args.keep_root:
            subprocess.run(
                ["adb", "-s", serial, "unroot"],
                capture_output=True, timeout=15,
            )
            subprocess.run(
                ["adb", "-s", serial, "wait-for-device"],
                capture_output=True, timeout=20,
            )
        if args.output.exists():
            report = json.loads(args.output.read_text())
        else:
            report = run
        if not original_root and not args.keep_root:
            try:
                uid = subprocess.check_output(
                    ["adb", "-s", serial, "shell", "id"], text=True, timeout=10
                )
                report["adbd"]["restored"] = uid.startswith("uid=2000")
            except Exception:
                report["adbd"]["restored"] = False
        if args.output.exists():
            args.output.write_text(json.dumps(report, indent=2) + "\n")


def _display_rate(serial):
    try:
        text = adb(serial, "shell", "dumpsys", "display", check=False)
        match = re.search(r"(\d+\.\d+)\s*Hz", text)
        return float(match.group(1)) if match else None
    except Exception:
        return None


run_started = time.monotonic()

if __name__ == "__main__":
    run_started = time.monotonic()
    main()
