import copy
import unittest

import analyze_cycles as analyzer


def report(**overrides):
    base = {
        "status": "completed",
        "profile": True,
        "quality": "reference",
        "mode": "gpu",
        "case": "direct",
        "elapsedUs": 4_000_000,
        "display": {"refreshHz": 100.0},
        "scene": {"scrolling": True, "widgetDiagnostic": False},
        "preflights": [
            {"phase": 30, "passed": True, "sourcePhase": 30, "sourceRevision": 2},
            {"phase": 91, "passed": True, "sourcePhase": 91, "sourceRevision": 3},
        ],
        "cycles": [
            {
                "phase": phase,
                "sourceRevision": 10 + phase,
                "sourcePhase": phase,
                "scrollStageUs": 0,
                "captureUs": 100,
                "gpuRenderUs": 1000,
                "compositionUiUs": 200,
                "cycleUs": cycle_us,
            }
            for phase, cycle_us in enumerate((10_000, 10_500, 21_000, 21_001))
        ],
        "frameTimings": [
            {"buildUs": 100, "rasterUs": 500, "totalUs": 700},
            {"buildUs": 200, "rasterUs": 800, "totalUs": 1100},
        ],
    }
    base.update(overrides)
    return base


class AnalyzeCyclesTest(unittest.TestCase):
    def test_public_nearest_rank_helpers(self):
        self.assertEqual(analyzer.percentile([10, 20, 30, 40], 0.5), 20)
        self.assertEqual(
            analyzer.stats([400, 100, 300, 200]),
            {"p50Us": 200, "p95Us": 400},
        )

    def test_direct_case_allows_zero_scroll_stage_and_reports_budgets(self):
        result = analyzer.analyze_report(report(), source="direct.json")
        self.assertEqual(result["case"], "direct")
        self.assertTrue(result["scrolling"])
        self.assertEqual(result["cycle"]["p50Us"]["scrollStageUs"], 0)
        self.assertEqual(result["cycle"]["samples"], 4)
        self.assertEqual(result["cycle"]["committedPhasesPerSecond"], 1.0)
        self.assertEqual(result["cycle"]["exceedOneDisplayPeriod"]["count"], 2)
        self.assertEqual(result["cycle"]["exceedOneDisplayPeriod"]["thresholdUs"], 10500.0)
        self.assertEqual(result["cycle"]["exceedTwoDisplayPeriods"]["count"], 1)
        self.assertEqual(result["cycle"]["exceedTwoDisplayPeriods"]["thresholdUs"], 21000.0)
        self.assertEqual(result["raster"]["samples"], 2)
        self.assertEqual(result["raster"]["p50Us"]["rasterUs"], 500)

    def test_rejects_incomplete_or_unfixed_runs(self):
        for changes in (
            {"status": "failed"},
            {"profile": False},
            {"quality": "auto"},
            {"scene": {"scrolling": True, "widgetDiagnostic": True}},
        ):
            with self.subTest(changes=changes):
                candidate = report(**changes)
                with self.assertRaises(ValueError):
                    analyzer.analyze_report(candidate)

    def test_rejects_unordered_phases(self):
        candidate = report()
        candidate["cycles"][1]["phase"] = 5
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)
        candidate = report()
        candidate["preflights"][0]["phase"] = 91
        candidate["preflights"][1]["phase"] = 30
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)

    def test_moving_scene_requires_fresh_source_each_cycle_and_preflight(self):
        candidate = report()
        candidate["cycles"][2]["sourceRevision"] = candidate["cycles"][1]["sourceRevision"]
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)
        candidate = report()
        candidate["preflights"][1]["sourceRevision"] = candidate["preflights"][0]["sourceRevision"]
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)

    def test_rejects_fresh_revision_of_wrong_source_phase(self):
        for field in ("cycles", "preflights"):
            with self.subTest(field=field):
                candidate = report(case="pipelined")
                candidate[field][1]["sourcePhase"] -= 1
                with self.assertRaises(ValueError):
                    analyzer.analyze_report(candidate)

    def test_zero_copy_case_is_a_scrolling_case(self):
        result = analyzer.analyze_report(report(case="zeroCopy"), source="zeroCopy.json")
        self.assertEqual(result["case"], "zeroCopy")
        self.assertTrue(result["scrolling"])
        candidate = report(case="zeroCopy")
        candidate["cycles"][1]["sourcePhase"] = 30
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)
        with self.assertRaises(ValueError):
            analyzer.analyze_report(
                report(case="zeroCopy", scene={"scrolling": False, "widgetDiagnostic": False})
            )

    def test_stationary_scene_does_not_need_moving_revisions(self):
        candidate = report(case="stationary", scene={"scrolling": False, "widgetDiagnostic": False})
        for cycle in candidate["cycles"]:
            cycle["sourceRevision"] = 1
            cycle["sourcePhase"] = 0
        for preflight in candidate["preflights"]:
            preflight["sourceRevision"] = 1
            preflight["sourcePhase"] = 0
        self.assertFalse(analyzer.analyze_report(candidate)["scrolling"])

    def test_rejects_missing_cycle_or_frame_timing(self):
        candidate = report()
        del candidate["cycles"][0]["gpuRenderUs"]
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)
        candidate = report()
        del candidate["frameTimings"][0]["rasterUs"]
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)
        candidate = copy.deepcopy(report())
        candidate["frameTimings"] = []
        with self.assertRaises(ValueError):
            analyzer.analyze_report(candidate)


if __name__ == "__main__":
    unittest.main()
