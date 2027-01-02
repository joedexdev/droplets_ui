import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import summarize_benchmarks as summary  # noqa: E402


def make_report(
    *,
    case="multi",
    mode="atlas",
    quality="reference",
    refresh_hz=60.0,
    scrolling=True,
    elapsed_us=4_000_000,
    scroll=(100, 200, 300, 400),
    capture=(10, 20, 30, 40),
    gpu=(500, 600, 700, 800),
    comp=(1, 2, 3, 4),
    cycle=(10_000, 20_000, 30_000, 40_000),
    build=(100, 200),
    raster=(500, 800),
    total=(700, 1100),
    rss_bytes=(1000, 2000, 3000),
    rss_phases=None,
):
    cycle_count = len(cycle)
    for values in (scroll, capture, gpu, comp):
        assert len(values) == cycle_count
    frame_count = len(build)
    assert len(raster) == frame_count and len(total) == frame_count
    if rss_phases is None:
        rss_phases = tuple(30 * index for index in range(len(rss_bytes)))
    assert len(rss_phases) == len(rss_bytes)

    cycles = [
        {
            "phase": phase,
            "sourceRevision": 10 + phase,
            "sourcePhase": phase if scrolling else 0,
            "scrollStageUs": scroll[phase],
            "captureUs": capture[phase],
            "gpuRenderUs": gpu[phase],
            "compositionUiUs": comp[phase],
            "cycleUs": cycle[phase],
        }
        for phase in range(cycle_count)
    ]
    frames = [
        {
            "buildUs": build[index],
            "rasterUs": raster[index],
            "totalUs": total[index],
        }
        for index in range(frame_count)
    ]
    rss = [
        {"phase": phase, "bytes": value}
        for phase, value in zip(rss_phases, rss_bytes)
    ]
    return {
        "status": "completed",
        "profile": True,
        "quality": quality,
        "mode": mode,
        "case": case,
        "elapsedUs": elapsed_us,
        "display": {"refreshHz": refresh_hz},
        "scene": {
            "scrolling": scrolling,
            "widgetDiagnostic": False,
        },
        "preflights": [
            {
                "phase": 30,
                "passed": True,
                "sourcePhase": 30 if scrolling else 0,
                "sourceRevision": 2,
            },
            {
                "phase": 91,
                "passed": True,
                "sourcePhase": 91 if scrolling else 0,
                "sourceRevision": 3,
            },
        ],
        "cycles": cycles,
        "frameTimings": frames,
        "rss": rss,
    }


def production_gate(case, mode, quality="reference", phases=None, passed=None):
    if phases is None:
        phases = [
            {
                "phase": 30,
                "rgbMae": 0.5,
                "rgbP95": 3,
                "alphaMax": 0,
                "passed": True,
            },
            {
                "phase": 91,
                "rgbMae": 0.25,
                "rgbP95": 7,
                "alphaMax": 1,
                "passed": True,
            },
        ]
    if passed is None:
        passed = all(phase["passed"] for phase in phases)
    return {
        "case": case,
        "quality": quality,
        "transport": mode,
        "phases": phases,
        "passed": passed,
        "note": "test gate",
    }


def source_gate(case, mode, quality="reference", passed=True):
    phases = [
        {
            "phase": phase,
            "sourceIdentical": passed,
            "noEffectIdentical": passed,
            "outputIdentical": passed,
            "sourceFresh": passed,
            "passed": passed,
        }
        for phase in (30, 91)
    ]
    return {
        "cases": ["multi", case],
        "mode": mode,
        "quality": quality,
        "dpr": 1.5,
        "phases": phases,
        "passed": passed,
        "note": "test source gate",
    }


def zero_copy_source_gate(mode="atlas", passed=True):
    phases = [
        {
            "phase": phase,
            "sourceIdentical": True,
            "noEffectIdentical": True,
            "outputIdentical": False,
            "sourceFresh": True,
            "outputRgbMae": 0.05,
            "outputRgbP95": 0,
            "outputAlphaMax": 0,
            "passed": True,
        }
        for phase in (30, 91)
    ]
    return {
        "cases": ["multi", "zeroCopy"],
        "mode": mode,
        "quality": "reference",
        "dpr": 1.5,
        "phases": phases,
        "passed": passed,
        "note": "test zeroCopy source gate",
    }


class SummarizeBenchmarksTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.root = Path(self._tmp.name)
        self.counter = 0

    def new_dir(self):
        self.counter += 1
        directory = self.root / f"case-{self.counter}"
        directory.mkdir()
        return directory

    def write_report(self, directory, name, report):
        path = directory / name
        path.write_text(json.dumps(report), encoding="utf-8")
        return path

    def write_json(self, path, payload):
        path.write_text(json.dumps(payload), encoding="utf-8")
        return path

    def group(self, result, case, mode):
        for group in result["groups"]:
            if group["case"] == case and group["mode"] == mode:
                return group
        self.fail(f"missing group {case}/{mode}")

    def test_single_trial_batch_groups_and_metric_definitions(self):
        directory = self.new_dir()
        self.write_report(directory, "multi-atlas.json", make_report())
        self.write_report(
            directory,
            "multi-baseline.json",
            make_report(mode="baseline", gpu=(0, 0, 0, 0)),
        )

        result = summary.build_summary([directory])

        self.assertEqual(result["schema"], 1)
        self.assertEqual(result["reports"], 2)
        self.assertEqual(result["quality"], "reference")
        self.assertEqual(result["displayRefreshHz"], 60.0)
        self.assertEqual(
            [f"{g['case']}/{g['mode']}" for g in result["groups"]],
            ["multi/baseline", "multi/atlas"],
        )
        group = self.group(result, "multi", "atlas")
        self.assertEqual(group["trials"], 1)
        self.assertEqual(
            group["files"], [str(directory / "multi-atlas.json")]
        )
        self.assertEqual(
            group["metrics"]["medianOfP50"],
            {
                "scrollStageUs": 200,
                "captureUs": 20,
                "gpuRenderUs": 600,
                "compositionUiUs": 2,
                "cycleUs": 20_000,
                "buildUs": 100,
                "rasterUs": 500,
                "totalUs": 700,
                "rssBytes": 2000,
            },
        )
        self.assertEqual(
            group["metrics"]["medianOfP95"],
            {
                "scrollStageUs": 400,
                "captureUs": 40,
                "gpuRenderUs": 800,
                "compositionUiUs": 4,
                "cycleUs": 40_000,
                "buildUs": 200,
                "rasterUs": 800,
                "totalUs": 1100,
                "rssBytes": 3000,
            },
        )
        self.assertEqual(group["metrics"]["committedPhasesPerSecond"], 1.0)
        self.assertEqual(group["gate"]["status"], "absent")
        self.assertIsNone(group["gate"]["passed"])
        baseline = self.group(result, "multi", "baseline")
        self.assertEqual(baseline["metrics"]["medianOfP95"]["gpuRenderUs"], 0)
        limitations = "\n".join(result["limitations"])
        self.assertIn("must not be added together", limitations)
        self.assertIn("not hardware GPU time", limitations)

    def test_multi_trial_numbered_reports_use_medians(self):
        directory = self.new_dir()
        self.write_report(
            directory,
            "multi-gpu-1.json",
            make_report(
                mode="gpu",
                cycle=(1000, 2000, 3000, 4000),
                elapsed_us=2_000_000,
            ),
        )
        self.write_report(
            directory,
            "multi-gpu-2.json",
            make_report(
                mode="gpu",
                cycle=(2000, 4000, 6000, 8000),
                elapsed_us=4_000_000,
            ),
        )
        self.write_report(
            directory,
            "multi-gpu-3.json",
            make_report(
                mode="gpu",
                cycle=(3000, 6000, 9000, 12000),
                elapsed_us=8_000_000,
            ),
        )

        result = summary.build_summary([directory])

        self.assertEqual(result["reports"], 3)
        group = self.group(result, "multi", "gpu")
        self.assertEqual(group["trials"], 3)
        self.assertEqual(group["metrics"]["medianOfP50"]["cycleUs"], 4000)
        self.assertEqual(group["metrics"]["medianOfP95"]["cycleUs"], 8000)
        self.assertEqual(group["metrics"]["committedPhasesPerSecond"], 1.0)
        self.assertEqual(
            [Path(path).name for path in group["files"]],
            ["multi-gpu-1.json", "multi-gpu-2.json", "multi-gpu-3.json"],
        )

    def test_even_trial_median_and_explicit_file_inputs(self):
        directory = self.new_dir()
        first = self.write_report(
            directory,
            "multi-atlas-1.json",
            make_report(
                cycle=(1000, 2000, 3000, 4000),
                elapsed_us=4_000_000,
            ),
        )
        second = self.write_report(
            directory,
            "multi-atlas-2.json",
            make_report(
                cycle=(3000, 6000, 9000, 12000),
                elapsed_us=8_000_000,
            ),
        )

        result = summary.build_summary([first, second])

        group = self.group(result, "multi", "atlas")
        self.assertEqual(group["trials"], 2)
        self.assertEqual(group["metrics"]["medianOfP50"]["cycleUs"], 4000)
        self.assertEqual(group["metrics"]["medianOfP95"]["cycleUs"], 8000)
        self.assertEqual(
            group["metrics"]["committedPhasesPerSecond"], 0.75
        )

    def test_speedup_ratios(self):
        directory = self.new_dir()
        self.write_report(
            directory,
            "multi-gpu.json",
            make_report(
                mode="gpu",
                gpu=(100, 200, 300, 400),
                elapsed_us=4_000_000,
            ),
        )
        self.write_report(
            directory,
            "multi-atlas.json",
            make_report(
                mode="atlas",
                gpu=(50, 100, 150, 200),
                cycle=(40_000, 80_000, 120_000, 160_000),
                raster=(100, 200),
                elapsed_us=4_000_000,
            ),
        )
        self.write_report(
            directory,
            "multi-explicit.json",
            make_report(
                mode="explicit",
                gpu=(0, 0, 0, 0),
                cycle=(80_000, 160_000, 240_000, 320_000),
                raster=(200, 400),
                elapsed_us=4_000_000,
            ),
        )
        self.write_report(
            directory,
            "direct-gpu.json",
            make_report(
                case="direct",
                mode="gpu",
                gpu=(100, 200, 300, 400),
                elapsed_us=1_000_000,
            ),
        )
        self.write_report(
            directory,
            "pipelined-gpu.json",
            make_report(
                case="pipelined",
                mode="gpu",
                gpu=(100, 200, 300, 400),
                elapsed_us=500_000,
            ),
        )

        result = summary.build_summary([directory])
        speedups = result["speedups"]

        gpu_to_atlas = {e["case"]: e for e in speedups["gpuToAtlas"]}
        self.assertEqual(gpu_to_atlas["multi"]["gpuGpuRenderUsP95"], 400)
        self.assertEqual(gpu_to_atlas["multi"]["atlasGpuRenderUsP95"], 200)
        self.assertEqual(gpu_to_atlas["multi"]["speedup"], 2.0)

        explicit = {
            e["case"]: e for e in speedups["explicitToAtlas"]
        }["multi"]
        self.assertEqual(explicit["explicitCycleP95"], 320_000)
        self.assertEqual(explicit["atlasCycleP95"], 160_000)
        self.assertEqual(explicit["cycleP95Ratio"], 2.0)
        self.assertEqual(explicit["rasterP95Ratio"], 2.0)

        direct = {
            e["mode"]: e for e in speedups["multiToDirectPhaseRate"]
        }["gpu"]
        self.assertEqual(direct["multiCommittedPhasesPerSecond"], 1.0)
        self.assertEqual(direct["directCommittedPhasesPerSecond"], 4.0)
        self.assertEqual(direct["speedup"], 4.0)

        pipelined = {
            e["mode"]: e for e in speedups["multiToPipelinedPhaseRate"]
        }["gpu"]
        self.assertEqual(pipelined["pipelinedCommittedPhasesPerSecond"], 8.0)
        self.assertEqual(pipelined["speedup"], 8.0)

    def test_gate_ingestion_reports_worst_metrics_and_status(self):
        directory = self.new_dir()
        self.write_report(
            directory, "multi-atlas.json", make_report(mode="atlas")
        )
        self.write_json(
            directory / "multi-atlas-gate.json",
            production_gate(
                "multi",
                "atlas",
                phases=[
                    {
                        "phase": 30,
                        "rgbMae": 0.5,
                        "rgbP95": 3,
                        "alphaMax": 0,
                        "passed": True,
                    },
                    {
                        "phase": 91,
                        "rgbMae": 0.25,
                        "rgbP95": 7,
                        "alphaMax": 1,
                        "passed": True,
                    },
                ],
            ),
        )
        self.write_report(
            directory, "multi-gpu-1.json", make_report(mode="gpu")
        )
        self.write_report(
            directory, "multi-gpu-2.json", make_report(mode="gpu")
        )
        self.write_json(
            directory / "multi-gpu-1-gate.json",
            production_gate(
                "multi",
                "gpu",
                phases=[
                    {
                        "phase": 30,
                        "rgbMae": 0.2,
                        "rgbP95": 2,
                        "alphaMax": 0,
                        "passed": True,
                    },
                    {
                        "phase": 91,
                        "rgbMae": 0.4,
                        "rgbP95": 5,
                        "alphaMax": 0,
                        "passed": True,
                    },
                ],
            ),
        )
        self.write_json(
            directory / "multi-gpu-2-gate.json",
            production_gate(
                "multi",
                "gpu",
                phases=[
                    {
                        "phase": 30,
                        "rgbMae": 1.5,
                        "rgbP95": 9,
                        "alphaMax": 1,
                        "passed": True,
                    },
                    {
                        "phase": 91,
                        "rgbMae": 0.3,
                        "rgbP95": 4,
                        "alphaMax": 0,
                        "passed": True,
                    },
                ],
            ),
        )
        self.write_report(
            directory,
            "direct-atlas.json",
            make_report(case="direct", mode="atlas"),
        )
        self.write_json(
            directory / "direct-atlas-gate.json",
            production_gate(
                "direct",
                "atlas",
                phases=[
                    {
                        "phase": 30,
                        "rgbMae": 0.1,
                        "rgbP95": 1,
                        "alphaMax": 0,
                        "passed": True,
                    },
                    {
                        "phase": 91,
                        "rgbMae": 2.0,
                        "rgbP95": 11,
                        "alphaMax": 1,
                        "passed": False,
                    },
                ],
            ),
        )
        self.write_report(
            directory,
            "pipelined-atlas.json",
            make_report(case="pipelined", mode="atlas"),
        )
        self.write_json(
            directory / "pipelined-atlas-source-gate.json",
            source_gate("pipelined", "atlas"),
        )
        self.write_report(
            directory,
            "direct-gpu.json",
            make_report(case="direct", mode="gpu"),
        )
        self.write_json(
            directory / "direct-gpu-gate.json",
            {"passed": False, "error": "pixel mismatch"},
        )
        self.write_report(
            directory,
            "direct-explicit.json",
            make_report(case="direct", mode="explicit"),
        )
        self.write_json(
            directory / "direct-explicit-source-gate.json",
            source_gate("direct", "explicit", passed=False),
        )

        result = summary.build_summary([directory])

        multi_atlas = self.group(result, "multi", "atlas")["gate"]
        self.assertEqual(multi_atlas["status"], "pass")
        self.assertTrue(multi_atlas["passed"])
        self.assertEqual(multi_atlas["rgbMae"], 0.5)
        self.assertEqual(multi_atlas["rgbP95"], 7)
        self.assertEqual(multi_atlas["alphaMax"], 1)
        self.assertEqual(multi_atlas["productionGates"], 1)
        self.assertEqual(multi_atlas["sourceGates"], 0)
        self.assertEqual(multi_atlas["failedGates"], [])

        multi_gpu = self.group(result, "multi", "gpu")
        self.assertEqual(multi_gpu["trials"], 2)
        self.assertEqual(multi_gpu["gate"]["productionGates"], 2)
        self.assertEqual(multi_gpu["gate"]["rgbMae"], 1.5)
        self.assertEqual(multi_gpu["gate"]["rgbP95"], 9)
        self.assertEqual(multi_gpu["gate"]["alphaMax"], 1)
        self.assertEqual(multi_gpu["gate"]["status"], "pass")
        self.assertEqual(len(multi_gpu["gateRecords"]), 2)

        direct_atlas = self.group(result, "direct", "atlas")["gate"]
        self.assertEqual(direct_atlas["status"], "fail")
        self.assertFalse(direct_atlas["passed"])
        self.assertEqual(direct_atlas["rgbMae"], 2.0)
        self.assertEqual(direct_atlas["rgbP95"], 11)
        self.assertEqual(direct_atlas["alphaMax"], 1)
        self.assertEqual(len(direct_atlas["failedGates"]), 1)

        pipelined_atlas = self.group(result, "pipelined", "atlas")["gate"]
        self.assertEqual(pipelined_atlas["status"], "pass")
        self.assertTrue(pipelined_atlas["passed"])
        self.assertIsNone(pipelined_atlas["rgbMae"])
        self.assertIsNone(pipelined_atlas["rgbP95"])
        self.assertIsNone(pipelined_atlas["alphaMax"])
        self.assertEqual(pipelined_atlas["productionGates"], 0)
        self.assertEqual(pipelined_atlas["sourceGates"], 1)

        direct_gpu = self.group(result, "direct", "gpu")["gate"]
        self.assertEqual(direct_gpu["status"], "fail")
        self.assertIsNone(direct_gpu["rgbMae"])
        self.assertEqual(direct_gpu["productionGates"], 1)
        self.assertEqual(
            direct_gpu["failedGates"][0]["error"], "pixel mismatch"
        )

        direct_explicit = self.group(result, "direct", "explicit")["gate"]
        self.assertEqual(direct_explicit["status"], "fail")
        self.assertEqual(direct_explicit["sourceGates"], 1)
        self.assertIsNone(direct_explicit["rgbMae"])

    def test_invalid_gate_files_fail_closed(self):
        inconsistent = production_gate(
            "multi",
            "atlas",
            phases=[
                {
                    "phase": 30,
                    "rgbMae": 0.5,
                    "rgbP95": 3,
                    "alphaMax": 0,
                    "passed": True,
                },
                {
                    "phase": 91,
                    "rgbMae": 0.25,
                    "rgbP95": 7,
                    "alphaMax": 1,
                    "passed": False,
                },
            ],
            passed=True,
        )
        missing_metric = production_gate("multi", "atlas")
        del missing_metric["phases"][0]["rgbMae"]
        bad_source = source_gate("direct", "atlas")
        bad_source["cases"] = ["multi", "multi"]
        cases = [
            (
                "corrupt_gate_json",
                "multi-atlas-gate.json",
                "{not json",
            ),
            (
                "wrong_gate_transport",
                "multi-atlas-gate.json",
                json.dumps(production_gate("multi", "gpu")),
            ),
            (
                "inconsistent_gate_passed",
                "multi-atlas-gate.json",
                json.dumps(inconsistent),
            ),
            (
                "missing_gate_metric",
                "multi-atlas-gate.json",
                json.dumps(missing_metric),
            ),
            (
                "bad_source_gate_cases",
                "multi-atlas-source-gate.json",
                json.dumps(bad_source),
            ),
        ]
        for name, gate_name, content in cases:
            with self.subTest(name=name):
                directory = self.new_dir()
                self.write_report(directory, "multi-atlas.json", make_report())
                (directory / gate_name).write_text(content, encoding="utf-8")
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])

    def test_rejects_incomplete_auto_widget_and_corrupt_reports(self):
        def candidate(**changes):
            report = make_report()
            for key, value in changes.items():
                report[key] = value
            return report

        failed = candidate()
        failed["status"] = "failed"
        not_profile = candidate()
        not_profile["profile"] = False
        widget_scene = candidate()
        widget_scene["scene"]["widgetDiagnostic"] = True
        missing_rss = candidate()
        del missing_rss["rss"]
        empty_rss = candidate()
        empty_rss["rss"] = []
        bad_rss = candidate()
        bad_rss["rss"][1]["bytes"] = "big"
        unordered_rss = candidate()
        unordered_rss["rss"][0]["phase"] = 30
        unordered_rss["rss"][1]["phase"] = 0
        missing_stage = candidate()
        del missing_stage["cycles"][0]["captureUs"]
        empty_frames = candidate()
        empty_frames["frameTimings"] = []
        unordered_cycles = candidate()
        unordered_cycles["cycles"][1]["phase"] = 5

        cases = [
            ("failed_status", "multi-atlas.json", failed),
            ("not_profile", "multi-atlas.json", not_profile),
            ("auto_quality", "multi-atlas.json", candidate(quality="auto")),
            ("widget_diagnostic", "multi-atlas.json", widget_scene),
            ("widget_mode", "multi-widget.json", candidate(mode="widget")),
            ("corrupt_json", "multi-atlas.json", "{broken"),
            ("missing_rss", "multi-atlas.json", missing_rss),
            ("empty_rss", "multi-atlas.json", empty_rss),
            ("invalid_rss_bytes", "multi-atlas.json", bad_rss),
            ("unordered_rss", "multi-atlas.json", unordered_rss),
            ("missing_cycle_stage", "multi-atlas.json", missing_stage),
            ("empty_frame_timings", "multi-atlas.json", empty_frames),
            ("unordered_cycle_phase", "multi-atlas.json", unordered_cycles),
            (
                "filename_mode_mismatch",
                "multi-gpu.json",
                make_report(mode="atlas"),
            ),
            ("top_level_list", "multi-atlas.json", "[]"),
        ]
        for name, filename, content in cases:
            with self.subTest(name=name):
                directory = self.new_dir()
                if isinstance(content, str):
                    (directory / filename).write_text(
                        content, encoding="utf-8"
                    )
                else:
                    self.write_report(directory, filename, content)
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])

    def test_rejects_empty_duplicate_and_mixed_batches(self):
        empty = self.new_dir()
        with self.assertRaises(ValueError):
            summary.build_summary([empty])

        sidecars_only = self.new_dir()
        (sidecars_only / "summary.json").write_text("{}", encoding="utf-8")
        (sidecars_only / "hardware.json").write_text("{}", encoding="utf-8")
        with self.assertRaises(ValueError):
            summary.build_summary([sidecars_only])

        directory = self.new_dir()
        report_path = self.write_report(
            directory, "multi-atlas.json", make_report()
        )
        with self.assertRaises(ValueError):
            summary.build_summary([directory, report_path])

        mixed_names = self.new_dir()
        self.write_report(
            mixed_names, "multi-gpu.json", make_report(mode="gpu")
        )
        self.write_report(
            mixed_names, "multi-gpu-1.json", make_report(mode="gpu")
        )
        with self.assertRaises(ValueError):
            summary.build_summary([mixed_names])

        mixed_quality = self.new_dir()
        self.write_report(
            mixed_quality,
            "multi-gpu.json",
            make_report(mode="gpu", quality="reference"),
        )
        self.write_report(
            mixed_quality,
            "multi-atlas.json",
            make_report(mode="atlas", quality="high"),
        )
        with self.assertRaises(ValueError):
            summary.build_summary([mixed_quality])

        mixed_refresh = self.new_dir()
        self.write_report(
            mixed_refresh,
            "multi-gpu.json",
            make_report(mode="gpu", refresh_hz=60.0),
        )
        self.write_report(
            mixed_refresh,
            "multi-atlas.json",
            make_report(mode="atlas", refresh_hz=120.0),
        )
        with self.assertRaises(ValueError):
            summary.build_summary([mixed_refresh])

        first_batch = self.new_dir()
        second_batch = self.new_dir()
        self.write_report(
            first_batch, "multi-gpu-1.json", make_report(mode="gpu")
        )
        self.write_report(
            second_batch, "multi-gpu-1.json", make_report(mode="gpu")
        )
        with self.assertRaises(ValueError):
            summary.build_summary([first_batch, second_batch])

        with self.assertRaises(ValueError):
            summary.build_summary([self.root / "missing-path"])

    def test_cli_json_markdown_and_fail_closed_exit(self):
        directory = self.new_dir()
        self.write_report(directory, "multi-atlas.json", make_report())
        self.write_json(
            directory / "multi-atlas-gate.json",
            production_gate("multi", "atlas"),
        )

        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            code = summary.main(["--json", str(directory)])
        self.assertEqual(code, 0)
        payload = json.loads(stdout.getvalue())
        self.assertEqual(payload["schema"], 1)
        self.assertEqual(payload["groups"][0]["case"], "multi")
        limitations = "\n".join(payload["limitations"])
        self.assertIn("must not be added together", limitations)
        self.assertIn("not hardware GPU time", limitations)

        default_out = io.StringIO()
        with contextlib.redirect_stdout(default_out):
            self.assertEqual(summary.main([str(directory)]), 0)
        markdown_out = io.StringIO()
        with contextlib.redirect_stdout(markdown_out):
            self.assertEqual(
                summary.main(["--markdown", str(directory)]), 0
            )
        markdown = default_out.getvalue()
        self.assertEqual(markdown, markdown_out.getvalue())
        self.assertIn("# Liquid UI GPU benchmark summary", markdown)
        self.assertIn("| Case | Mode | Trials |", markdown)
        self.assertIn("| multi | atlas | 1 |", markdown)
        self.assertIn("PASS", markdown)
        self.assertIn("## Caveats", markdown)
        self.assertIn("must not be added together", markdown)
        self.assertIn("not hardware GPU time", markdown)

        explicit_out = io.StringIO()
        with contextlib.redirect_stdout(explicit_out):
            code = summary.main(
                ["--json", str(directory / "multi-atlas.json")]
            )
        self.assertEqual(code, 0)
        explicit_payload = json.loads(explicit_out.getvalue())
        self.assertEqual(explicit_payload["groups"][0]["gate"]["status"], "pass")

        bad = self.new_dir()
        (bad / "multi-gpu.json").write_text("{broken", encoding="utf-8")
        stdout = io.StringIO()
        stderr = io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(
            stderr
        ):
            code = summary.main([str(bad)])
        self.assertEqual(code, 2)
        self.assertEqual(stdout.getvalue(), "")
        error_payload = json.loads(stderr.getvalue())
        self.assertIn("error", error_payload)
        self.assertIn("invalid JSON", error_payload["error"])

        with contextlib.redirect_stderr(io.StringIO()):
            with self.assertRaises(SystemExit):
                summary.main(["--json", "--markdown", str(directory)])

    def test_source_gate_requires_complete_flags_and_multi_anchor(self):
        flags = (
            "sourceIdentical",
            "noEffectIdentical",
            "outputIdentical",
            "sourceFresh",
        )
        for flag in flags:
            with self.subTest(missing_flag=flag):
                directory = self.new_dir()
                self.write_report(
                    directory, "multi-atlas.json", make_report()
                )
                gate = source_gate("direct", "atlas")
                del gate["phases"][0][flag]
                self.write_json(
                    directory / "multi-atlas-source-gate.json", gate
                )
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])
        for flag in flags:
            with self.subTest(zero_copy_missing_flag=flag):
                directory = self.new_dir()
                self.write_report(
                    directory, "multi-atlas.json", make_report()
                )
                gate = zero_copy_source_gate()
                del gate["phases"][0][flag]
                self.write_json(
                    directory / "multi-atlas-source-gate.json", gate
                )
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])
        for flag in ("sourceIdentical", "noEffectIdentical", "sourceFresh"):
            with self.subTest(zero_copy_false_flag=flag):
                directory = self.new_dir()
                self.write_report(
                    directory, "multi-atlas.json", make_report()
                )
                gate = zero_copy_source_gate()
                gate["phases"][0][flag] = False
                self.write_json(
                    directory / "multi-atlas-source-gate.json", gate
                )
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])
        directory = self.new_dir()
        self.write_report(directory, "multi-atlas.json", make_report())
        gate = source_gate("direct", "atlas")
        gate["phases"][0]["sourceFresh"] = 1
        self.write_json(directory / "multi-atlas-source-gate.json", gate)
        with self.assertRaises(ValueError):
            summary.build_summary([directory])

        for cases in (
            ["direct", "pipelined"],
            ["direct", "multi"],
            ["multi", "multi"],
            ["multi", "unknown"],
            ["multi"],
            ["multi", "direct", "pipelined"],
        ):
            with self.subTest(cases=cases):
                directory = self.new_dir()
                self.write_report(
                    directory,
                    "direct-atlas.json",
                    make_report(case="direct"),
                )
                gate = source_gate("direct", "atlas")
                gate["cases"] = cases
                self.write_json(
                    directory / "direct-atlas-source-gate.json", gate
                )
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])

    def test_zero_copy_source_gate_tolerance_passes(self):
        directory = self.new_dir()
        self.write_report(directory, "multi-atlas.json", make_report())
        self.write_json(
            directory / "multi-atlas-source-gate.json",
            zero_copy_source_gate(),
        )

        result = summary.build_summary([directory])

        gate = self.group(result, "multi", "atlas")["gate"]
        self.assertEqual(gate["status"], "pass")
        self.assertTrue(gate["passed"])
        self.assertEqual(gate["rgbMae"], 0.05)
        self.assertEqual(gate["rgbP95"], 0)
        self.assertEqual(gate["alphaMax"], 0)
        self.assertEqual(gate["sourceGates"], 1)
        self.assertEqual(gate["productionGates"], 0)
        self.assertEqual(gate["failedGates"], [])
        record = self.group(result, "multi", "atlas")["gateRecords"][0]
        self.assertEqual(record["rgbMae"], 0.05)
        self.assertEqual(record["rgbP95"], 0)
        self.assertEqual(record["alphaMax"], 0)
        self.assertIn(
            "| multi | atlas | 0 | 1 | 0.05 | 0 | 0 | PASS |",
            summary.render_markdown(result),
        )

    def test_zero_copy_source_gate_fails_closed_out_of_tolerance(self):
        mutations = {
            "rgb_mae_above_one": lambda gate: gate["phases"][0].update(
                outputRgbMae=1.01
            ),
            "rgb_p95_above_one": lambda gate: gate["phases"][0].update(
                outputRgbP95=1.01
            ),
            "alpha_max_nonzero": lambda gate: gate["phases"][0].update(
                outputAlphaMax=1
            ),
            "missing_rgb_mae": lambda gate: gate["phases"][0].pop(
                "outputRgbMae"
            ),
            "missing_rgb_p95": lambda gate: gate["phases"][0].pop(
                "outputRgbP95"
            ),
            "missing_alpha_max": lambda gate: gate["phases"][0].pop(
                "outputAlphaMax"
            ),
        }
        for name, mutate in mutations.items():
            with self.subTest(name=name):
                directory = self.new_dir()
                self.write_report(
                    directory, "multi-atlas.json", make_report()
                )
                gate = zero_copy_source_gate()
                mutate(gate)
                self.write_json(
                    directory / "multi-atlas-source-gate.json", gate
                )
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])

    def test_direct_and_pipelined_source_gates_still_fail_closed(self):
        for case in ("direct", "pipelined"):
            with self.subTest(case=case):
                directory = self.new_dir()
                self.write_report(
                    directory,
                    f"{case}-atlas.json",
                    make_report(case=case, mode="atlas"),
                )
                self.write_json(
                    directory / f"{case}-atlas-source-gate.json",
                    {
                        "cases": ["multi", case],
                        "mode": "atlas",
                        "quality": "reference",
                        "dpr": 1.5,
                        "phases": [
                            {
                                "phase": phase,
                                "sourceIdentical": True,
                                "noEffectIdentical": True,
                                "outputIdentical": False,
                                "sourceFresh": True,
                                "passed": True,
                            }
                            for phase in (30, 91)
                        ],
                        "passed": True,
                    },
                )
                with self.assertRaises(ValueError):
                    summary.build_summary([directory])

    def test_multi_to_zero_copy_phase_rate_speedup(self):
        directory = self.new_dir()
        self.write_report(
            directory,
            "multi-atlas.json",
            make_report(mode="atlas", elapsed_us=4_000_000),
        )
        self.write_report(
            directory,
            "zeroCopy-atlas.json",
            make_report(
                case="zeroCopy",
                mode="atlas",
                elapsed_us=1_000_000,
            ),
        )

        result = summary.build_summary([directory])
        speedups = result["speedups"]

        self.assertIn("multiToZeroCopyPhaseRate", speedups["definitions"])
        entry = {
            item["mode"]: item
            for item in speedups["multiToZeroCopyPhaseRate"]
        }["atlas"]
        self.assertEqual(entry["multiCommittedPhasesPerSecond"], 1.0)
        self.assertEqual(entry["zeroCopyCommittedPhasesPerSecond"], 4.0)
        self.assertEqual(entry["speedup"], 4.0)

        markdown = summary.render_markdown(result)
        self.assertIn(
            "| multi -> zeroCopy phase rate | zeroCopy/atlas | 4× | "
            "zeroCopy 4 phases/s / multi 1 phases/s |",
            markdown,
        )


if __name__ == "__main__":
    unittest.main()
