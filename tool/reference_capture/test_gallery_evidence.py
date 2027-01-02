"""Offline packager contract: staged-pair integrity and allowlisted archive surfaces."""
import json
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

from PIL import Image

from gallery_evidence import PIN, PROFILES


class EvidenceTest(unittest.TestCase):
    def test_two_widths_two_themes_and_single_missing_image(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            src, dst = root / "input", root / "output"
            src.mkdir()
            dst.mkdir()
            (src / "names.json").write_text('["glass-toast-basic"]')
            (dst / "local-only.txt").write_text("Not an output file.")
            for profile, size in PROFILES.items():
                d = src / profile
                d.mkdir()
                meta = dict(pin=PIN, theme=profile.split("-")[0], viewport=dict(zip(("width", "height"), size)), dpr=1, warmupMs=2400, clockStepMs=16, flutterMainSha256="same", sourceIndexSha256="source", driverSha256="driver", motionDriverSha256="motion")
                (d / "capture.json").write_text(json.dumps(meta))
                for side in "rf":
                    if profile == "dark-393-1x" and side == "f":
                        continue
                    Image.new("RGB", size, "#efefef").save(d / f"glass-toast-basic-{side}.png")
            subprocess.run([sys.executable, str(Path(__file__).with_name("gallery_evidence.py")), str(src), str(dst), "--final"],check=True)
            payload = json.loads((dst / "manifest.json").read_text())
            self.assertEqual(sum(r["status"] == "captured" for r in payload["rows"]), 3)
            self.assertEqual(payload["rows"][-1]["status"], "incomplete pair")
            self.assertTrue((root / "output.html").is_file())
            with zipfile.ZipFile(root / "output.zip") as z:
                self.assertIsNone(z.testzip())
                self.assertNotIn("local-only.txt", z.namelist())
                self.assertNotIn("local-only.txt", z.read("SHA256SUMS.txt").decode())
                self.assertEqual(len([k for k in z.namelist() if k.startswith("captures/")]), 6)

    def test_final_keeps_dotted_bundle_directory_name(self):
        with tempfile.TemporaryDirectory() as name:
            root = Path(name)
            src = root / "input"
            src.mkdir()
            (src / "names.json").write_text('["glass-toast-basic"]')
            bundle = root / "bundle.v2"
            subprocess.run([sys.executable, str(Path(__file__).with_name("gallery_evidence.py")),
                            str(src), str(bundle), "--final"], check=True)
            self.assertTrue((root / "bundle.v2.html").is_file())
            with zipfile.ZipFile(root / "bundle.v2.zip") as z:
                self.assertIsNone(z.testzip())
            self.assertFalse((root / "bundle.html").exists())
            self.assertFalse((root / "bundle.zip").exists())


if __name__ == "__main__":
    unittest.main()
