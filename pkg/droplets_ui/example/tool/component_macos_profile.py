#!/usr/bin/env python3
"""Collect a native macOS profile benchmark run from a built .app bundle.

Launches the dedicated benchmark bundle executable directly, consumes only its
COMPONENT_PHONE_* stdout protocol messages, samples read-only host loadavg and
process RSS (via ``ps`` without retaining the PID), and guarantees the spawned
process is closed before exit. Serial numbers, UUIDs, UDIDs, private paths, and
PIDs are excluded from the saved JSON report.
"""
import argparse
import ctypes
import ctypes.util
import hashlib
import json
import os
import plistlib
import queue
import re
import statistics
import subprocess
import sys
import threading
import time
from contextlib import contextmanager
from contextvars import ContextVar
from datetime import datetime, timezone
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

from component_phone_profile import consume_protocol_line, summarize_rows

DEFAULT_EXPECTED_BUNDLE_ID = "com.example.dropletsUiBenchMac"
PRIVATE_ID_PATTERNS = (
    "serial",
    "uuid",
    "udid",
)
_PROBE_WARNINGS = ContextVar("component_macos_probe_warnings", default=None)

STATES = {
    "carousel-basic": ["idle", "rebuild", "autoplay", "selection", "pointer"],
    "carousel-vertical": ["idle", "rebuild", "autoplay", "selection", "pointer"],
    "tab-bar-basic": ["idle", "rebuild", "selection", "pointer"],
    "tab-bar-lens": ["idle", "rebuild", "selection", "pointer"],
    "tabs-vertical": ["idle", "rebuild", "selection", "pointer"],
    "select-search": ["idle", "rebuild", "open", "query", "selection"],
}


def parse_system_profiler_hardware(text):
    """Extract non-identifying Apple hardware fields from SPHardwareDataType."""
    patterns = {
        "modelName": r"Model Name:\s*(.+)",
        "modelIdentifier": r"Model Identifier:\s*(.+)",
        "chip": r"Chip:\s*(.+)",
        "totalCores": r"Total Number of Cores:\s*(.+)",
        "memory": r"Memory:\s*(.+)",
    }
    out = {}
    for key, pattern in patterns.items():
        match = re.search(pattern, text)
        if match:
            out[key] = match.group(1).strip()
    return out


def parse_system_profiler_displays(text):
    """Extract non-identifying GPU/display summary from SPDisplaysDataType."""
    out = {}
    section = text.split("Graphics/Displays:", 1)[-1]
    gpu_block = re.split(r"\n\s*Displays:", section, maxsplit=1)[0]
    match = re.search(r"Chipset Model:\s*(.+)", gpu_block)
    if match:
        out["gpuModel"] = match.group(1).strip()
    match = re.search(r"Total Number of Cores:\s*(\d+)", gpu_block)
    if match:
        out["gpuCores"] = int(match.group(1))
    match = re.search(r"Metal Support:\s*(.+)", gpu_block)
    if match:
        out["metalSupport"] = match.group(1).strip()
    match = re.search(r"Resolution:\s*(.+)", section)
    if match:
        out["panelResolution"] = match.group(1).strip()
    return out


def parse_sw_vers(text):
    out = {}
    for key, label in (
        ("productName", "ProductName"),
        ("productVersion", "ProductVersion"),
        ("buildVersion", "BuildVersion"),
    ):
        match = re.search(rf"{label}:\s*(.+)", text)
        if match:
            out[key] = match.group(1).strip()
    return out


def get_coregraphics_display_mode():
    """Return main display logical/pixel dimensions, DPR, and refresh rate."""
    try:
        cg_path = ctypes.util.find_library("CoreGraphics")
        if not cg_path:
            _record_probe_warning("display probe failed: CoreGraphics framework unavailable")
            return {}
        cg = ctypes.CDLL(cg_path)
        cg.CGMainDisplayID.restype = ctypes.c_uint32
        cg.CGDisplayCopyDisplayMode.argtypes = [ctypes.c_uint32]
        cg.CGDisplayCopyDisplayMode.restype = ctypes.c_void_p
        cg.CGDisplayModeGetRefreshRate.argtypes = [ctypes.c_void_p]
        cg.CGDisplayModeGetRefreshRate.restype = ctypes.c_double
        cg.CGDisplayModeGetPixelWidth.argtypes = [ctypes.c_void_p]
        cg.CGDisplayModeGetPixelWidth.restype = ctypes.c_size_t
        cg.CGDisplayModeGetPixelHeight.argtypes = [ctypes.c_void_p]
        cg.CGDisplayModeGetPixelHeight.restype = ctypes.c_size_t
        cg.CGDisplayModeGetWidth.argtypes = [ctypes.c_void_p]
        cg.CGDisplayModeGetWidth.restype = ctypes.c_size_t
        cg.CGDisplayModeGetHeight.argtypes = [ctypes.c_void_p]
        cg.CGDisplayModeGetHeight.restype = ctypes.c_size_t
        cg.CGDisplayModeRelease.argtypes = [ctypes.c_void_p]

        display_id = cg.CGMainDisplayID()
        mode = cg.CGDisplayCopyDisplayMode(display_id)
        if not mode:
            _record_probe_warning("display probe failed: main display mode unavailable")
            return {}
        try:
            logical_w = int(cg.CGDisplayModeGetWidth(mode))
            logical_h = int(cg.CGDisplayModeGetHeight(mode))
            pixel_w = int(cg.CGDisplayModeGetPixelWidth(mode))
            pixel_h = int(cg.CGDisplayModeGetPixelHeight(mode))
            refresh = float(cg.CGDisplayModeGetRefreshRate(mode))
            dpr = round(pixel_w / logical_w, 4) if logical_w > 0 else None
            return {
                "logicalWidth": logical_w,
                "logicalHeight": logical_h,
                "physicalWidth": pixel_w,
                "physicalHeight": pixel_h,
                "dpr": dpr,
                "renderFrameRate": refresh if refresh > 0 else None,
            }
        finally:
            cg.CGDisplayModeRelease(mode)
    except Exception as error:
        _record_probe_warning(f"display probe failed: {error}")
        return {}


def _run_cmd(args, timeout=15):
    try:
        res = subprocess.run(args, text=True, capture_output=True, timeout=timeout)
        if res.returncode == 0:
            return res.stdout.strip()
        _record_probe_warning(f"command failed with exit {res.returncode}: {args[0]}")
    except Exception as error:
        _record_probe_warning(f"command failed: {args[0]}: {error}")
    return ""


def collect_host_info():
    hw_text = _run_cmd(["system_profiler", "SPHardwareDataType", "SPDisplaysDataType"])
    sw_text = _run_cmd(["sw_vers"])
    xcode_text = _run_cmd(["xcodebuild", "-version"])
    host = {}
    host.update(parse_system_profiler_hardware(hw_text))
    host.update(parse_system_profiler_displays(hw_text))
    host["os"] = parse_sw_vers(sw_text)
    if xcode_text:
        host["xcode"] = " / ".join(line.strip() for line in xcode_text.splitlines() if line.strip())
    host["arch"] = os.uname().machine
    host["logicalCpus"] = os.cpu_count()
    return host


def sample_loadavg():
    try:
        one, five, fifteen = os.getloadavg()
        return {"1m": round(one, 2), "5m": round(five, 2), "15m": round(fifteen, 2)}
    except Exception as error:
        _record_probe_warning(f"loadavg probe failed: {error}")
        return {}


def sample_process_rss_kib(pid):
    out = _run_cmd(["ps", "-o", "rss=", "-p", str(pid)], timeout=4)
    if not out:
        return None
    try:
        return int(out.strip())
    except ValueError:
        return None


def resolve_app_bundle(app_path, expected_bundle_id=None):
    app_path = Path(app_path)
    info_path = app_path / "Contents" / "Info.plist"
    if not info_path.is_file():
        raise FileNotFoundError(f"Missing Info.plist in app bundle: {app_path.name}")
    with open(info_path, "rb") as handle:
        info = plistlib.load(handle)
    bundle_id = str(info.get("CFBundleIdentifier", ""))
    executable = str(info.get("CFBundleExecutable", ""))
    if expected_bundle_id and bundle_id != expected_bundle_id:
        raise ValueError(
            f"Bundle id mismatch: expected {expected_bundle_id!r}, got {bundle_id!r}"
        )
    exe_path = app_path / "Contents" / "MacOS" / executable
    if not executable or not exe_path.is_file():
        raise FileNotFoundError(f"Missing bundle executable for {bundle_id}")
    return {
        "bundleId": bundle_id,
        "executablePath": exe_path,
        "shortVersion": info.get("CFBundleShortVersionString"),
        "buildVersion": info.get("CFBundleVersion"),
        "minOs": info.get("LSMinimumSystemVersion"),
    }


def sha256_file(path):
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_source_meta(path, exe_path=None):
    meta = {}
    if path:
        meta.update(json.loads(Path(path).read_text()))
    if exe_path and Path(exe_path).is_file():
        meta["appBinarySha256"] = sha256_file(exe_path)
    return meta


def sanitize_text_line(line):
    """Strip absolute home/repo paths before retaining diagnostic error text."""
    return re.sub(r"/Users/[^\s\"']+", "<user-path>", line)


def _record_probe_warning(message):
    warnings = _PROBE_WARNINGS.get()
    if warnings is not None:
        warnings.append(sanitize_text_line(message))


@contextmanager
def _capture_probe_warnings(warnings):
    token = _PROBE_WARNINGS.set(warnings)
    try:
        yield
    finally:
        _PROBE_WARNINGS.reset(token)


def collect_run(
    app_path,
    *,
    expected_bundle_id=DEFAULT_EXPECTED_BUNDLE_ID,
    source_meta_path=None,
    timeout_s=600,
):
    bundle = resolve_app_bundle(app_path, expected_bundle_id=expected_bundle_id)
    probe_warnings = []
    with _capture_probe_warnings(probe_warnings):
        display = get_coregraphics_display_mode()
        host = collect_host_info()
        load_start = sample_loadavg()
    logical_cpus = host.get("logicalCpus") or 1

    run = {
        "schema": "component-macos-profile/1",
        "capturedAt": datetime.now(timezone.utc).isoformat(),
        "host": host,
        "display": display,
        "context": {
            "loadavgStart": load_start,
            "loadavgEnd": None,
            "contentionSuspected": None,
        },
        "bundle": {
            "bundleId": bundle["bundleId"],
            "shortVersion": bundle["shortVersion"],
            "buildVersion": bundle["buildVersion"],
            "minOs": bundle["minOs"],
        },
        "artifacts": load_source_meta(source_meta_path, bundle["executablePath"]),
        "collector": {
            "launchMethod": "direct-app-executable",
            "stdoutFilteredToBenchmarkProtocol": True,
            "appClosedAfterRun": False,
            "stderrLineCount": 0,
        },
        "app": None,
        "stages": [],
        "samples": [],
        "results": None,
        "summary": [],
        "errors": [],
        "warnings": probe_warnings,
    }

    parts = {}
    stderr_tail = []
    lifecycle_notes = []
    proc = subprocess.Popen(
        [str(bundle["executablePath"])],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
    )

    def drain_stderr():
        assert proc.stderr is not None
        for raw_line in proc.stderr:
            run["collector"]["stderrLineCount"] += 1
            cleaned = sanitize_text_line(raw_line.strip())
            if cleaned and len(stderr_tail) < 20:
                stderr_tail.append(cleaned)

    stderr_thread = threading.Thread(target=drain_stderr, daemon=True)
    stderr_thread.start()

    stdout_lines = queue.Queue()

    def read_stdout():
        assert proc.stdout is not None
        try:
            for line in proc.stdout:
                stdout_lines.put(line)
        finally:
            stdout_lines.put(None)

    stdout_thread = threading.Thread(target=read_stdout, daemon=True)
    stdout_thread.start()

    timed_out = False
    deadline = time.monotonic() + timeout_s
    try:
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                timed_out = True
                break
            try:
                line = stdout_lines.get(timeout=remaining)
            except queue.Empty:
                timed_out = True
                break
            if line is None:
                while proc.poll() is None:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0:
                        timed_out = True
                        break
                    time.sleep(min(0.01, remaining))
                break
            if time.monotonic() > deadline:
                timed_out = True
                break
            raw = line.rstrip("\r\n")
            if raw.startswith("flutter: "):
                raw = raw[len("flutter: "):]
            if raw.startswith("COMPONENT_PHONE_FAILED "):
                run["errors"].append(sanitize_text_line(raw[len("COMPONENT_PHONE_FAILED "):]))
                continue
            parsed = consume_protocol_line(raw, parts)
            if parsed is None:
                continue
            tag, payload_text = parsed
            payload = json.loads(payload_text)
            if tag == "COMPONENT_PHONE_START":
                run["app"] = payload
            elif tag == "COMPONENT_PHONE_STAGE":
                run["stages"].append(payload)
            elif tag == "COMPONENT_PHONE_WINDOW_END":
                with _capture_probe_warnings(probe_warnings):
                    ps_rss = sample_process_rss_kib(proc.pid)
                if ps_rss is not None:
                    lifecycle_notes.append(ps_rss)
            elif tag == "COMPONENT_PHONE_TRIAL":
                if lifecycle_notes:
                    payload["rssKiB"] = lifecycle_notes.pop()
                    lifecycle_notes.clear()
                elif "rssBytes" in payload and payload["rssBytes"] is not None:
                    payload["rssKiB"] = round(payload["rssBytes"] / 1024)
                run["samples"].append(payload)
            elif tag == "COMPONENT_PHONE_RESULTS":
                run["results"] = payload
            elif tag == "COMPONENT_PHONE_ERROR":
                run["errors"].append(
                    {
                        k: sanitize_text_line(str(v))
                        for k, v in payload.items()
                    }
                )
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=1)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=5)
        stdout_thread.join(timeout=1)
        stderr_thread.join(timeout=3)
        if not stdout_thread.is_alive() and proc.stdout is not None:
            proc.stdout.close()
        if not stderr_thread.is_alive() and proc.stderr is not None:
            proc.stderr.close()
        run["collector"]["appClosedAfterRun"] = proc.poll() is not None
        run["collector"]["exitCode"] = proc.returncode
        run["collector"]["timedOut"] = timed_out
        if stderr_tail:
            run["collector"]["stderrSample"] = stderr_tail[:5]

    with _capture_probe_warnings(probe_warnings):
        load_end = sample_loadavg()
    run["context"]["loadavgEnd"] = load_end
    start_1m = load_start.get("1m") or 0
    end_1m = load_end.get("1m") or 0
    run["context"]["contentionSuspected"] = max(start_1m, end_1m) > logical_cpus * 0.8

    run["summary"] = summarize_rows(run["samples"])
    app_info = run["app"] or {}
    expected_trials = app_info.get("trialCount")
    rss_values = [row["rssKiB"] for row in run["samples"] if row.get("rssKiB") is not None]
    run["memorySummary"] = {
        "metric": "process RSS (macOS ps resident set size KiB and Dart ProcessInfo.currentRss bytes); not JS heap; GPU resident memory not included",
        "psRssKiBMedian": round(statistics.median(rss_values)) if rss_values else None,
        "psRssKiBMin": min(rss_values) if rss_values else None,
        "psRssKiBMax": max(rss_values) if rss_values else None,
        "dartRssBytesMedian": (
            round(statistics.median(row["rssBytes"] for row in run["samples"] if row.get("rssBytes") is not None))
            if any(row.get("rssBytes") is not None for row in run["samples"])
            else None
        ),
    }
    privacy_issues = find_forbidden_keys_or_values(run)
    run["validity"] = {
        "ok": (
            not timed_out
            and proc.returncode == 0
            and not run["errors"]
            and run["results"] is not None
            and bool(run["results"].get("ok"))
            and expected_trials is not None
            and len(run["samples"]) == expected_trials
        ),
        "sampleCount": len(run["samples"]),
        "expectedTrials": expected_trials,
        "stageCount": len(run["stages"]),
        "incompleteProtocolChunks": len(parts),
        "contentionSuspected": run["context"]["contentionSuspected"],
        "privacyChecks": {
            "processIdExcluded": not any(issue.startswith("forbidden key ") for issue in privacy_issues),
            "identifyingHardwareExcluded": not any(issue.startswith("forbidden id key ") for issue in privacy_issues),
            "userPathsExcluded": not any(issue.startswith("private path ") for issue in privacy_issues),
        },
    }
    return run


def find_forbidden_keys_or_values(obj, path="$"):
    """Verify report excludes private host paths, serials, UUIDs, UDIDs, and PIDs."""
    issues = []
    if isinstance(obj, dict):
        for key, value in obj.items():
            lower_key = str(key).lower()
            if lower_key == "pid" or lower_key.endswith("pid"):
                issues.append(f"forbidden key {path}.{key}")
            if any(token in lower_key for token in PRIVATE_ID_PATTERNS):
                issues.append(f"forbidden id key {path}.{key}")
            issues.extend(find_forbidden_keys_or_values(value, f"{path}.{key}"))
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            issues.extend(find_forbidden_keys_or_values(item, f"{path}[{idx}]"))
    elif isinstance(obj, str):
        if "/Users/" in obj or "/home/" in obj:
            issues.append(f"private path at {path}")
    return issues


def _ms(us):
    return "—" if us is None else f"{us / 1000:.2f}"


def render_markdown_table(report):
    summary = {(row["component"], row["state"]): row for row in report.get("summary", [])}
    lines = [
        "| Component / state | Frames r0/r1 | UI p50/p95/p99 (ms) | Raster p50/p95/p99 (ms) | Total p50/p95/p99 (ms) | Over budget (tol.) | RSS med. (MiB) |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for component, states in STATES.items():
        for state in states:
            row = summary.get((component, state))
            if not row:
                continue
            frames = "/".join(str(v) for v in (row.get("framesByRound") or [])) or "—"
            ui = "/".join(_ms(row.get(f"buildP{k}UsMedian")) for k in (50, 95, 99))
            raster = "/".join(_ms(row.get(f"rasterP{k}UsMedian")) for k in (50, 95, 99))
            total = "/".join(_ms(row.get(f"totalP{k}UsMedian")) for k in (50, 95, 99))
            misses = f"{row['missedBudgetTotal']} ({row['missedToleranceTotal']})"
            rss_kib = row.get("rssKiBMedian")
            rss_mib = "—" if rss_kib is None else f"{rss_kib / 1024:.1f}"
            lines.append(
                f"| `{component}/{state}` | {frames} | {ui} | {raster} | {total} | {misses} | {rss_mib} |"
            )
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New JSON output path")
    parser.add_argument("--app", type=Path, default=None, help="Path to built .app bundle")
    parser.add_argument(
        "--expected-bundle-id",
        default=DEFAULT_EXPECTED_BUNDLE_ID,
        help="Verify CFBundleIdentifier before launching",
    )
    parser.add_argument("--source-meta", type=Path, default=None)
    parser.add_argument("--timeout", type=int, default=600)
    parser.add_argument(
        "--render-table",
        type=Path,
        default=None,
        help="Render markdown table from an existing report JSON and exit",
    )
    args = parser.parse_args()

    if args.render_table:
        report = json.loads(args.render_table.read_text())
        print(render_markdown_table(report))
        return 0

    if not args.app:
        parser.error("--app is required unless --render-table is used")
    if args.output.exists():
        parser.error("Choose a new output file")

    report = collect_run(
        args.app,
        expected_bundle_id=args.expected_bundle_id,
        source_meta_path=args.source_meta,
        timeout_s=args.timeout,
    )
    issues = find_forbidden_keys_or_values(report)
    if issues:
        raise RuntimeError(f"Sanitization check failed: {issues[:5]}")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({"ok": report["validity"]["ok"], "samples": report["validity"]["sampleCount"], "errors": len(report["errors"])}))
    return 0 if report["validity"]["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
