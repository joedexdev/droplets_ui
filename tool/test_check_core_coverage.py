import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from check_core_coverage import CORE, assess


class CoreCoverageTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.package = Path(self.tmp.name)
        self.lcov = self.package / "lcov.info"
        for name in CORE:
            source = self.package / name
            source.parent.mkdir(parents=True, exist_ok=True)
            source.write_text("line\n" * 20, encoding="utf-8")

    def record(self, name, hit=4, count=4):
        return (f"SF:{name}\n" +
                "".join(f"DA:{i},{int(i <= hit)}\n" for i in range(1, count + 1)) +
                f"LF:{count}\nLH:{hit}\nend_of_record\n")

    def check(self, raw):
        self.lcov.write_text(raw, encoding="utf-8")
        return assess(self.lcov, self.package)

    def full(self):
        return "".join(self.record(name) for name in CORE)

    def test_weighted_threshold_and_raw_line_witnesses(self):
        # 17/20 exactly; unscoped coverage must not increase the result.
        raw = self.record(CORE[0], 1) + "".join(self.record(n) for n in CORE[1:])
        report = self.check(raw + self.record("lib/elsewhere.dart"))
        self.assertEqual(report["status"], "PASS")
        self.assertEqual(report["aggregate"]["percent"], 85)
        self.assertEqual(report["files"][0]["uncovered_lines"], [2, 3, 4])
        self.assertEqual(len(report["lcov_sha256"]), 64)
        self.assertEqual(len(report["files"][0]["source_sha256"]), 64)
        report = self.check(raw.replace("DA:1,1", "DA:1,0", 1).replace("LH:1", "LH:0", 1))
        self.assertEqual(report["status"], "FAIL")
        self.assertEqual(report["aggregate"]["percent"], 80)

    def test_absolute_in_package_and_outside_suffix(self):
        raw = self.full().replace(CORE[0], str(self.package / CORE[0]))
        self.assertEqual(self.check(raw)["status"], "PASS")
        raw = self.full().replace(CORE[0], str(self.package / "other" / CORE[0]))
        self.assertEqual(self.check(raw)["status"], "FAIL")

    def test_fail_closed_invalid_records(self):
        full = self.full()
        for raw in (
            "", self.record(CORE[0]), full + self.record(CORE[0]),
            full.replace("DA:1,1", "DA:1,-1", 1),
            full.replace("DA:1,1", "DA:21,1", 1),
            full.replace("DA:1,1", "DA:1,1\nDA:1,1", 1),
            full.replace("LF:4", "LF:5", 1),
            full.replace("LH:4", "LH:0", 1),
            full.replace("LF:4", "LF:4\nLF:4", 1),
            full.removesuffix("end_of_record\n"),
            full.replace(self.record(CORE[0]), f"SF:{CORE[0]}\nend_of_record\n"),
        ):
            with self.subTest(raw=raw[:90]):
                report = self.check(raw)
                self.assertEqual(report["status"], "FAIL")
                self.assertTrue(report["errors"])

    def test_missing_input_still_emits_failure_report_and_exit(self):
        out = self.package / "report.json"
        result = subprocess.run(
            [sys.executable, "-B", str(Path(__file__).with_name("check_core_coverage.py")),
             "--package", str(self.package), "--lcov", str(self.lcov), "--out", str(out),
             "--test-outcome", "success"],
            capture_output=True,
        )
        self.assertEqual(result.returncode, 1)
        self.assertEqual(json.loads(out.read_text())["status"], "FAIL")

    def test_failed_test_run_cannot_pass_with_complete_lcov(self):
        self.lcov.write_text(self.full(), encoding="utf-8")
        out = self.package / "report.json"
        result = subprocess.run(
            [sys.executable, "-B", str(Path(__file__).with_name("check_core_coverage.py")),
             "--package", str(self.package), "--lcov", str(self.lcov), "--out", str(out),
             "--test-outcome", "failure"], capture_output=True,
        )
        self.assertEqual(result.returncode, 1)
        report = json.loads(out.read_text())
        self.assertEqual(report["status"], "FAIL")
        self.assertEqual(report["aggregate"]["percent"], 100)


if __name__ == "__main__":
    unittest.main()
