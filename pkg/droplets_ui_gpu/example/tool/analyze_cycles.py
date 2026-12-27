"""Offline cycle timing analysis for already extracted profile report JSON.

Usage: python3 analyze_cycles.py REPORT.json [REPORT.json ...]

Reads raw reports only; it does not read pixels, verify optical gates or
compare cohorts. Missing, incomplete or inconsistent reports fail closed.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Any

SCHEMA = 1
DEFAULT_JITTER = 0.05
CYCLE_STAGES = (
    "scrollStageUs",
    "captureUs",
    "gpuRenderUs",
    "compositionUiUs",
    "cycleUs",
)
RASTER_STAGES = ("buildUs", "rasterUs", "totalUs")
LIMITATIONS = [
    "cycle stages are wall-clock samples from committed phases; percentiles are per stage and must not be added together",
    "gpuRenderUs is application wall time including import, render or reuse, and export, not hardware GPU time",
    "cycle budget exceedance compares committed phase wall time with display periods plus jitter; it is not presented FPS, vsync drops or display latency",
    "raster build/raster/total timings are separate engine frame callbacks; there may be multiple callbacks per committed phase and they are not comparable with cycle budgets",
    "the analyzer checks report structure and source revision freshness only, not pixels, artifact hashes, matched cohorts or sustained-device evidence",
]


def _fail(message: str) -> None:
    raise ValueError(message)


def _int(value: Any, name: str, minimum: int = 0) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum:
        _fail(f"{name} must be an integer >= {minimum}")
    return value


def _round(value: float, digits: int = 3) -> float:
    return round(float(value), digits)


def _percentile(sorted_values: list[int], fraction: float) -> int:
    # Match the benchmark's nearest-rank percentile for consistency.
    return sorted_values[math.ceil(len(sorted_values) * fraction) - 1]


def _stats(samples: list[int]) -> dict[str, int]:
    ordered = sorted(samples)
    return {"p50Us": _percentile(ordered, 0.5), "p95Us": _percentile(ordered, 0.95)}


def _stage_stats(cycles: list[dict[str, Any]]) -> tuple[dict[str, int], dict[str, int]]:
    p50: dict[str, int] = {}
    p95: dict[str, int] = {}
    for key in CYCLE_STAGES:
        stats = _stats([cycle[key] for cycle in cycles])
        p50[key] = stats["p50Us"]
        p95[key] = stats["p95Us"]
    return p50, p95


def _raster_stats(
    frames: list[dict[str, Any]],
) -> tuple[dict[str, int], dict[str, int]]:
    p50: dict[str, int] = {}
    p95: dict[str, int] = {}
    for key in RASTER_STAGES:
        stats = _stats([frame[key] for frame in frames])
        p50[key] = stats["p50Us"]
        p95[key] = stats["p95Us"]
    return p50, p95


def analyze_report(
    report: Any,
    *,
    source: str = "<report>",
    jitter: float = DEFAULT_JITTER,
) -> dict[str, Any]:
    """Validate one raw Profile report and return its machine-readable summary."""
    if not isinstance(report, dict):
        _fail(f"{source}: report must be a JSON object")
    if report.get("status") != "completed":
        _fail(f"{source}: report status is not 'completed'")
    if report.get("profile") is not True:
        _fail(f"{source}: report is not from a Profile run")
    quality = report.get("quality")
    if quality not in ("efficient", "balanced", "high", "reference"):
        _fail(f"{source}: fixed non-auto quality is required")
    mode = report.get("mode")
    case = report.get("case")
    if mode not in ("baseline", "explicit", "gpu", "atlas") or not isinstance(case, str) or not case:
        _fail(f"{source}: missing benchmark mode or case")

    scene = report.get("scene")
    if not isinstance(scene, dict):
        _fail(f"{source}: missing scene metadata")
    scrolling = scene.get("scrolling")
    if case in ("multi", "direct", "pipelined", "zeroCopy") and scrolling is not True:
        _fail(f"{source}: moving scene must have scrolling enabled")
    if not isinstance(scrolling, bool):
        _fail(f"{source}: scene.scrolling must be a boolean")
    if scene.get("widgetDiagnostic") is not False:
        _fail(
            f"{source}: widget diagnostic reports do not measure committed cycle throughput"
        )

    display = report.get("display")
    if not isinstance(display, dict):
        _fail(f"{source}: missing display metadata")
    refresh_hz = display.get("refreshHz")
    if (
        isinstance(refresh_hz, bool)
        or not isinstance(refresh_hz, (int, float))
        or not math.isfinite(refresh_hz)
        or refresh_hz <= 0
    ):
        _fail(f"{source}: display.refreshHz must be a positive finite number")

    elapsed_us = _int(report.get("elapsedUs"), f"{source}: elapsedUs", 1)

    preflights = report.get("preflights")
    if not isinstance(preflights, list):
        _fail(f"{source}: missing ordered preflights")
    preflight_phases: list[int] = []
    preflight_revisions: list[int] = []
    for index, preflight in enumerate(preflights):
        if not isinstance(preflight, dict):
            _fail(f"{source}: preflight {index} must be an object")
        preflight_phases.append(
            _int(preflight.get("phase"), f"{source}: preflight[{index}].phase", 0)
        )
        if preflight.get("passed") is not True:
            _fail(f"{source}: preflight phase {preflight_phases[-1]} did not pass")
        preflight_revisions.append(
            _int(
                preflight.get("sourceRevision"),
                f"{source}: preflight[{index}].sourceRevision",
                1,
            )
        )
        source_phase = _int(
            preflight.get("sourcePhase"),
            f"{source}: preflight[{index}].sourcePhase",
            0,
        )
        if source_phase != (preflight_phases[-1] if scrolling else 0):
            _fail(f"{source}: preflight[{index}] has the wrong source phase")
    if preflight_phases != [30, 91]:
        _fail(f"{source}: preflight phases must be ordered [30, 91]")
    if scrolling and any(
        later <= earlier
        for earlier, later in zip(preflight_revisions, preflight_revisions[1:])
    ):
        _fail(f"{source}: moving scene preflights did not refresh the source")

    cycles = report.get("cycles")
    if not isinstance(cycles, list) or not cycles:
        _fail(f"{source}: missing measured cycles")
    previous_revision: int | None = None
    for index, cycle in enumerate(cycles):
        if not isinstance(cycle, dict):
            _fail(f"{source}: cycle[{index}] must be an object")
        phase = _int(cycle.get("phase"), f"{source}: cycle[{index}].phase", 0)
        if phase != index:
            _fail(f"{source}: cycles must have ordered phases 0..N-1")
        revision = _int(
            cycle.get("sourceRevision"),
            f"{source}: cycle[{index}].sourceRevision",
            1,
        )
        source_phase = _int(
            cycle.get("sourcePhase"),
            f"{source}: cycle[{index}].sourcePhase",
            0,
        )
        if source_phase != (phase if scrolling else 0):
            _fail(f"{source}: cycle[{index}] has the wrong source phase")
        if scrolling and previous_revision is not None:
            if revision != previous_revision + 1:
                _fail(
                    f"{source}: moving scene cycle[{index}] did not refresh the source"
                )
        previous_revision = revision
        for key in CYCLE_STAGES:
            minimum = 1 if key == "cycleUs" else 0
            _int(cycle.get(key), f"{source}: cycle[{index}].{key}", minimum)

    frames = report.get("frameTimings")
    if not isinstance(frames, list) or not frames:
        _fail(f"{source}: missing frame timings")
    for index, frame in enumerate(frames):
        if not isinstance(frame, dict):
            _fail(f"{source}: frameTimings[{index}] must be an object")
        for key in RASTER_STAGES:
            _int(frame.get(key), f"{source}: frameTimings[{index}].{key}", 0)

    period_us = 1_000_000.0 / float(refresh_hz)
    one_period_us = period_us * (1.0 + jitter)
    two_periods_us = period_us * 2.0 * (1.0 + jitter)

    def exceed(threshold_us: float) -> dict[str, Any]:
        count = sum(1 for cycle in cycles if cycle["cycleUs"] > threshold_us)
        return {
            "thresholdUs": _round(threshold_us),
            "count": count,
            "fraction": _round(count / len(cycles), 6),
        }

    cycle_p50, cycle_p95 = _stage_stats(cycles)
    raster_p50, raster_p95 = _raster_stats(frames)
    return {
        "file": source,
        "case": case,
        "mode": mode,
        "quality": quality,
        "scrolling": scrolling,
        "displayRefreshHz": float(refresh_hz),
        "displayPeriodUs": _round(period_us),
        "cycle": {
            "samples": len(cycles),
            "p50Us": cycle_p50,
            "p95Us": cycle_p95,
            "committedPhasesPerSecond": _round(
                len(cycles) * 1_000_000.0 / elapsed_us
            ),
            "exceedOneDisplayPeriod": exceed(one_period_us),
            "exceedTwoDisplayPeriods": exceed(two_periods_us),
        },
        "raster": {
            "samples": len(frames),
            "p50Us": raster_p50,
            "p95Us": raster_p95,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", nargs="+", type=Path, help="raw report JSON files")
    parser.add_argument(
        "--jitter",
        type=float,
        default=DEFAULT_JITTER,
        help="allowed display-period jitter fraction (default: 0.05)",
    )
    args = parser.parse_args(argv)
    if not math.isfinite(args.jitter) or not 0.0 <= args.jitter < 1.0:
        parser.error("--jitter must be in [0, 1)")
    try:
        runs = [
            analyze_report(
                json.loads(path.read_text(encoding="utf-8")),
                source=str(path),
                jitter=args.jitter,
            )
            for path in args.reports
        ]
    except (OSError, json.JSONDecodeError, ValueError) as error:
        print(json.dumps({"error": str(error)}, separators=(",", ":")), file=sys.stderr)
        return 2
    print(
        json.dumps(
            {
                "schema": SCHEMA,
                "jitterFraction": args.jitter,
                "runs": runs,
                "limitations": LIMITATIONS,
            },
            separators=(",", ":"),
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
