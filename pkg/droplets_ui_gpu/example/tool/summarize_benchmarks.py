"""Summarize completed raw production benchmark Profile reports.

Usage: python3 summarize_benchmarks.py [--json | --markdown] PATH [PATH ...]

Each PATH is a directory containing raw report JSON files or is an individual
raw report JSON file. Reports are validated with analyze_cycles.py: they must
be completed, fixed-quality (non-auto), non-widget Profile reports with
ordered preflights, consistent source revisions, nonempty cycles/frame timings
and valid RSS samples. Reports are grouped by (case, mode); metrics are the
median across trials of each trial's nearest-rank p50/p95 values, and the
median committed phase rate. Optional sibling *-gate.json and
*-source-gate.json files are read when present and their worst RGB/alpha
values and pass/fail status are reported.

Invalid, incomplete, corrupt or mismatched inputs fail closed with exit code 2.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import statistics
import sys
from pathlib import Path
from typing import Any

TOOL_DIR = Path(__file__).resolve().parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import analyze_cycles as analyzer  # noqa: E402

SCHEMA = 1
CYCLE_STAGES = analyzer.CYCLE_STAGES
RASTER_STAGES = analyzer.RASTER_STAGES
METRICS = CYCLE_STAGES + RASTER_STAGES + ("rssBytes",)
MODE_ORDER = ("baseline", "explicit", "gpu", "atlas")
REPORT_NAME = re.compile(
    r"^(?P<case>[A-Za-z][A-Za-z0-9_]*)-"
    r"(?P<mode>baseline|explicit|gpu|atlas|widget)"
    r"(?:-(?P<trial>[0-9]+))?\.json$"
)
LIMITATIONS = list(analyzer.LIMITATIONS) + [
    "reported group medians are medians across trials of each trial's nearest-rank p50/p95 "
    "values; committedPhasesPerSecond is the median of each trial's committed phase rate",
    "speedup ratios divide group medians (or committed phase rates) and are descriptive only, "
    "not significance tests, rankings, matched-cohort proof or hardware GPU measurements",
    "optional optical gate siblings cover only the two sampled preflight phases and are not "
    "all-frame or upstream fidelity proof",
]
SPEEDUP_DEFINITIONS = {
    "gpuToAtlas": "median p95 gpuRenderUs (gpu) / median p95 gpuRenderUs (atlas); "
    "> 1 means atlas is faster",
    "explicitToAtlas": "median p95 cycleUs or rasterUs (explicit) / same atlas median; "
    "> 1 means atlas is faster",
    "multiToDirectPhaseRate": "median committedPhasesPerSecond (direct) / same multi; "
    "> 1 means direct has a higher committed phase rate",
    "multiToPipelinedPhaseRate": "median committedPhasesPerSecond (pipelined) / same multi; "
    "> 1 means pipelined has a higher committed phase rate",
    "multiToZeroCopyPhaseRate": "median committedPhasesPerSecond (zeroCopy) / same multi; "
    "> 1 means zeroCopy has a higher committed phase rate",
}


def _fail(message: str) -> None:
    raise ValueError(message)


def _int(value: Any, name: str, minimum: int = 0) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < minimum:
        _fail(f"{name} must be an integer >= {minimum}")
    return value


def _nonneg_number(value: Any, name: str) -> float:
    if (
        isinstance(value, bool)
        or not isinstance(value, (int, float))
        or not math.isfinite(value)
        or value < 0
    ):
        _fail(f"{name} must be a finite number >= 0")
    return value


def _positive_number(value: Any, name: str) -> float:
    number = _nonneg_number(value, name)
    if number <= 0:
        _fail(f"{name} must be a positive finite number")
    return number


def _percentile(sorted_values: list[int], fraction: float) -> int:
    # Match the benchmark and analyze_cycles nearest-rank percentile.
    return sorted_values[math.ceil(len(sorted_values) * fraction) - 1]


def _stats(samples: list[int]) -> dict[str, int]:
    ordered = sorted(samples)
    return {"p50Us": _percentile(ordered, 0.5), "p95Us": _percentile(ordered, 0.95)}


def _median(values: list[float]) -> float:
    return round(float(statistics.median(values)), 3)


def _ratio(numerator: Any, denominator: Any) -> float | None:
    if numerator is None or denominator is None:
        return None
    if denominator <= 0:
        return None
    return round(float(numerator) / float(denominator), 3)


def _load_json(path: Path) -> Any:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as error:
        _fail(f"{path}: cannot read JSON: {error}")
    try:
        return json.loads(text)
    except json.JSONDecodeError as error:
        _fail(f"{path}: invalid JSON: {error}")


def _rss_stats(report: dict[str, Any], source: str) -> dict[str, int]:
    rss = report.get("rss")
    if not isinstance(rss, list) or not rss:
        _fail(f"{source}: missing rss samples")
    samples: list[int] = []
    previous_phase = -1
    for index, entry in enumerate(rss):
        if not isinstance(entry, dict):
            _fail(f"{source}: rss[{index}] must be an object")
        phase = _int(entry.get("phase"), f"{source}: rss[{index}].phase", 0)
        if phase < previous_phase:
            _fail(f"{source}: rss[{index}].phase must be ordered")
        previous_phase = phase
        samples.append(_int(entry.get("bytes"), f"{source}: rss[{index}].bytes", 1))
    return _stats(samples)


def _measure_report(report: Any, source: str) -> dict[str, Any]:
    if not isinstance(report, dict):
        _fail(f"{source}: report must be a JSON object")
    try:
        analysis = analyzer.analyze_report(report, source=source)
    except ValueError as error:
        raise ValueError(str(error)) from error
    rss = _rss_stats(report, source)
    p50: dict[str, int] = {}
    p95: dict[str, int] = {}
    for key in METRICS:
        if key in CYCLE_STAGES:
            p50[key] = analysis["cycle"]["p50Us"][key]
            p95[key] = analysis["cycle"]["p95Us"][key]
        elif key in RASTER_STAGES:
            p50[key] = analysis["raster"]["p50Us"][key]
            p95[key] = analysis["raster"]["p95Us"][key]
        else:
            p50[key] = rss["p50Us"]
            p95[key] = rss["p95Us"]
    elapsed_us = report["elapsedUs"]
    phases_per_second = len(report["cycles"]) * 1_000_000.0 / float(elapsed_us)
    return {
        "case": analysis["case"],
        "mode": analysis["mode"],
        "quality": analysis["quality"],
        "displayRefreshHz": analysis["displayRefreshHz"],
        "p50": p50,
        "p95": p95,
        "committedPhasesPerSecond": phases_per_second,
    }


def _discover(inputs: list[str | Path]) -> list[Path]:
    report_paths: list[Path] = []
    seen: set[Path] = set()
    for raw in inputs:
        path = Path(raw)
        if not path.exists():
            _fail(f"{path}: path does not exist")
        if path.is_dir():
            candidates = [
                entry
                for entry in sorted(path.iterdir(), key=lambda item: item.name)
                if entry.is_file() and REPORT_NAME.match(entry.name)
            ]
            if not candidates:
                _fail(f"{path}: no raw benchmark report JSON files found")
        elif path.is_file():
            candidates = [path]
        else:
            _fail(f"{path}: not a regular file or directory")
        for candidate in candidates:
            resolved = candidate.resolve()
            if resolved in seen:
                _fail(f"{candidate}: duplicate report input")
            seen.add(resolved)
            report_paths.append(candidate)
    if not report_paths:
        _fail("no raw benchmark reports supplied")
    return report_paths


def _validate_gate_envelope(gate: Any, source: str, kind: str) -> dict[str, Any] | None:
    if not isinstance(gate, dict):
        _fail(f"{source}: {kind} gate must be a JSON object")
    if "error" in gate:
        error = gate.get("error")
        if (
            gate.get("passed") is not False
            or not isinstance(error, str)
            or not error
            or "phases" in gate
        ):
            _fail(f"{source}: invalid failed {kind} gate output")
        return {"passed": False, "error": error}
    passed = gate.get("passed")
    if not isinstance(passed, bool):
        _fail(f"{source}: {kind} gate.passed must be a boolean")
    phases = gate.get("phases")
    if not isinstance(phases, list) or len(phases) != 2:
        _fail(f"{source}: {kind} gate must contain exactly two ordered phases")
    for index, expected_phase in enumerate((30, 91)):
        phase = phases[index]
        if not isinstance(phase, dict):
            _fail(f"{source}: {kind} gate phase {expected_phase} must be an object")
        number = _int(
            phase.get("phase"),
            f"{source}: {kind} gate phases[{index}].phase",
            0,
        )
        if number != expected_phase:
            _fail(f"{source}: {kind} gate phases must be ordered [30, 91]")
        if not isinstance(phase.get("passed"), bool):
            _fail(f"{source}: {kind} gate phase {expected_phase}.passed must be a boolean")
    return None


def _load_production_gate(path: Path, report: dict[str, Any]) -> dict[str, Any]:
    source = str(path)
    gate = _load_json(path)
    failed = _validate_gate_envelope(gate, source, "production")
    if failed is not None:
        return {
            "kind": "production",
            "file": source,
            "passed": False,
            "rgbMae": None,
            "rgbP95": None,
            "alphaMax": None,
            "error": failed["error"],
        }
    if gate.get("case") != report["case"]:
        _fail(f"{source}: production gate case does not match report")
    if gate.get("quality") != report["quality"]:
        _fail(f"{source}: production gate quality does not match report")
    if gate.get("transport") != report["mode"]:
        _fail(f"{source}: production gate transport does not match report mode")
    worst: dict[str, Any] = {"rgbMae": None, "rgbP95": None, "alphaMax": None}
    all_passed = True
    for index, phase in enumerate(gate["phases"]):
        phase_passed = phase["passed"]
        all_passed = all_passed and phase_passed
        for key in ("rgbMae", "rgbP95", "alphaMax"):
            value = _nonneg_number(
                phase.get(key),
                f"{source}: production gate phases[{index}].{key}",
            )
            previous = worst[key]
            worst[key] = value if previous is None else max(previous, value)
    if gate["passed"] != all_passed:
        _fail(f"{source}: production gate passed flag disagrees with its phases")
    return {
        "kind": "production",
        "file": source,
        "passed": gate["passed"],
        "rgbMae": worst["rgbMae"],
        "rgbP95": worst["rgbP95"],
        "alphaMax": worst["alphaMax"],
    }


def _load_source_gate(path: Path, report: dict[str, Any]) -> dict[str, Any]:
    source = str(path)
    gate = _load_json(path)
    failed = _validate_gate_envelope(gate, source, "source")
    if failed is not None:
        return {
            "kind": "source",
            "file": source,
            "passed": False,
            "rgbMae": None,
            "rgbP95": None,
            "alphaMax": None,
            "error": failed["error"],
        }
    if gate.get("quality") != report["quality"]:
        _fail(f"{source}: source gate quality does not match report")
    if gate.get("mode") != report["mode"]:
        _fail(f"{source}: source gate mode does not match report")
    cases = gate.get("cases")
    if (
        not isinstance(cases, list)
        or len(cases) != 2
        or not all(isinstance(item, str) and item for item in cases)
        or cases[0] == cases[1]
        or report["case"] not in cases
    ):
        _fail(f"{source}: source gate cases do not match report case")
    _positive_number(gate.get("dpr"), f"{source}: source gate dpr")
    all_passed = True
    is_zero_copy = cases[1] == "zeroCopy"
    worst: dict[str, Any] = {"rgbMae": None, "rgbP95": None, "alphaMax": None}
    for index, phase in enumerate(gate["phases"]):
        phase_passed = phase["passed"]
        all_passed = all_passed and phase_passed
        for flag in (
            "sourceIdentical",
            "noEffectIdentical",
            "outputIdentical",
            "sourceFresh",
        ):
            if flag in phase:
                if not isinstance(phase[flag], bool):
                    _fail(
                        f"{source}: source gate phases[{index}].{flag} must be a boolean"
                    )
                if (
                    phase_passed
                    and phase[flag] is not True
                    and not (is_zero_copy and flag == "outputIdentical")
                ):
                    _fail(
                        f"{source}: source gate phases[{index}] passed with {flag} false"
                    )
        if is_zero_copy and phase_passed:
            mae = _nonneg_number(
                phase.get("outputRgbMae"),
                f"{source}: source gate phases[{index}].outputRgbMae",
            )
            p95 = _nonneg_number(
                phase.get("outputRgbP95"),
                f"{source}: source gate phases[{index}].outputRgbP95",
            )
            alpha_max = _nonneg_number(
                phase.get("outputAlphaMax"),
                f"{source}: source gate phases[{index}].outputAlphaMax",
            )
            if mae > 1.0 or p95 > 1 or alpha_max != 0:
                _fail(
                    f"{source}: zeroCopy source gate phases[{index}] passed outside tolerance"
                )
            for out_key, val in (
                ("rgbMae", mae),
                ("rgbP95", p95),
                ("alphaMax", alpha_max),
            ):
                previous = worst[out_key]
                worst[out_key] = val if previous is None else max(previous, val)
    if gate["passed"] != all_passed:
        _fail(f"{source}: source gate passed flag disagrees with its phases")
    return {
        "kind": "source",
        "file": source,
        "passed": gate["passed"],
        "rgbMae": worst["rgbMae"],
        "rgbP95": worst["rgbP95"],
        "alphaMax": worst["alphaMax"],
    }


def _read_sibling_gates(path: Path, report: dict[str, Any]) -> list[dict[str, Any]]:
    if not path.name.endswith(".json"):
        return []
    stem = path.name[: -len(".json")]
    records: list[dict[str, Any]] = []
    production_path = path.with_name(stem + "-gate.json")
    source_path = path.with_name(stem + "-source-gate.json")
    if production_path.exists():
        if not production_path.is_file():
            _fail(f"{production_path}: production gate is not a regular file")
        records.append(_load_production_gate(production_path, report))
    if source_path.exists():
        if not source_path.is_file():
            _fail(f"{source_path}: source gate is not a regular file")
        records.append(_load_source_gate(source_path, report))
    return records


def _aggregate_gates(records: list[dict[str, Any]]) -> dict[str, Any]:
    if not records:
        return {
            "status": "absent",
            "passed": None,
            "rgbMae": None,
            "rgbP95": None,
            "alphaMax": None,
            "productionGates": 0,
            "sourceGates": 0,
            "failedGates": [],
        }
    production = [record for record in records if record["kind"] == "production"]
    source = [record for record in records if record["kind"] == "source"]

    def worst(key: str) -> Any:
        values = [record[key] for record in production if record[key] is not None]
        return max(values) if values else None

    passed = all(record["passed"] for record in records)
    failed_gates = []
    for record in records:
        if record["passed"]:
            continue
        entry = {"file": record["file"], "kind": record["kind"]}
        if record.get("error"):
            entry["error"] = record["error"]
        failed_gates.append(entry)
    return {
        "status": "pass" if passed else "fail",
        "passed": passed,
        "rgbMae": worst("rgbMae"),
        "rgbP95": worst("rgbP95"),
        "alphaMax": worst("alphaMax"),
        "productionGates": len(production),
        "sourceGates": len(source),
        "failedGates": failed_gates,
    }


def _speedups(groups: list[dict[str, Any]]) -> dict[str, Any]:
    index = {(group["case"], group["mode"]): group for group in groups}
    cases = sorted({group["case"] for group in groups})
    gpu_to_atlas: list[dict[str, Any]] = []
    explicit_to_atlas: list[dict[str, Any]] = []
    for case in cases:
        gpu = index.get((case, "gpu"))
        atlas = index.get((case, "atlas"))
        explicit = index.get((case, "explicit"))
        if gpu is not None and atlas is not None:
            gpu_value = gpu["metrics"]["medianOfP95"]["gpuRenderUs"]
            atlas_value = atlas["metrics"]["medianOfP95"]["gpuRenderUs"]
            gpu_to_atlas.append(
                {
                    "case": case,
                    "gpuGpuRenderUsP95": gpu_value,
                    "atlasGpuRenderUsP95": atlas_value,
                    "speedup": _ratio(gpu_value, atlas_value),
                }
            )
        if explicit is not None and atlas is not None:
            explicit_cycle = explicit["metrics"]["medianOfP95"]["cycleUs"]
            atlas_cycle = atlas["metrics"]["medianOfP95"]["cycleUs"]
            explicit_raster = explicit["metrics"]["medianOfP95"]["rasterUs"]
            atlas_raster = atlas["metrics"]["medianOfP95"]["rasterUs"]
            explicit_to_atlas.append(
                {
                    "case": case,
                    "explicitCycleP95": explicit_cycle,
                    "atlasCycleP95": atlas_cycle,
                    "cycleP95Ratio": _ratio(explicit_cycle, atlas_cycle),
                    "explicitRasterP95": explicit_raster,
                    "atlasRasterP95": atlas_raster,
                    "rasterP95Ratio": _ratio(explicit_raster, atlas_raster),
                }
            )

    multi_to_direct: list[dict[str, Any]] = []
    multi_to_pipelined: list[dict[str, Any]] = []
    multi_to_zero_copy: list[dict[str, Any]] = []
    for target_case, target_list in (
        ("direct", multi_to_direct),
        ("pipelined", multi_to_pipelined),
        ("zeroCopy", multi_to_zero_copy),
    ):
        for mode in MODE_ORDER:
            multi = index.get(("multi", mode))
            target = index.get((target_case, mode))
            if multi is None or target is None:
                continue
            multi_rate = multi["metrics"]["committedPhasesPerSecond"]
            target_rate = target["metrics"]["committedPhasesPerSecond"]
            target_list.append(
                {
                    "mode": mode,
                    "multiCommittedPhasesPerSecond": multi_rate,
                    f"{target_case}CommittedPhasesPerSecond": target_rate,
                    "speedup": _ratio(target_rate, multi_rate),
                }
            )
    return {
        "gpuToAtlas": gpu_to_atlas,
        "explicitToAtlas": explicit_to_atlas,
        "multiToDirectPhaseRate": multi_to_direct,
        "multiToPipelinedPhaseRate": multi_to_pipelined,
        "multiToZeroCopyPhaseRate": multi_to_zero_copy,
        "definitions": dict(SPEEDUP_DEFINITIONS),
    }


def build_summary(inputs: list[str | Path]) -> dict[str, Any]:
    """Validate all reports and gates under inputs and build one summary."""
    paths = _discover(inputs)
    measured: list[dict[str, Any]] = []
    for path in paths:
        report = _load_json(path)
        if not isinstance(report, dict):
            _fail(f"{path}: report must be a JSON object")
        metric = _measure_report(report, str(path))
        match = REPORT_NAME.match(path.name)
        trial: int | None = None
        if match is not None:
            file_case = match.group("case")
            file_mode = match.group("mode")
            trial_text = match.group("trial")
            trial = int(trial_text) if trial_text is not None else None
            if metric["case"] != file_case or metric["mode"] != file_mode:
                _fail(
                    f"{path}: filename case/mode is {file_case}/{file_mode} "
                    f"but report is {metric['case']}/{metric['mode']}"
                )
        gates = _read_sibling_gates(path, report)
        measured.append(
            {
                "path": path,
                "trial": trial,
                "metric": metric,
                "gates": gates,
            }
        )

    qualities = sorted({item["metric"]["quality"] for item in measured})
    if len(qualities) != 1:
        _fail("mixed fixed qualities in one summary: " + ", ".join(qualities))
    refreshes = {item["metric"]["displayRefreshHz"] for item in measured}
    if len(refreshes) != 1:
        _fail("mixed display refresh rates in one summary")

    grouped: dict[tuple[str, str], list[dict[str, Any]]] = {}
    for item in measured:
        key = (item["metric"]["case"], item["metric"]["mode"])
        grouped.setdefault(key, []).append(item)

    def group_order(key: tuple[str, str]) -> tuple[str, int, str]:
        mode = key[1]
        rank = MODE_ORDER.index(mode) if mode in MODE_ORDER else len(MODE_ORDER)
        return (key[0], rank, mode)

    groups: list[dict[str, Any]] = []
    for case, mode in sorted(grouped, key=group_order):
        items = grouped[(case, mode)]
        trials = [item["trial"] for item in items]
        unsuffixed = [trial for trial in trials if trial is None]
        numbered = [trial for trial in trials if trial is not None]
        if unsuffixed and numbered:
            _fail(
                f"{case}/{mode}: cannot mix single-trial and numbered trial reports"
            )
        if len(set(trials)) != len(trials):
            _fail(f"{case}/{mode}: duplicate trial report")
        items = sorted(
            items,
            key=lambda item: -1 if item["trial"] is None else item["trial"],
        )
        median_p50 = {
            key: _median([item["metric"]["p50"][key] for item in items])
            for key in METRICS
        }
        median_p95 = {
            key: _median([item["metric"]["p95"][key] for item in items])
            for key in METRICS
        }
        gate_records = [
            record for item in items for record in item["gates"]
        ]
        groups.append(
            {
                "case": case,
                "mode": mode,
                "quality": items[0]["metric"]["quality"],
                "displayRefreshHz": items[0]["metric"]["displayRefreshHz"],
                "trials": len(items),
                "files": [str(item["path"]) for item in items],
                "metrics": {
                    "medianOfP50": median_p50,
                    "medianOfP95": median_p95,
                    "committedPhasesPerSecond": _median(
                        [
                            item["metric"]["committedPhasesPerSecond"]
                            for item in items
                        ]
                    ),
                },
                "gate": _aggregate_gates(gate_records),
                "gateRecords": gate_records,
            }
        )

    return {
        "schema": SCHEMA,
        "quality": qualities[0],
        "displayRefreshHz": next(iter(refreshes)),
        "reports": len(measured),
        "groups": groups,
        "speedups": _speedups(groups),
        "limitations": list(LIMITATIONS),
    }


def _fmt(value: Any, digits: int = 3) -> str:
    if value is None:
        return "—"
    number = float(value)
    if abs(number - round(number)) < 1e-9:
        return str(int(round(number)))
    return f"{number:.{digits}f}".rstrip("0").rstrip(".")


def _fmt_ratio(value: Any) -> str:
    if value is None:
        return "n/a"
    return f"{_fmt(value, 3)}×"


def render_markdown(summary: dict[str, Any]) -> str:
    """Render a human-readable Markdown summary with explicit caveats."""
    lines: list[str] = [
        "# Liquid UI GPU benchmark summary",
        "",
        f"- Reports: {summary['reports']}",
        f"- Case/mode groups: {len(summary['groups'])}",
        f"- Fixed quality: {summary['quality']}",
        f"- Display refresh: {_fmt(summary['displayRefreshHz'], 3)} Hz",
        "",
        "## Cycle stage medians (microseconds)",
        "",
        "Cells show the median across trials of each trial's nearest-rank p50 / p95 values.",
        "",
        "| Case | Mode | Trials | scrollStageUs p50 / p95 | captureUs p50 / p95 "
        "| gpuRenderUs p50 / p95 | compositionUiUs p50 / p95 | cycleUs p50 / p95 |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for group in summary["groups"]:
        p50 = group["metrics"]["medianOfP50"]
        p95 = group["metrics"]["medianOfP95"]
        cells = [
            group["case"],
            group["mode"],
            str(group["trials"]),
        ]
        for key in CYCLE_STAGES:
            cells.append(f"{_fmt(p50[key])} / {_fmt(p95[key])}")
        lines.append("| " + " | ".join(cells) + " |")

    lines.extend(
        [
            "",
            "## Raster, memory, and throughput medians",
            "",
            "| Case | Mode | buildUs p50 / p95 | rasterUs p50 / p95 | totalUs p50 / p95 "
            "| rssBytes p50 / p95 | committedPhasesPerSecond (median) |",
            "| --- | --- | ---: | ---: | ---: | ---: | ---: |",
        ]
    )
    for group in summary["groups"]:
        p50 = group["metrics"]["medianOfP50"]
        p95 = group["metrics"]["medianOfP95"]
        cells = [
            group["case"],
            group["mode"],
        ]
        for key in RASTER_STAGES + ("rssBytes",):
            cells.append(f"{_fmt(p50[key])} / {_fmt(p95[key])}")
        cells.append(_fmt(group["metrics"]["committedPhasesPerSecond"]))
        lines.append("| " + " | ".join(cells) + " |")

    lines.extend(
        [
            "",
            "## Optical gates (optional sibling reports)",
            "",
            "Worst values are maxima across all trial sibling gates present; a missing gate "
            "is not proof of optical equivalence.",
            "",
            "| Case | Mode | Production gates | Source gates | rgbMae (worst) | rgbP95 (worst) "
            "| alphaMax (worst) | Status |",
            "| --- | --- | ---: | ---: | ---: | ---: | ---: | --- |",
        ]
    )
    failed_records: list[tuple[str, str, dict[str, Any]]] = []
    for group in summary["groups"]:
        gate = group["gate"]
        if gate["passed"] is None:
            status = "—"
        else:
            status = "PASS" if gate["passed"] else "FAIL"
        cells = [
            group["case"],
            group["mode"],
            str(gate["productionGates"]),
            str(gate["sourceGates"]),
            _fmt(gate["rgbMae"], 6),
            _fmt(gate["rgbP95"]),
            _fmt(gate["alphaMax"]),
            status,
        ]
        lines.append("| " + " | ".join(cells) + " |")
        for record in group["gateRecords"]:
            if not record["passed"]:
                failed_records.append((group["case"], group["mode"], record))
    if failed_records:
        lines.extend(["", "Failed gate records:", ""])
        for case, mode, record in failed_records:
            detail = f": {record['error']}" if record.get("error") else ""
            lines.append(
                f"- {case}/{mode} — {record['kind']} gate `{record['file']}`{detail}"
            )

    lines.extend(["", "## Explicit speedup ratios", ""])
    speedups = summary["speedups"]
    if not any(
        speedups[key]
        for key in (
            "gpuToAtlas",
            "explicitToAtlas",
            "multiToDirectPhaseRate",
            "multiToPipelinedPhaseRate",
            "multiToZeroCopyPhaseRate",
        )
    ):
        lines.append("No speedup ratios could be computed from the supplied groups.")
    else:
        lines.extend(
            [
                "Ratios use median-of-p95 group values or committed phase rates as noted. "
                "They are descriptive ratios only, not significance tests.",
                "",
                "| Comparison | Case / Mode | Ratio | Basis |",
                "| --- | --- | ---: | --- |",
            ]
        )
        for entry in speedups["gpuToAtlas"]:
            lines.append(
                "| GPU -> atlas GPU stage (p95) | "
                f"{entry['case']} | {_fmt_ratio(entry['speedup'])} | "
                f"gpu {_fmt(entry['gpuGpuRenderUsP95'])} us / "
                f"atlas {_fmt(entry['atlasGpuRenderUsP95'])} us |"
            )
        for entry in speedups["explicitToAtlas"]:
            basis = (
                f"explicit {_fmt(entry['explicitRasterP95'])} us / "
                f"atlas {_fmt(entry['atlasRasterP95'])} us"
            )
            lines.append(
                f"| explicit -> atlas raster (p95) | {entry['case']} | "
                f"{_fmt_ratio(entry['rasterP95Ratio'])} | {basis} |"
            )
            basis = (
                f"explicit {_fmt(entry['explicitCycleP95'])} us / "
                f"atlas {_fmt(entry['atlasCycleP95'])} us"
            )
            lines.append(
                f"| explicit -> atlas cycle (p95) | {entry['case']} | "
                f"{_fmt_ratio(entry['cycleP95Ratio'])} | {basis} |"
            )
        for entry in speedups["multiToDirectPhaseRate"]:
            lines.append(
                f"| multi -> direct phase rate | direct/{entry['mode']} | "
                f"{_fmt_ratio(entry['speedup'])} | "
                f"direct {_fmt(entry['directCommittedPhasesPerSecond'])} phases/s / "
                f"multi {_fmt(entry['multiCommittedPhasesPerSecond'])} phases/s |"
            )
        for entry in speedups["multiToPipelinedPhaseRate"]:
            lines.append(
                f"| multi -> pipelined phase rate | pipelined/{entry['mode']} | "
                f"{_fmt_ratio(entry['speedup'])} | "
                f"pipelined {_fmt(entry['pipelinedCommittedPhasesPerSecond'])} phases/s / "
                f"multi {_fmt(entry['multiCommittedPhasesPerSecond'])} phases/s |"
            )
        for entry in speedups["multiToZeroCopyPhaseRate"]:
            lines.append(
                f"| multi -> zeroCopy phase rate | zeroCopy/{entry['mode']} | "
                f"{_fmt_ratio(entry['speedup'])} | "
                f"zeroCopy {_fmt(entry['zeroCopyCommittedPhasesPerSecond'])} phases/s / "
                f"multi {_fmt(entry['multiCommittedPhasesPerSecond'])} phases/s |"
            )

    lines.extend(["", "## Caveats", ""])
    for limitation in summary["limitations"]:
        lines.append(f"- {limitation}")
    lines.append("")
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "paths",
        nargs="+",
        help="directories of raw report JSON files or individual raw report JSON files",
    )
    output = parser.add_mutually_exclusive_group()
    output.add_argument(
        "--json",
        action="store_true",
        help="emit the machine-readable JSON summary",
    )
    output.add_argument(
        "--markdown",
        action="store_true",
        help="emit the Markdown summary (default)",
    )
    args = parser.parse_args(argv)
    try:
        summary = build_summary(args.paths)
    except (OSError, json.JSONDecodeError, ValueError) as error:
        print(json.dumps({"error": str(error)}, separators=(",", ":")), file=sys.stderr)
        return 2
    if args.json:
        print(json.dumps(summary, separators=(",", ":")))
    else:
        print(render_markdown(summary), end="")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
