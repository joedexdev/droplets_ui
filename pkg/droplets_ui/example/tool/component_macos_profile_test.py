import json
import plistlib
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

import component_macos_profile as profile
from component_macos_profile import (
    collect_run,
    find_forbidden_keys_or_values,
    parse_sw_vers,
    parse_system_profiler_displays,
    parse_system_profiler_hardware,
    render_markdown_table,
    resolve_app_bundle,
    sanitize_text_line,
)


def make_test_app(tmp, script):
    app = Path(tmp) / "Bench.app"
    exe = app / "Contents" / "MacOS" / "bench_exe"
    exe.parent.mkdir(parents=True)
    exe.write_text(script)
    exe.chmod(0o755)
    info = app / "Contents" / "Info.plist"
    with open(info, "wb") as handle:
        plistlib.dump(
            {
                "CFBundleIdentifier": "com.example.dropletsUiBenchMac",
                "CFBundleExecutable": "bench_exe",
                "CFBundleShortVersionString": "0.2.0",
            },
            handle,
        )
    return app


def patched_probes():
    return patch.multiple(
        profile,
        get_coregraphics_display_mode=lambda: {},
        collect_host_info=lambda: {},
        sample_loadavg=lambda: {},
        load_source_meta=lambda *args: {},
    )


class ComponentMacosProfileTest(unittest.TestCase):
    def test_hardware_parser_excludes_serial_and_uuid(self):
        sample = """Hardware:

    Hardware Overview:

      Model Name: MacBook Air
      Model Identifier: Mac17,3
      Chip: Apple M5
      Total Number of Cores: 10 (4 Super and 6 Efficiency)
      Memory: 16 GB
      Serial Number (system): SECRET123
      Hardware UUID: 00000000-0000-0000-0000-000000000000
      Provisioning UDID: 00008142-SECRET
"""
        parsed = parse_system_profiler_hardware(sample)
        self.assertEqual(parsed["modelName"], "MacBook Air")
        self.assertEqual(parsed["modelIdentifier"], "Mac17,3")
        self.assertEqual(parsed["chip"], "Apple M5")
        self.assertEqual(parsed["memory"], "16 GB")
        self.assertEqual(find_forbidden_keys_or_values(parsed), [])
        serialized = json.dumps(parsed)
        self.assertNotIn("SECRET123", serialized)
        self.assertNotIn("00008142", serialized)

    def test_display_parser_extracts_gpu_and_metal(self):
        sample = """Graphics/Displays:

    Apple M5:

      Chipset Model: Apple M5
      Type: GPU
      Total Number of Cores: 8
      Vendor: Apple (0x106b)
      Metal Support: Metal 4
      Displays:
        Color LCD:
          Resolution: 2560 x 1664 Retina
"""
        parsed = parse_system_profiler_displays(sample)
        self.assertEqual(parsed["gpuModel"], "Apple M5")
        self.assertEqual(parsed["gpuCores"], 8)
        self.assertEqual(parsed["metalSupport"], "Metal 4")
        self.assertEqual(parsed["panelResolution"], "2560 x 1664 Retina")

    def test_sw_vers_parser(self):
        sample = "ProductName:\t\tmacOS\nProductVersion:\t\t27.3\nBuildVersion:\t\t26C62\n"
        parsed = parse_sw_vers(sample)
        self.assertEqual(
            parsed,
            {"productName": "macOS", "productVersion": "27.3", "buildVersion": "26C62"},
        )

    def test_sanitize_text_line_strips_user_paths(self):
        cleaned = sanitize_text_line("Error at /Users/alice/private/build/foo.dart:12")
        self.assertNotIn("/Users/alice", cleaned)
        self.assertIn("<user-path>", cleaned)

    def test_resolve_app_bundle_checks_bundle_id(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = Path(tmp) / "Bench.app"
            exe = app / "Contents" / "MacOS" / "bench_exe"
            exe.parent.mkdir(parents=True)
            exe.write_text("#!/bin/sh\n")
            info = app / "Contents" / "Info.plist"
            with open(info, "wb") as handle:
                plistlib.dump(
                    {
                        "CFBundleIdentifier": "com.example.dropletsUiBenchMac",
                        "CFBundleExecutable": "bench_exe",
                        "CFBundleShortVersionString": "0.2.0",
                    },
                    handle,
                )
            resolved = resolve_app_bundle(
                app, expected_bundle_id="com.example.dropletsUiBenchMac"
            )
            self.assertEqual(resolved["bundleId"], "com.example.dropletsUiBenchMac")
            with self.assertRaises(ValueError):
                resolve_app_bundle(app, expected_bundle_id="com.example.other")

    def test_forbidden_check_flags_pid_and_paths(self):
        self.assertTrue(find_forbidden_keys_or_values({"pid": 123}))
        self.assertTrue(find_forbidden_keys_or_values({"serialNumber": "ABC"}))
        self.assertTrue(find_forbidden_keys_or_values({"path": "/Users/alice/repo"}))
        self.assertEqual(
            find_forbidden_keys_or_values(
                {
                    "rssKiB": 1024,
                    "privacyChecks": {
                        "processIdExcluded": True,
                        "identifyingHardwareExcluded": True,
                        "userPathsExcluded": True,
                    },
                }
            ),
            [],
        )

    def test_render_markdown_table_formats_rows(self):
        report = {
            "summary": [
                {
                    "component": "carousel-basic",
                    "state": "idle",
                    "framesByRound": [0, 0],
                    "buildP50UsMedian": None,
                    "buildP95UsMedian": None,
                    "buildP99UsMedian": None,
                    "rasterP50UsMedian": None,
                    "rasterP95UsMedian": None,
                    "rasterP99UsMedian": None,
                    "totalP50UsMedian": None,
                    "totalP95UsMedian": None,
                    "totalP99UsMedian": None,
                    "missedBudgetTotal": 0,
                    "missedToleranceTotal": 0,
                    "rssKiBMedian": 204800,
                }
            ]
        }
        table = render_markdown_table(report)
        self.assertIn("`carousel-basic/idle`", table)
        self.assertIn("200.0", table)
        self.assertIn("—/—/—", table)

    def test_collect_run_times_out_real_silent_subprocess(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = make_test_app(tmp, "#!/bin/sh\nexec /bin/sleep 5\n")
            with patched_probes():
                start = time.monotonic()
                run = collect_run(app, timeout_s=0.15)
                elapsed = time.monotonic() - start
            self.assertLess(elapsed, 1.5)
            self.assertTrue(run["collector"]["timedOut"])
            self.assertTrue(run["collector"]["appClosedAfterRun"])
            self.assertIsNone(run["app"])
            self.assertIsNone(run["results"])
            self.assertFalse(run["validity"]["ok"])

    def test_collect_run_times_out_partial_line_keeping_stdout_open(self):
        script = (
            "#!/bin/sh\n"
            "printf 'COMPONENT_PHONE_PART TEST 0 1 partial'\n"
            "exec /bin/sleep 5\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            app = make_test_app(tmp, script)
            with patched_probes():
                start = time.monotonic()
                run = collect_run(app, timeout_s=0.15)
                elapsed = time.monotonic() - start
            self.assertLess(elapsed, 1.5)
            self.assertTrue(run["collector"]["timedOut"])
            self.assertIsNone(run["app"])
            self.assertEqual(run["validity"]["incompleteProtocolChunks"], 0)
            self.assertFalse(run["validity"]["ok"])

    def test_collect_run_discards_lines_written_after_deadline(self):
        script = (
            f"#!{sys.executable}\n"
            "import time\n"
            "time.sleep(0.5)\n"
            "print('COMPONENT_PHONE_START {\"trialCount\": 0}', flush=True)\n"
            "print('COMPONENT_PHONE_RESULTS {\"ok\": true}', flush=True)\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            app = make_test_app(tmp, script)
            with patched_probes():
                start = time.monotonic()
                run = collect_run(app, timeout_s=0.1)
                elapsed = time.monotonic() - start
            self.assertLess(elapsed, 1.0)
            self.assertTrue(run["collector"]["timedOut"])
            self.assertIsNone(run["app"])
            self.assertIsNone(run["results"])
            self.assertFalse(run["validity"]["ok"])

    def test_collect_run_kills_child_that_ignores_sigterm(self):
        script = (
            f"#!{sys.executable}\n"
            "import signal\n"
            "import time\n"
            "signal.signal(signal.SIGTERM, signal.SIG_IGN)\n"
            "time.sleep(5)\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            app = make_test_app(tmp, script)
            with patched_probes():
                start = time.monotonic()
                run = collect_run(app, timeout_s=0.1)
                elapsed = time.monotonic() - start
            self.assertLess(elapsed, 2.5)
            self.assertTrue(run["collector"]["timedOut"])
            self.assertTrue(run["collector"]["appClosedAfterRun"])
            self.assertFalse(run["validity"]["ok"])

    def test_collect_run_accepts_healthy_child_protocol(self):
        script = (
            f"#!{sys.executable}\n"
            "print('COMPONENT_PHONE_START {\"trialCount\": 0}', flush=True)\n"
            "print('COMPONENT_PHONE_RESULTS {\"ok\": true}', flush=True)\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            app = make_test_app(tmp, script)
            with patched_probes():
                run = collect_run(app, timeout_s=2)
            self.assertFalse(run["collector"]["timedOut"])
            self.assertEqual(run["app"], {"trialCount": 0})
            self.assertEqual(run["results"], {"ok": True})
            self.assertTrue(run["validity"]["ok"])
            self.assertEqual(
                run["validity"]["privacyChecks"],
                {
                    "processIdExcluded": True,
                    "identifyingHardwareExcluded": True,
                    "userPathsExcluded": True,
                },
            )

    def test_collect_run_privacy_flags_reflect_actual_findings(self):
        script = (
            f"#!{sys.executable}\n"
            "print('COMPONENT_PHONE_START {\"trialCount\": 0}', flush=True)\n"
            "print('COMPONENT_PHONE_RESULTS {\"ok\": true}', flush=True)\n"
        )
        with tempfile.TemporaryDirectory() as tmp:
            app = make_test_app(tmp, script)
            meta = Path(tmp) / "meta.json"
            meta.write_text(
                json.dumps(
                    {
                        "serial": "SECRET123",
                        "pid": 4242,
                        "hostPath": "/Users/alice/private/repo",
                    }
                )
            )
            with patch.multiple(
                profile,
                get_coregraphics_display_mode=lambda: {},
                collect_host_info=lambda: {},
                sample_loadavg=lambda: {},
            ):
                run = collect_run(app, source_meta_path=meta, timeout_s=2)
            issues = find_forbidden_keys_or_values(run)
            self.assertTrue(any("serial" in issue for issue in issues))
            self.assertTrue(any("pid" in issue for issue in issues))
            self.assertTrue(any("private path" in issue for issue in issues))
            self.assertEqual(
                run["validity"]["privacyChecks"],
                {
                    "processIdExcluded": False,
                    "identifyingHardwareExcluded": False,
                    "userPathsExcluded": False,
                },
            )

    def test_collect_run_records_failed_probes_as_warnings(self):
        script = (
            f"#!{sys.executable}\n"
            "print('COMPONENT_PHONE_START {\"trialCount\": 0}', flush=True)\n"
            "print('COMPONENT_PHONE_RESULTS {\"ok\": true}', flush=True)\n"
        )
        calls = []

        def fake_run(*args, **kwargs):
            calls.append(args[0] if args else [])
            if len(calls) == 1:
                raise OSError("command unavailable")
            return subprocess.CompletedProcess(args[0], 1, "", "")

        with tempfile.TemporaryDirectory() as tmp:
            app = make_test_app(tmp, script)
            with patch.multiple(
                profile,
                get_coregraphics_display_mode=profile.get_coregraphics_display_mode,
                collect_host_info=profile.collect_host_info,
                sample_loadavg=lambda: {},
                load_source_meta=lambda *args: {},
            ), patch.object(
                profile.ctypes.util, "find_library", return_value=None
            ), patch.object(
                profile.subprocess, "run", side_effect=fake_run
            ):
                run = collect_run(app, timeout_s=2)
            self.assertEqual(run["display"], {})
            self.assertIn("os", run["host"])
            self.assertTrue(any("display probe failed" in w for w in run["warnings"]))
            self.assertTrue(any("command failed" in w for w in run["warnings"]))
            self.assertTrue(any("exit 1" in w for w in run["warnings"]))
            self.assertTrue(run["validity"]["ok"])


if __name__ == "__main__":
    unittest.main()
