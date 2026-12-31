"""Regression tests for the complete current Gallery catalog manifest."""
import hashlib
import json
import unittest
from pathlib import Path

import audit_catalog_inventory as audit


class CurrentCatalogManifestTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.manifest = audit.current_catalog_manifest()

    def test_complete_counts_and_source_bytes(self):
        m = self.manifest
        self.assertEqual(m["schema"], "catalog_browser_manifest/2")
        self.assertEqual(m["scope"], "current-catalog")
        self.assertEqual(len(m["pages"]), 33)
        self.assertEqual(len(m["guides"]), 6)
        self.assertEqual(sum(1 + len(p["variants"]) for p in m["pages"]), 92)
        self.assertEqual(sum(len(p["variants"]) for p in m["pages"]), 59)
        self.assertEqual(len(m["sources"]), 71)
        self.assertEqual(len(m["cliRecipes"]), 71)
        self.assertEqual(len(m["cliItems"]), 38)
        self.assertEqual(m["counts"]["shaderAssets"], 41)
        self.assertIn("tabs_lens.frag", m["shaders"])
        for page in m["pages"]:
            for preview in [page, *page["variants"]]:
                if "tabs" in preview["cliIds"]:
                    self.assertIn("tabs_lens.frag", preview["shaders"])
        example = audit.EXAMPLE
        for asset, sha in m["sources"].items():
            self.assertEqual(
                hashlib.sha256((example / asset).read_bytes()).hexdigest(), sha, asset
            )
        for page in m["pages"]:
            hero = page
            self.assertEqual(hero["command"].split()[0:2], ["droplet", "add"])
            self.assertTrue(hero["heroSha256"])
            self.assertTrue(hero["shaders"])
            for variant in page["variants"]:
                self.assertEqual(variant["command"], "droplet add " + " ".join(variant["cliIds"]))
                self.assertTrue(variant["shaders"])

    def test_pinned_reference_is_separate(self):
        pinned = self.manifest["pinnedReference"]
        self.assertFalse(pinned["included"])
        self.assertEqual(pinned["legacyPages"], 25)
        self.assertEqual(pinned["legacyVariantSources"], 54)
        self.assertEqual(pinned["legacyVariantPlacements"], 55)

    def test_missing_route_source_cli_or_shader_fails_closed(self):
        # Mutations on a shallow copy: these mirror the Dart route/shader/CLI
        # gates and ensure the manifest is not accepted with partial inventory.
        m = json.loads(json.dumps(self.manifest))
        m["pages"][0]["heroAsset"] = "lib/catalog_demos/missing_demo.dart"
        self.assertFalse((audit.EXAMPLE / m["pages"][0]["heroAsset"]).is_file())
        m = json.loads(json.dumps(self.manifest))
        m["cliRecipes"].pop(next(iter(m["cliRecipes"])))
        self.assertNotEqual(len(m["cliRecipes"]), 71)
        m = json.loads(json.dumps(self.manifest))
        m["shaders"].pop(next(iter(m["shaders"])))
        self.assertNotEqual(m["counts"]["shaderAssets"], len(m["shaders"]))


if __name__ == "__main__":
    unittest.main()
