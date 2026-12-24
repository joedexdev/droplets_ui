from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import create_dependency_manifest as manifest


class DependencyManifestTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        # macOS may expose its temporary directory through the /var symlink.
        self.root = Path(self.temp.name).resolve()
        self.stage = self.root / "stage" / "liquidglass_ui"
        self.example = self.stage / "example"
        self.dart_tool = self.example / ".dart_tool"
        self.package = self.root / "pub-cache" / "sample-1.0.0"
        self.dart_tool.mkdir(parents=True)
        (self.package / "lib").mkdir(parents=True)
        (self.package / "lib" / "sample.dart").write_text(
            "const value = 1;\n", encoding="utf-8"
        )
        (self.package / "LICENSE").write_text("MIT\n", encoding="utf-8")
        self.pubspec = self.example / "pubspec.yaml"
        self.lock = self.example / "pubspec.lock"
        self.pubspec.write_text("name: example\n", encoding="utf-8")
        self.lock.write_text("packages: {}\n", encoding="utf-8")
        self.config = self.dart_tool / "package_config.json"
        self.config.write_text(
            json.dumps(
                {
                    "configVersion": 2,
                    "packages": [
                        {
                            "name": "sample",
                            "rootUri": self.package.as_uri() + "/",
                            "packageUri": "lib/",
                            "languageVersion": "3.0",
                        }
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.identity = self.root / "source-identity.json"
        self.identity.write_text(
            json.dumps(
                {
                    "pin": manifest.PIN,
                    "sourceDigest": "a" * 64,
                    "staged": str(self.stage),
                    "files": {
                        "example/pubspec.yaml": manifest.sha256_file(self.pubspec),
                        "example/pubspec.lock": manifest.sha256_file(self.lock),
                    },
                }
            ),
            encoding="utf-8",
        )

    def tearDown(self) -> None:
        self.temp.cleanup()

    def build(self) -> dict:
        return manifest.build_manifest(
            self.config, self.pubspec, self.lock, self.identity
        )

    def test_records_actual_package_config_and_every_resolved_file(self) -> None:
        result = self.build()
        self.assertEqual(result["pin"], manifest.PIN)
        self.assertEqual(result["sourceDigest"], "a" * 64)
        self.assertEqual(result["packageCount"], 1)
        self.assertEqual(result["fileCount"], 2)
        self.assertEqual(
            {row["relativePath"] for row in result["packages"][0]["files"]},
            {"LICENSE", "lib/sample.dart"},
        )
        self.assertEqual(result["packageConfigSha256"], manifest.sha256_file(self.config))
        self.assertEqual(result["lockSha256"], manifest.sha256_file(self.lock))

    def test_resolved_byte_change_changes_package_digest(self) -> None:
        before = self.build()["resolvedPackagesSha256"]
        (self.package / "lib" / "sample.dart").write_text(
            "const value = 2;\n", encoding="utf-8"
        )
        after = self.build()["resolvedPackagesSha256"]
        self.assertNotEqual(before, after)

    def test_wrong_upstream_pin_is_rejected(self) -> None:
        value = json.loads(self.identity.read_text(encoding="utf-8"))
        value["pin"] = "0" * 40
        self.identity.write_text(json.dumps(value), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "exact upstream pin"):
            self.build()

    def test_duplicate_package_names_are_rejected(self) -> None:
        value = json.loads(self.config.read_text(encoding="utf-8"))
        value["packages"].append(dict(value["packages"][0]))
        self.config.write_text(json.dumps(value), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "unique"):
            self.build()

    def test_non_local_package_uri_is_rejected(self) -> None:
        value = json.loads(self.config.read_text(encoding="utf-8"))
        value["packages"][0]["rootUri"] = "https://example.invalid/package"
        self.config.write_text(json.dumps(value), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Non-local"):
            self.build()

    def test_missing_resolved_root_is_rejected(self) -> None:
        value = json.loads(self.config.read_text(encoding="utf-8"))
        value["packages"][0]["rootUri"] = (self.root / "missing").as_uri() + "/"
        self.config.write_text(json.dumps(value), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "missing or a reparse"):
            self.build()

    def test_relative_linked_package_ancestor_is_rejected(self) -> None:
        linked = self.root / "linked-cache"
        try:
            linked.symlink_to(self.package.parent, target_is_directory=True)
        except OSError as error:
            self.skipTest(f"Host does not permit test symlink: {error}")
        value = json.loads(self.config.read_text(encoding="utf-8"))
        value["packages"][0]["rootUri"] = Path(
            os.path.relpath(linked / self.package.name, self.dart_tool)
        ).as_posix() + "/"
        self.config.write_text(json.dumps(value), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Reparse point"):
            self.build()

    def test_remote_file_root_is_rejected(self) -> None:
        value = json.loads(self.config.read_text(encoding="utf-8"))
        value["packages"][0]["rootUri"] = "file://remote-host/package/"
        self.config.write_text(json.dumps(value), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Non-local"):
            self.build()

    def test_build_transition_preserves_authored_and_external_bytes(self) -> None:
        identity = manifest.read_json(self.identity)
        config = manifest.read_json(self.config)
        for name, root in (("liquidglass_ui", self.stage), ("liquidglass_ui_example", self.example)):
            config["packages"].append({"name": name, "rootUri": root.as_uri() + "/",
                                       "packageUri": "lib/", "languageVersion": "3.0"})
        self.config.write_text(json.dumps(config), encoding="utf-8")
        before = self.build()
        generated = self.example / "windows/flutter/ephemeral/generated_config.cmake"
        generated.parent.mkdir(parents=True)
        generated.write_text("generated", encoding="utf-8")
        result = manifest.verify_build_transition(before, self.build(), identity)
        self.assertEqual(result["status"], "verified")
        self.assertEqual(len(result["generatedLocalDeltas"]), 2)
        (self.package / "lib/sample.dart").write_text("changed", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "external dependency bytes"):
            manifest.verify_build_transition(before, self.build(), identity)

    def test_build_transition_rejects_unmanifested_authored_file(self) -> None:
        identity = manifest.read_json(self.identity)
        config = manifest.read_json(self.config)
        for name, root in (("liquidglass_ui", self.stage), ("liquidglass_ui_example", self.example)):
            config["packages"].append({"name": name, "rootUri": root.as_uri() + "/",
                                       "packageUri": "lib/", "languageVersion": "3.0"})
        self.config.write_text(json.dumps(config), encoding="utf-8")
        before = self.build()
        (self.example / "lib").mkdir()
        (self.example / "lib/extra.dart").write_text("added", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Unmanifested local package file"):
            manifest.verify_build_transition(before, self.build(), identity)


if __name__ == "__main__":
    unittest.main()
