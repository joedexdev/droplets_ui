"""Offline negative controls; no SDK commands or package registry calls."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import audit_release_inputs as audit


class ReleaseAuditTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        # Match the resolved SDK root used by the launcher audit on macOS.
        self.root = Path(self.temp.name).resolve()

    def test_sdk_version_wrong_revision_and_root(self):
        version = dict(audit.SDK, flutterRoot=str(self.root))
        audit.verify_version(version, self.root)
        for key in audit.SDK:
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, "SDK .* mismatch"):
                audit.verify_version(dict(version, **{key: "wrong"}), self.root)
        with self.assertRaisesRegex(ValueError, "root differs"):
            audit.verify_version(dict(version, flutterRoot=str(self.root / "other")), self.root)

    def test_sdk_stamps_and_drift(self):
        launcher = self.root / "bin/flutter"
        paths = dict(audit.STAMPS)
        paths.update({"bin/flutter": "launcher", "bin/cache/flutter_tools.snapshot": "tools",
                      "bin/cache/dart-sdk/bin/dart" + (".exe" if audit.os.name == "nt" else ""): "vm"})
        for name, data in paths.items():
            p = self.root / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(data, encoding="utf-8")
        with patch.object(audit.subprocess, "run", return_value=subprocess.CompletedProcess(
                [], 0, stdout=audit.SDK["frameworkRevision"])):
            before = audit.sdk_identity(self.root, launcher)
            (self.root / "bin/cache/flutter_tools.snapshot").write_text("changed")
            self.assertNotEqual(before, audit.sdk_identity(self.root, launcher))
            (self.root / "bin/cache/engine.stamp").write_text("wrong")
            with self.assertRaisesRegex(ValueError, "stamp mismatch"):
                audit.sdk_identity(self.root, launcher)

    def test_asset_bytes_rejected(self):
        self.assertEqual(audit.audit_assets({"NOTICE.md": b"exact"}, lambda _: b"exact")[0]["sha256"],
                         audit.sha(b"exact"))
        with self.assertRaisesRegex(ValueError, "bytes changed"):
            audit.audit_assets({"NOTICE.md": b"exact"}, lambda _: b"altered")
        with self.assertRaises(KeyError):
            audit.audit_assets({"NOTICE.md": b"exact"}, {}.__getitem__)

    def test_native_bundle_paths_and_apk_members(self):
        expected = {name: (audit.ROOT / audit.custody.EXAMPLE / name).read_bytes()
                    for name in audit.ASSET_PATHS}
        build = self.root / "build"
        for target, pattern in audit.BUNDLE_PATTERNS.items():
            with self.subTest(target=target):
                assets = build / pattern.replace("*", "test")
                for name, data in expected.items():
                    path = assets / name
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_bytes(data)
                result = audit.bundle_check(audit.ROOT, build, target)
                self.assertEqual(len(result["assets"]), len(expected))
                (assets / "NOTICE.md").write_bytes(b"wrong")
                with self.assertRaisesRegex(ValueError, "bytes changed"):
                    audit.bundle_check(audit.ROOT, build, target)
        apk = build / "app/outputs/flutter-apk/app-release.apk"
        apk.parent.mkdir(parents=True)
        with zipfile.ZipFile(apk, "w") as z:
            for name, data in expected.items():
                z.writestr("assets/flutter_assets/" + name, data)
        self.assertEqual(len(audit.bundle_check(audit.ROOT, build, "apk")["assets"]), len(expected))
        with zipfile.ZipFile(apk, "w") as z:
            z.writestr("assets/flutter_assets/NOTICE.md", expected["NOTICE.md"])
        with self.assertRaises(KeyError):
            audit.bundle_check(audit.ROOT, build, "apk")

    def package_fixture(self):
        package = self.root / "liquidglass_ui"
        entries = {"README.md": b"Preview", "pubspec.lock": b"locked",
                   "NOTICE.md": (audit.ROOT / "pkg/liquidglass_ui/NOTICE.md").read_bytes(),
                   "pubspec.yaml": b"name: liquidglass_ui\npublish_to: none\nflutter:\n  shaders:\n    - shaders/a.frag\n",
                   "lib/liquidglass_ui.dart": b"library;", "shaders/a.frag": b"shader",
                   "test/a.dart": b"test", "example/lib/main.dart": b"example"}
        for name, data in entries.items():
            p = package / name
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_bytes(data)
        return package, list(entries)

    def test_preview_reproducible_and_nonpublishable(self):
        package, names = self.package_fixture()
        a = audit.build_preview(package, names, self.root / "a.zip")
        b = audit.build_preview(package, list(reversed(names)), self.root / "b.zip")
        self.assertEqual(a, b)
        self.assertEqual((self.root / "a.zip").read_bytes(), (self.root / "b.zip").read_bytes())
        self.assertIn("Original-code LICENSE absent or placeholder", a["publicationBlockers"])
        self.assertIn("test/a.dart", a["excludedTrackedPaths"])
        with zipfile.ZipFile(self.root / "a.zip") as z:
            self.assertNotIn("example/lib/main.dart", z.namelist())
            self.assertEqual(z.read("NOTICE.md"), (package / "NOTICE.md").read_bytes())

    def test_preview_rejects_unreviewed_paths(self):
        package, names = self.package_fixture()
        for name in ("../bad", "/absolute", "lib/.env", "lib/data.bin", "unknown.pem"):
            with self.subTest(name=name), self.assertRaises(ValueError):
                audit.build_preview(package, names + [name], self.root / "bad.zip")

    def test_preview_rejects_secret_and_shader_omission(self):
        package, names = self.package_fixture()
        (package / "lib/liquidglass_ui.dart").write_bytes(b"-----BEGIN PRIVATE KEY-----")
        with self.assertRaisesRegex(ValueError, "credential marker"):
            audit.build_preview(package, names, self.root / "secret.zip")
        (package / "lib/liquidglass_ui.dart").write_bytes(b"library;")
        with self.assertRaisesRegex(ValueError, "Declared shader missing"):
            audit.build_preview(package, [n for n in names if n != "shaders/a.frag"], self.root / "missing.zip")

    def test_preview_accepts_approved_public_metadata(self):
        package, names = self.package_fixture()
        spec = package / "pubspec.yaml"
        spec.write_bytes(spec.read_bytes().replace(
            b"publish_to: none", b"version: 0.1.0-dev.1\nrepository: https://github.com/joedexdev/liquidglass_ui"))
        result = audit.build_preview(package, names, self.root / "public.zip")
        self.assertNotIn("publish_to: none (intentional)", result["publicationBlockers"])
        spec.write_bytes(spec.read_bytes().replace(b"https://github.com/joedexdev/liquidglass_ui",
                                                   b"https://example.invalid/liquidglass_ui"))
        with self.assertRaisesRegex(ValueError, "Publication guard changed"):
            audit.build_preview(package, names, self.root / "unapproved.zip")

    def test_preview_rejects_publication_guard_change(self):
        package, names = self.package_fixture()
        spec = package / "pubspec.yaml"
        spec.write_bytes(spec.read_bytes().replace(b"publish_to: none", b"publish_to: https://pub.dev"))
        with self.assertRaisesRegex(ValueError, "Publication guard changed"):
            audit.build_preview(package, names, self.root / "publish.zip")

    def test_preview_binds_checkout_payload_to_git_blob(self):
        package, names = self.package_fixture()
        objects = {n: audit.git_blob((package / n).read_bytes()) for n in names}
        result = audit.build_preview(package, names, self.root / "bound.zip",
                                     git_objects=objects)
        self.assertTrue(all(r["gitBlob"] == objects[r["path"]]
                            and not r["checkoutLineEndingsDiffer"]
                            for r in result["members"]))
        (package / "lib/liquidglass_ui.dart").write_bytes(b"unreviewed bytes")
        with self.assertRaisesRegex(ValueError, "differs from committed Git blob"):
            audit.build_preview(package, names, self.root / "drift.zip", git_objects=objects)

    def test_text_checkout_normalization_is_not_binary_wildcard(self):
        oid = audit.git_blob(b"line\n")
        self.assertTrue(audit.checkout_matches_blob("lib/a.dart", b"line\r\n", oid))
        self.assertFalse(audit.checkout_matches_blob("shaders/a.shaderbundle", b"line\r\n", oid))
        self.assertFalse(audit.checkout_matches_blob("lib/a.dart", b"other\r\n", oid))
        self.assertFalse(audit.checkout_matches_blob("lib/a.dart", b"\0\r\n", audit.git_blob(b"\0\n")))

    def test_preview_checks_source_again_after_archive_write(self):
        package, names = self.package_fixture()
        original = audit.read_payload
        observed = {}

        def mutate(name_package, name):
            data = original(name_package, name)
            if name == "lib/liquidglass_ui.dart":
                observed[name] = observed.get(name, 0) + 1
                if observed[name] == 2:
                    return b"changed after write"
            return data

        with patch.object(audit, "read_payload", side_effect=mutate):
            with self.assertRaisesRegex(ValueError, "changed during preview"):
                audit.build_preview(package, names, self.root / "post-drift.zip")

    def test_source_preview_refuses_checkout_output(self):
        with self.assertRaisesRegex(ValueError, "separate from the checkout"):
            audit.source_check(self.root, self.root / "preview")
        self.assertFalse((self.root / "preview").exists())


if __name__ == "__main__":
    unittest.main()
