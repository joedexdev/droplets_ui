"""Offline negative controls; synthetic fixtures are not runtime evidence."""
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import audit_dependency_notices as audit


class DependencyNoticeTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.project = self.root / "project"
        self.hosted = self.root / "hosted" / "pub.dev" / "sample-1.0.0"
        self.sdk = self.root / "sdk"
        self.lock = {
            "sample": {"source": "hosted", "dependency": "direct main",
                       "version": "1.0.0", "lockedArchiveSha256": "a" * 64}
        }
        self.manifest = {"packages": [
            self.package("project", self.project, {"pubspec.yaml": b"name: project\n"}),
            self.package("sample", self.hosted, {
                "pubspec.yaml": b"name: sample\nversion: 1.0.0\n",
                "LICENSE": b"synthetic license",
                "third_party/vendor/LICENSE": b"synthetic nested license",
                "PATENTS": b"synthetic patent notice",
            }),
        ]}

    def package(self, name, root, files):
        rows = []
        for relative, data in files.items():
            path = root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
            rows.append({"relativePath": relative, "path": str(path),
                         "bytes": len(data), "sha256": audit.digest(data)})
        return {"name": name, "rootPath": str(root), "files": rows}

    def inspect(self):
        retained = {}
        rows = audit.inspect(self.manifest, self.lock, "project", self.sdk,
                             lambda h, data: retained.setdefault(h, data))
        return rows, retained

    def test_nested_and_patent_retained_without_legal_approval(self):
        rows, retained = self.inspect()
        self.assertEqual(len(retained), 3)
        self.assertEqual(rows[1]["reviewStatus"], "license applicability review pending")
        self.assertEqual({n["path"] for n in rows[1]["noticeFiles"]},
                         {"LICENSE", "PATENTS", "third_party/vendor/LICENSE"})

    def test_changed_license_rejected(self):
        (self.hosted / "LICENSE").write_bytes(b"altered")
        with self.assertRaisesRegex(ValueError, "identity mismatch"):
            self.inspect()

    def test_missing_hosted_license_rejected(self):
        self.manifest["packages"][1]["files"] = [
            f for f in self.manifest["packages"][1]["files"] if f["relativePath"] != "LICENSE"
        ]
        with self.assertRaisesRegex(ValueError, "root license missing"):
            self.inspect()

    def test_manifest_path_mismatch_rejected(self):
        self.manifest["packages"][1]["files"][1]["path"] = str(self.project / "pubspec.yaml")
        with self.assertRaisesRegex(ValueError, "member path mismatch"):
            self.inspect()

    def test_lock_closure_mismatch_rejected(self):
        self.lock["unresolved"] = dict(self.lock["sample"])
        with self.assertRaisesRegex(ValueError, "names differ"):
            self.inspect()

    def test_version_mismatch_rejected_even_with_matching_bytes(self):
        path = self.hosted / "pubspec.yaml"
        data = b"name: sample\nversion: 9.0.0\n"
        path.write_bytes(data)
        row = self.manifest["packages"][1]["files"][0]
        row.update(bytes=len(data), sha256=audit.digest(data))
        with self.assertRaisesRegex(ValueError, "pubspec version mismatch"):
            self.inspect()

    def test_unsafe_member_rejected(self):
        row = self.manifest["packages"][1]["files"][1]
        row["relativePath"] = "../LICENSE"
        with self.assertRaisesRegex(ValueError, "Unsafe manifest member"):
            self.inspect()

    def test_flutter_gpu_requires_engine_cache_root(self):
        self.lock["flutter_gpu"] = {"source": "sdk", "dependency": "direct main",
                                   "version": "0.0.0", "lockedArchiveSha256": None}
        gpu = self.sdk / "bin/cache/pkg/flutter_gpu"
        self.manifest["packages"].append(self.package(
            "flutter_gpu", gpu, {"pubspec.yaml": b"name: flutter_gpu\n"}))
        with patch.object(audit, "sdk_license", return_value=(b"candidate", "b" * 64)):
            rows, retained = self.inspect()
        self.assertEqual(rows[-1]["sdkParentLicenseCandidate"]["status"],
                         "verified parent license candidate; applicability review pending")
        self.assertIn(audit.digest(b"candidate"), retained)
        self.manifest["packages"][-1] = self.package(
            "flutter_gpu", self.sdk / "packages/flutter_gpu",
            {"pubspec.yaml": b"name: flutter_gpu\n"})
        with self.assertRaisesRegex(ValueError, "Wrong SDK dependency root"):
            self.inspect()


if __name__ == "__main__":
    unittest.main()
