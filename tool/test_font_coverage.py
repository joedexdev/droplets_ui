"""Offline font coverage regression test using the actual bundled cmaps."""
import sys
import tempfile
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "pkg/droplets_ui/example/tool"))
import check_font_coverage as fonts


class FontCoverageTest(unittest.TestCase):
    def test_all_ui_and_source_symbols_have_offline_font_glyphs(self):
        chars, glyphs = fonts.check()
        self.assertGreater(chars, 20)
        self.assertGreater(glyphs, 1000)

    def test_missing_glyph_fixture_is_rejected(self):
        covered = set()
        for font in fonts.FONTS:
            covered |= fonts.cmap(font)
        missing = next(cp for cp in range(0xE000, 0xF900) if cp not in covered)
        with tempfile.TemporaryDirectory(dir=fonts.ROOT) as tmp:
            fixture = Path(tmp) / "missing_glyph_fixture.dart"
            fixture.write_text(f"const symbol = '{chr(missing)}';\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "lack bundled offline glyphs"):
                fonts.check(roots=(Path(tmp),))

    def test_empty_font_path_list_reports_missing_assets(self):
        with self.assertRaisesRegex(ValueError, "Missing bundled font assets"):
            fonts.check(fonts=(fonts.EXAMPLE / "assets/fonts/missing.ttf",), roots=())


if __name__ == "__main__":
    unittest.main()
