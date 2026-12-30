import json
import plistlib
import tempfile
import unittest
from pathlib import Path

from component_macos_profile import (
    find_forbidden_keys_or_values,
    parse_sw_vers,
    parse_system_profiler_displays,
    parse_system_profiler_hardware,
    render_markdown_table,
    resolve_app_bundle,
    sanitize_text_line,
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


if __name__ == "__main__":
    unittest.main()
