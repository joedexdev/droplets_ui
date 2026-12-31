"""Regression tests for the static consumer documentation (no external network)."""
import functools
import http.server
import json
import re
import threading
import unittest
import urllib.request
from pathlib import Path

import agent_docs as docs


class QuietFiles(http.server.SimpleHTTPRequestHandler):
    # Some platforms do not declare .md; production may use text/plain instead.
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".md": "text/markdown"}

    def log_message(self, *args):
        pass


class AgentDocsTest(unittest.TestCase):
    def test_checkbox_examples_link_direct_and_transitive_helpers_once(self):
        page = docs.build()[docs.WEB / "agents/components/checkbox.md"]
        for name in ("catalog_demos/reference_controls.dart", "catalog_appearance.dart"):
            self.assertEqual(page.count(docs.raw(docs.GALLERY / "lib" / name)), 1)

    def test_registry_rejects_missing_and_cyclic_dependencies(self):
        registry = docs.runpy.run_path(str(docs.CLI / "tool/build_registry.py"))
        registry["validate_catalog"]()
        deps = registry["DEPENDENCIES"]
        deps["button"] = ["missing-widget"]
        with self.assertRaisesRegex(ValueError, "missing-widget"):
            registry["validate_catalog"]()
        deps["button"] = ["settings-card"]
        with self.assertRaisesRegex(ValueError, "Invalid registry dependency"):
            registry["validate_catalog"]()

    def test_all_discovery_locations_match_and_cover_every_installer_id(self):
        expected = docs.build()
        index = expected[docs.WEB / "llms.txt"]
        for root in (docs.ROOT, docs.CORE, docs.CLI, docs.WEB):
            self.assertEqual((root / "llms.txt").read_text(), index)
        ids = re.findall(r"/agents/components/([a-z-]+)\.md\)", index)
        self.assertCountEqual(ids, docs.INTENT)
        self.assertEqual(len(ids), len(set(ids)))
        self.assertIn("<link rel=\"alternate\" type=\"text/plain\" href=\"llms.txt\"", (docs.WEB / "index.html").read_text())
        for path, content in expected.items():
            self.assertEqual(path.read_text(), content, path)

    def test_every_catalog_recipe_references_valid_sources_and_ids(self):
        recipes = json.loads((docs.CLI / "gallery_commands.json").read_text())
        registry = docs.runpy.run_path(str(docs.CLI / "tool/build_registry.py"))
        direct = set().union(*[set(ids) for ids in recipes.values()])
        covered = set().union(*(registry["resolve_dependencies"](name) for name in direct))
        self.assertEqual(covered, set(docs.INTENT))
        for source, ids in recipes.items():
            self.assertTrue((docs.GALLERY / source).is_file(), source)
            self.assertTrue(set(ids) <= set(docs.INTENT), source)
        self.assertIn("droplet add slider --dry-run", (docs.WEB / "agents/components/slider.md").read_text())
        self.assertIn("droplet add range-slider --dry-run", (docs.WEB / "agents/components/range-slider.md").read_text())

    def test_a_no_javascript_client_can_follow_every_generated_link(self):
        with http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(QuietFiles, directory=docs.WEB)) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                for path, content in docs.build().items():
                    if not path.is_relative_to(docs.WEB):
                        continue
                    route = path.relative_to(docs.WEB).as_posix()
                    with urllib.request.urlopen(f"http://127.0.0.1:{server.server_port}/{route}", timeout=5) as response:
                        self.assertIn(response.headers.get_content_type(), ("text/plain", "text/markdown"))
                        self.assertEqual(response.read().decode(), content)
                    self.assertTrue(content.startswith("# "))
                    for link in re.findall(r"\]\((https://[^)]+)\)", content):
                        if link.startswith(docs.SITE + "/"):
                            self.assertTrue((docs.WEB / link[len(docs.SITE) + 1:]).is_file(), link)
                        elif link.startswith(docs.RAW):
                            self.assertTrue((docs.ROOT / link[len(docs.RAW):]).is_file(), link)
                        else:
                            self.assertRegex(link, r"^https://pub\.dev/packages/droplets_ui(?:_cli)?/versions/[0-9.a-z-]+$")
            finally:
                server.shutdown()
                thread.join()


if __name__ == "__main__":
    unittest.main()
