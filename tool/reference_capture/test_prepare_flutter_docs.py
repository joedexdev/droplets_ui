import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest

from prepare_flutter_docs import reviewed_members


class ReviewedMembershipTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.package = self.root / 'pkg/liquidglass_ui'
        (self.package / 'lib').mkdir(parents=True)
        (self.package / 'shaders').mkdir()
        (self.package / 'lib/a.dart').write_bytes(b'void a() {}\n')
        (self.package / 'shaders/a.shaderbundle').write_bytes(b'\x00\r\n')
        (self.package / 'README.md').write_bytes(b'reviewed\n')
        (self.package / 'unselected.txt').write_bytes(b'not staged\n')
        self.git('init', '-q')
        self.git('config', 'core.autocrlf', 'false')
        self.git('add', '.')
        self.git('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid',
                 'commit', '-qm', 'fixture')

    def git(self, *args):
        return subprocess.check_output(['git', '-C', str(self.root), *args])

    def check(self, names=('README.md', 'lib/a.dart', 'shaders/a.shaderbundle')):
        selected = {name: hashlib.sha256((self.package / name).read_bytes()).hexdigest()
                    for name in names}
        return reviewed_members(self.root, 'pkg/liquidglass_ui', ['README.md'],
                                ['lib', 'shaders'], selected)

    def test_committed_members_and_checkout_line_endings(self):
        (self.package / 'lib/a.dart').write_bytes(b'void a() {}\r\n')
        head, objects = self.check()
        self.assertEqual(head, self.git('rev-parse', 'HEAD').decode().strip())
        self.assertEqual(set(objects), {'README.md', 'lib/a.dart', 'shaders/a.shaderbundle'})

    def test_untracked_selected_file_rejected(self):
        (self.package / 'lib/extra.dart').write_bytes(b'void extra() {}\n')
        with self.assertRaisesRegex(ValueError, 'membership differs'):
            self.check(('README.md', 'lib/a.dart', 'shaders/a.shaderbundle', 'lib/extra.dart'))

    def test_missing_committed_member_rejected(self):
        with self.assertRaisesRegex(ValueError, 'membership differs'):
            self.check(('README.md', 'lib/a.dart'))

    def test_changed_text_and_binary_rejected(self):
        (self.package / 'lib/a.dart').write_bytes(b'void b() {}\n')
        with self.assertRaisesRegex(ValueError, 'bytes differ'):
            self.check()
        (self.package / 'lib/a.dart').write_bytes(b'void a() {}\n')
        (self.package / 'shaders/a.shaderbundle').write_bytes(b'\x00\n')
        with self.assertRaisesRegex(ValueError, 'bytes differ'):
            self.check()


if __name__ == '__main__':
    unittest.main()
