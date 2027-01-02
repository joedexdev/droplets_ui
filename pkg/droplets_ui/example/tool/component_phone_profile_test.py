import json
import subprocess
import tempfile
import threading
import time
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import component_phone_profile as profile

_real_timer = threading.Timer


class ComponentPhoneProfileTest(unittest.TestCase):
    def test_parse_ged_matches_private_parser(self):
        parsed = profile.parse_ged("36 390000\n", "0 0 100\n")
        self.assertEqual(parsed["frequencyKHz"], 390000)
        self.assertEqual(parsed["loadingPercent"], 0)
        busy = profile.parse_ged("12 950000", "99 0 1")
        self.assertEqual(busy["frequencyKHz"], 950000)
        self.assertEqual(busy["loadingPercent"], 99)
        self.assertEqual(profile.parse_ged("390000", "37 63 0")["frequencyKHz"], 390000)
        with self.assertRaises(ValueError):
            profile.parse_ged("", "")

    def test_parse_display_ignores_serials(self):
        info = profile.parse_display(
            'DisplayDeviceInfo{"Built-in Screen": ... renderFrameRate 60.0, '
            'fps=60.0, uniqueId="local:0"}'
        )
        self.assertEqual(info["renderFrameRate"], 60.0)

    def test_parse_battery_thermal_meminfo(self):
        battery = profile.parse_battery(
            "  level: 76\n  scale: 100\n  temperature: 282\n  voltage: 4255\n  status: 2\n"
        )
        self.assertEqual(battery["levelPercent"], 76)
        self.assertEqual(battery["temperatureC"], 28.2)
        self.assertEqual(battery["voltageMv"], 4255)
        thermal = profile.parse_thermal(
            "Thermal Status: 0\n"
            "\tTemperature{mValue=41.4, mType=0, mName=CPU, mStatus=0}\n"
            "\tTemperature{mValue=42.0, mType=1, mName=GPU, mStatus=0}\n"
            "\tTemperature{mValue=28.0, mType=3, mName=SKIN, mStatus=0}\n"
        )
        self.assertEqual(thermal["thermalStatus"], 0)
        self.assertEqual(thermal["temperaturesC"]["CPU"], 41.4)
        self.assertEqual(thermal["temperaturesC"]["SKIN"], 28.0)
        mem = profile.parse_meminfo("TOTAL PSS: 123456 TOTAL RSS: 234567")
        self.assertEqual(mem, {"pssKiB": 123456, "rssKiB": 234567})
        self.assertEqual(profile.parse_meminfo("unavailable"), {})

    def test_summarize_rows_uses_round_medians_and_keeps_spread(self):
        rows = [
            {"component": "carousel-basic", "state": "rebuild", "round": 0,
             "frames": 100, "missedBudget": 2, "missedTolerance": 1,
             "hostBuilds": 101, "buildP50Us": 2000, "buildP95Us": 5000,
             "buildP99Us": 9000, "rasterP50Us": 1000, "rasterP95Us": 4000,
             "rasterP99Us": 8000, "totalP50Us": 5000, "totalP95Us": 12000,
             "totalP99Us": 18000, "pssKiB": 100000, "rssKiB": 150000,
             "gpu": {"medianMHz": 390.0, "medianLoadingPercent": 20},
             "round_": 0},
            {"component": "carousel-basic", "state": "rebuild", "round": 1,
             "frames": 100, "missedBudget": 4, "missedTolerance": 3,
             "hostBuilds": 102, "buildP50Us": 3000, "buildP95Us": 7000,
             "buildP99Us": 11000, "rasterP50Us": 1500, "rasterP95Us": 5000,
             "rasterP99Us": 9000, "totalP50Us": 6000, "totalP95Us": 14000,
             "totalP99Us": 20000, "pssKiB": 110000, "rssKiB": 160000,
             "gpu": {"medianMHz": 450.0, "medianLoadingPercent": 40},
             "round_": 1},
            {"component": "carousel-basic", "state": "idle", "round": 0,
             "frames": 0, "missedBudget": 0, "missedTolerance": 0,
             "hostBuilds": 0, "buildP50Us": 0, "buildP95Us": 0,
             "buildP99Us": 0, "rasterP50Us": 0, "rasterP95Us": 0,
             "rasterP99Us": 0, "totalP50Us": 0, "totalP95Us": 0,
             "totalP99Us": 0, "pssKiB": 90000, "rssKiB": 140000,
             "gpu": {"medianMHz": None, "medianLoadingPercent": None},
             "round_": 0},
        ]
        summary = profile.summarize_rows(rows)
        rebuild = next(
            row for row in summary
            if row["component"] == "carousel-basic" and row["state"] == "rebuild"
        )
        self.assertEqual(rebuild["rounds"], 2)
        self.assertEqual(rebuild["missedBudgetTotal"], 6)
        self.assertEqual(rebuild["missedToleranceByRound"], [1, 3])
        self.assertEqual(rebuild["buildP95UsMedian"], 6000)
        self.assertEqual(rebuild["pssKiBMedian"], 105000)
        self.assertEqual(rebuild["gpuMedianMHz"], 420.0)
        self.assertEqual(rebuild["gpuMedianLoadingPercent"], 30.0)
        idle = next(
            row for row in summary
            if row["component"] == "carousel-basic" and row["state"] == "idle"
        )
        self.assertIsNone(idle["buildP95UsMedian"])
        self.assertEqual(idle["framesByRound"], [0])


    def test_protocol_chunks_reassemble_long_messages(self):
        import json
        payload = json.dumps({"component": "select-search", "state": "query", "pad": "x" * 800})
        chunks = [payload[i:i + 350] for i in range(0, len(payload), 350)]
        parts = {}
        messages = []
        for index, chunk in enumerate(chunks):
            message = profile.consume_protocol_line(
                f"COMPONENT_PHONE_PART TRIAL {index} {len(chunks)} {chunk}\n", parts
            )
            if message:
                messages.append(message)
        self.assertEqual(len(messages), 1)
        self.assertEqual(messages[0][0], "COMPONENT_PHONE_TRIAL")
        self.assertEqual(json.loads(messages[0][1]), json.loads(payload))
        self.assertEqual(parts, {})
        tag, body = profile.consume_protocol_line("COMPONENT_PHONE_START {}\n", {})
        self.assertEqual((tag, body), ("COMPONENT_PHONE_START", "{}"))
        self.assertIsNone(profile.consume_protocol_line("unrelated log line\n", {}))

    def test_percentile_nearest_rank(self):
        self.assertEqual(profile.percentile([], .95), None)
        self.assertEqual(profile.percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], .95), 10)
        self.assertEqual(profile.percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], .5), 5)

    def test_ged_sampler_waits_between_polls_instead_of_spinning(self):
        calls = []

        def simulated_adb(*args, **kwargs):
            calls.append(time.monotonic())
            time.sleep(0.01)
            return "500000\n35 36 29\n"

        with patch.object(profile, "adb", simulated_adb):
            sampler = profile.GedSampler("stub")
            start = time.monotonic()
            sampler.start()
            time.sleep(1.0)
            sampler.stop()
            elapsed = time.monotonic() - start
        self.assertGreaterEqual(len(sampler.samples), 2)
        self.assertLessEqual(len(sampler.samples), 4)
        self.assertLessEqual(len(calls), 4)
        self.assertEqual(sampler.errors, 0)
        self.assertLess(elapsed, 1.4)
        gaps = [calls[i + 1] - calls[i] for i in range(len(calls) - 1)]
        self.assertTrue(gaps)
        self.assertTrue(all(gap >= 0.35 for gap in gaps), gaps)

    def test_ged_sampler_stop_wakes_pending_interval(self):
        with patch.object(
            profile, "adb", lambda *args, **kwargs: "500000\n35 36 29\n"
        ):
            sampler = profile.GedSampler("stub")
            sampler.start()
            time.sleep(0.08)
            start = time.monotonic()
            sampler.stop()
            stop_elapsed = time.monotonic() - start
        self.assertLess(stop_elapsed, 0.3)
        self.assertFalse(sampler.is_alive())

    def _run_main_with_simulated_adb(self, stdout_lines, timer_factory, timeout=1):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        output = Path(self.tmp.name) / "report.json"

        def fake_adb(serial, *args, timeout=12, check=True):
            if args[:3] == ("shell", "getprop", "service.adb.root"):
                return "1"
            if args[:1] == ("shell",) and args[1:2] == ("getprop",):
                return "stub"
            if args[:3] == ("shell", "dumpsys", "display"):
                return "renderFrameRate 60.0"
            if args[:3] == ("shell", "dumpsys", "power"):
                return "mWakefulness=Awake"
            if args[:3] == ("shell", "dumpsys", "battery"):
                return "  level: 50\n"
            if args[:3] == ("shell", "dumpsys", "thermalservice"):
                return "Thermal Status: 0\n"
            if args[:3] == ("shell", "pidof", "-s"):
                return "4242"
            return ""

        class FakeLogcat:
            def __init__(self, *args, **kwargs):
                self.stdout = self._lines()
                self.terminated = False
                self.killed = False

            def _lines(self):
                for line in stdout_lines:
                    yield line
                while not (self.terminated or self.killed):
                    time.sleep(0.005)

            def terminate(self):
                self.terminated = True

            def kill(self):
                self.killed = True

            def wait(self, timeout=None):
                return -15

        class FakeSampler:
            errors = 0
            samples = []

            def __init__(self, serial):
                pass

            def start(self):
                pass

            def stop(self):
                pass

        fake_time = SimpleNamespace(monotonic=time.monotonic, sleep=lambda _: None)
        with patch.object(profile, "adb", fake_adb), patch.object(
            profile.subprocess, "Popen", FakeLogcat
        ), patch.object(
            profile, "GedSampler", FakeSampler
        ), patch.object(
            profile, "time", fake_time
        ), patch.object(
            profile.threading, "Timer", timer_factory
        ), patch.object(
            profile.subprocess,
            "run",
            lambda *a, **k: subprocess.CompletedProcess(a[0], 0, "", ""),
        ):
            argv = [
                "component_phone_profile.py",
                str(output),
                "--serial",
                "stub",
                "--timeout",
                str(timeout),
            ]
            with patch("sys.argv", argv):
                try:
                    profile.main()
                except RuntimeError as error:
                    return output, error
        return output, None

    def test_timeout_reports_timeout_instead_of_stream_end(self):
        class DelayedTimer:
            def __init__(self, interval, callback):
                self.callback = callback
                self.timer = None

            def start(self):
                self.timer = _real_timer(0.05, self.callback)
                self.timer.daemon = True
                self.timer.start()

            def cancel(self):
                if self.timer:
                    self.timer.cancel()

        output, error = self._run_main_with_simulated_adb([], DelayedTimer)
        self.assertIsInstance(error, RuntimeError)
        self.assertIn("Benchmark timed out", str(error))
        self.assertNotIn("Log stream stopped", str(error))
        self.assertFalse(output.exists())

    def test_timeout_after_results_does_not_discard_completed_run(self):
        class ImmediateTimer:
            def __init__(self, interval, callback):
                self.callback = callback

            def start(self):
                self.callback()

            def cancel(self):
                pass

        lines = [
            'COMPONENT_PHONE_START {"trialCount": 0, "metric": "stub", "order": []}\n',
            'COMPONENT_PHONE_RESULTS {"ok": true, "trials": 0}\n',
        ]
        output, error = self._run_main_with_simulated_adb(lines, ImmediateTimer)
        self.assertIsNone(error)
        self.assertTrue(output.exists())
        report = json.loads(output.read_text())
        self.assertEqual(report["results"], {"ok": True, "trials": 0})
        self.assertTrue(report["validity"]["allRoundsPresent"])


if __name__ == "__main__":
    unittest.main()
