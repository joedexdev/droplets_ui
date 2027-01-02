"""Offline tests for the optional Gallery web release pass."""
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import unittest

from check_font_coverage import FONTS, cmap
from optimize_gallery import (
    BOOT, FONT_HEADER_TIMEOUT_MS, FONT_RETRY_DELAYS_MS, FONT_SAFETY_RESTORE_MS,
    FONT_STALL_TIMEOUT_MS, LANDING_SHADERS, SUBSETS, font_retry_script, prepare,
    repertoire, version_tree,
)


class GalleryReleaseTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.web = Path(directory.name)
        (self.web / 'index.html').write_text('<html>' + BOOT + '</html>')
        config = {
            'mainWasmPath': 'main.dart.wasm', 'mainJsPath': 'main.dart.js',
            'jsSupportRuntimePath': 'main.dart.mjs',
        }
        for name in (*config.values(), 'canvaskit/skwasm.wasm'):
            dest = self.web / name
            dest.parent.mkdir(exist_ok=True)
            dest.write_text(name)
        (self.web / 'flutter_bootstrap.js').write_text(
            '/*dart2js dart2wasm*/' + json.dumps(config, separators=(',', ':')) + '\n_flutter.loader.load({});')
        assets = self.web / 'assets'
        font_dir = assets / 'assets/fonts'
        font_dir.mkdir(parents=True)
        for font in FONTS:
            shutil.copyfile(font, font_dir / font.name)
        fonts = [{'fonts': [{'asset': 'assets/fonts/' + f.name}]} for f in FONTS]
        self.manifest = assets / 'FontManifest.json'
        self.manifest.write_text(json.dumps(fonts))
        shaders = assets / 'packages/demo/shaders'
        shaders.mkdir(parents=True)
        for name in LANDING_SHADERS:
            (shaders / (name + '.frag')).write_text('{}')

    def test_paths_and_data_both_determine_cache_version(self):
        engine = version_tree(self.web, 'canvaskit')
        file = self.web / 'canvaskit/skwasm.wasm'
        file.write_bytes(b'another release')
        changed = version_tree(self.web, 'canvaskit')
        self.assertNotEqual(engine, changed)
        file.rename(file.with_name('different.wasm'))
        renamed = version_tree(self.web, 'canvaskit')
        self.assertNotIn(renamed, (engine, changed))
        self.assertEqual((self.web / engine / 'canvaskit/skwasm.wasm').read_bytes(),
                         b'canvaskit/skwasm.wasm')

    def test_repertoire_includes_escape_forms(self):
        (self.web / 'demo.dart').write_text(r'ğ \u2318 \u{1f50d}')
        self.assertTrue({ord('ğ'), 0x2318, 0x1f50d} <= repertoire([self.web]))

    def test_no_partial_edit_for_wrong_build(self):
        (self.web / 'main.dart.wasm').unlink()
        original = self.manifest.read_bytes()
        with self.assertRaisesRegex(ValueError, 'Missing release'):
            prepare(self.web)
        self.assertEqual(self.manifest.read_bytes(), original)

    def test_rejects_escaping_font_path(self):
        self.manifest.write_text('[{"fonts":[{"asset":"../outside.ttf"}]}]')
        with self.assertRaisesRegex(ValueError, 'Invalid font path'):
            prepare(self.web)

    def test_subset_coverage_and_immutable_originals(self):
        from check_font_coverage import SOURCE_ROOTS
        prepare(self.web)
        page = (self.web / 'index.html').read_text()
        self.assertNotIn(BOOT, page)
        for name in ('assets/FontManifest.json', 'canvaskit/skwasm.wasm'):
            copy, = (self.web / 'v').glob('*/' + name)
            self.assertEqual(copy.read_bytes(), (self.web / name).read_bytes())
            self.assertIn('v/' + copy.relative_to(self.web / 'v').parts[0] + '/', page)
        for name in ('main.dart.wasm', 'main.dart.mjs', 'main.dart.js'):
            self.assertIn(name + '?v=' + hashlib.sha256(name.encode()).hexdigest()[:24], page)
        points = repertoire(SOURCE_ROOTS)
        for entry, font in zip(json.loads(self.manifest.read_text()), FONTS, strict=True):
            face = entry['fonts'][0]['asset']
            dest = self.web / 'assets' / face
            self.assertIn('assets/' + face, page)
            self.assertEqual((dest.parent / font.name).read_bytes(), font.read_bytes())
            self.assertTrue(cmap(font) & points <= cmap(dest))
            if font.name in SUBSETS:
                self.assertLess(dest.stat().st_size, font.stat().st_size)
                self.assertIn(hashlib.sha256(dest.read_bytes()).hexdigest()[:16], face)
            else:
                self.assertEqual(dest.name, font.name)
        retry_idx = page.index('window.fetch = wrapped;')
        loader_idx = page.index('_flutter.loader.load(')
        preload_idx = page.index("hint.rel = 'preload'")
        self.assertLess(retry_idx, loader_idx)
        self.assertLess(loader_idx, preload_idx)
        expected_fonts = ['assets/' + e['fonts'][0]['asset']
                          for e in json.loads(self.manifest.read_text())]
        config = json.loads(page.split('const config = ', 1)[1].split(';', 1)[0])
        self.assertEqual(config['fonts'], expected_fonts)
        self.assertEqual(config['headers'], FONT_HEADER_TIMEOUT_MS)
        self.assertEqual(config['stall'], FONT_STALL_TIMEOUT_MS)
        self.assertEqual(config['delays'], list(FONT_RETRY_DELAYS_MS))
        self.assertEqual(config['restore'], FONT_SAFETY_RESTORE_MS)
        self.assertNotIn('assets/FontManifest.json', page.split('<script>', 2)[1])
        self.assertNotIn('.frag', page.split('<script>', 2)[1])
        with self.assertRaisesRegex(ValueError, 'fresh Gallery'):
            prepare(self.web)

    def test_font_retry_script_is_scoped_and_inline_safe(self):
        script = font_retry_script('v/0123456789abcdef01234567/', ['assets/a.ttf', 'assets/b.otf'])
        self.assertTrue(script.startswith('<script>\n'))
        self.assertTrue(script.endswith('</script>'))
        body = script[len('<script>\n'):-len('</script>')]
        self.assertNotIn('</script', body.lower())
        self.assertIn('window.fetch = orig;', body)
        self.assertIn("cache: 'reload'", body)
        self.assertIn("addEventListener('flutter-first-frame'", body)
        self.assertIn('remaining.delete(href);', body)
        self.assertGreaterEqual(FONT_STALL_TIMEOUT_MS, 3000)
        self.assertGreaterEqual(FONT_HEADER_TIMEOUT_MS, FONT_STALL_TIMEOUT_MS)
        self.assertLessEqual(len(FONT_RETRY_DELAYS_MS), 3)


if __name__ == '__main__':
    unittest.main()
