"""Fast negative controls for the source-only notice/lock checker."""

import unittest
import re

import check_notice_custody as custody


class NoticeTests(unittest.TestCase):
    def setUp(self):
        self.notice = (custody.ROOT / 'pkg/liquidglass_ui/NOTICE.md').read_bytes()
        self.lock = (custody.ROOT / custody.LOCKS[0]).read_text(encoding='utf-8')

    def test_full_notice_text_and_line_endings(self):
        for data in (self.notice, custody.normalized(self.notice).replace(b'\n', b'\r\n')):
            custody.notice_blocks(data, custody.CORE_BLOCKS, 'baseline')

    def test_notice_rejects_one_changed_license_word(self):
        changed = self.notice.replace(b'Permission is hereby granted', b'Permission is hereby removed', 1)
        self.assertNotEqual(changed, self.notice)
        with self.assertRaisesRegex(ValueError, 'complete notice blocks'):
            custody.notice_blocks(changed, custody.CORE_BLOCKS, 'changed')

    def test_notice_rejects_missing_unresolved_status(self):
        changed = self.notice.replace(b'website/demo lineage and other borrowed material remain unresolved.',
                                      b'website/demo lineage and other borrowed material are resolved.', 1)
        self.assertNotEqual(changed, self.notice)
        with self.assertRaisesRegex(ValueError, 'missing status'):
            custody.notice_blocks(changed, custody.CORE_BLOCKS, 'changed')

    def test_glimm_notice_in_all_deliverables(self):
        paths = (
            ('NOTICE.md', custody.EXAMPLE_BLOCKS),
            ('pkg/liquidglass_ui/NOTICE.md', custody.CORE_BLOCKS),
            ('pkg/liquidglass_ui_cli/NOTICE.md', custody.CORE_BLOCKS),
            ('pkg/liquidglass_ui_gpu/NOTICE.md', custody.CORE_BLOCKS),
            ('pkg/liquidglass_ui/example/NOTICE.md', custody.EXAMPLE_BLOCKS),
        )
        for path, expected in paths:
            with self.subTest(path=path):
                data = custody.normalized((custody.ROOT / path).read_bytes())
                custody.notice_blocks(data, expected, path)
                blocks = re.findall(rb'^```text\n(.*?)^```$', data, re.M | re.S)
                glimm = [block for block in blocks
                         if b'Copyright (c) 2026 Noman Ijaz - iamnoman.com' in block]
                self.assertEqual(len(glimm), 1)
                self.assertEqual(len(glimm[0]), 1082)
                self.assertEqual(custody.digest(glimm[0]), custody.GLIMM_LICENSE_SHA256)

    def test_glimm_notice_rejects_changed_copyright(self):
        changed = self.notice.replace(b'2026 Noman Ijaz - iamnoman.com',
                                      b'2025 Noman Ijaz - iamnoman.com', 1)
        self.assertNotEqual(changed, self.notice)
        with self.assertRaisesRegex(ValueError, 'complete notice blocks'):
            custody.notice_blocks(changed, custody.CORE_BLOCKS, 'changed glimm')

    def test_glimm_notice_rejects_missing_block(self):
        data = custody.normalized(self.notice)
        block = next(block for block in re.findall(rb'^```text\n(.*?)^```$', data, re.M | re.S)
                     if custody.digest(block) == custody.GLIMM_LICENSE_SHA256)
        changed = data.replace(b'```text\n' + block + b'```\n', b'', 1)
        self.assertNotEqual(changed, data)
        with self.assertRaisesRegex(ValueError, 'complete notice blocks'):
            custody.notice_blocks(changed, custody.CORE_BLOCKS, 'missing glimm')

    def test_glimm_notice_rejects_distribution_claim(self):
        data = custody.normalized(self.notice)
        changed = data.replace(b'It does not\nestablish permission',
                               b'It does\nestablish permission', 1)
        self.assertNotEqual(changed, data)
        with self.assertRaisesRegex(ValueError, 'missing status'):
            custody.notice_blocks(changed, custody.CORE_BLOCKS, 'changed scope')

    def test_lock_rejects_invalid_hosted_hash(self):
        sha = custody.KNOWN_PACKAGES['material_ui'][1]
        changed = self.lock.replace(sha, 'abc', 1)
        self.assertNotEqual(changed, self.lock)
        with self.assertRaisesRegex(ValueError, 'invalid hosted archive hash'):
            custody.lock_entries(changed, 'changed lock')

    def test_lock_rejects_unreviewed_host(self):
        changed = self.lock.replace('https://pub.dev', 'https://example.invalid', 1)
        with self.assertRaisesRegex(ValueError, 'unreviewed hosted source'):
            custody.lock_entries(changed, 'changed lock')

    def test_widgets_consumer_rejects_ui_or_optional_gpu_drift(self):
        entries = {'liquidglass_ui': ('0.0.1', None)}
        custody.check_package_policy(custody.WIDGETS_LOCK, entries)
        for package in ('material_ui', 'cupertino_ui', 'flutter_gpu', 'liquidglass_ui_gpu'):
            with self.subTest(package=package), self.assertRaises(ValueError):
                custody.check_package_policy(custody.WIDGETS_LOCK, {**entries, package: ('1', None)})

    def test_material_oracles_still_require_pins_but_gpu_experiments_forbid_them(self):
        for lock in (custody.CONSUMER_LOCK, custody.EXAMPLE / 'pubspec.lock', custody.LOCKS[0]):
            with self.subTest(lock=lock), self.assertRaisesRegex(ValueError, 'reviewed dependency changed'):
                custody.check_package_policy(lock, {'liquidglass_ui': ('0.0.1', None)})
        for lock in custody.NON_MATERIAL_LOCKS:
            with self.subTest(lock=lock), self.assertRaisesRegex(ValueError, 'extracted UI packages'):
                custody.check_package_policy(lock, dict(custody.KNOWN_PACKAGES))

    def test_private_cli_lock_remains_standalone(self):
        entries = custody.lock_entries(
            (custody.ROOT / custody.CLI_LOCK).read_text(encoding='utf-8'),
            custody.CLI_LOCK,
        )
        custody.check_package_policy(custody.CLI_LOCK, entries)
        with self.assertRaisesRegex(ValueError, 'standalone Dart tooling'):
            custody.check_package_policy(custody.CLI_LOCK, {**entries, 'flutter': ('1', None)})

    def test_gallery_shiki_lock_is_reviewed(self):
        path = custody.EXAMPLE / 'pubspec.lock'
        entries = custody.lock_entries(
            (custody.ROOT / path).read_text(encoding='utf-8'), path)
        custody.check_package_policy(path, entries)
        with self.assertRaisesRegex(ValueError, 'Gallery Shiki dependency changed'):
            custody.check_package_policy(path, {**entries, 'shiki_flutter': ('0', None)})

    def test_known_dependency_archive(self):
        packages = custody.lock_entries(self.lock, 'baseline lock')
        for name, expected in custody.KNOWN_PACKAGES.items():
            self.assertEqual(packages[name], expected)


if __name__ == '__main__':
    unittest.main()
