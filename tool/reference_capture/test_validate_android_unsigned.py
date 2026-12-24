from pathlib import Path
import tempfile
import unittest
import zipfile

from validate_android_unsigned import inspect_unsigned_apk, signing_tasks, verify_resolution


class UnsignedAndroidTest(unittest.TestCase):
    def apk(self, directory, extra=()):
        path = Path(directory) / 'fixture.apk'
        with zipfile.ZipFile(path, 'w') as z:
            for name in ('AndroidManifest.xml', 'classes.dex', 'assets/flutter_assets/NOTICE.md',
                         *(f'lib/{abi}/{lib}' for abi in ('armeabi-v7a', 'arm64-v8a', 'x86_64')
                           for lib in ('libapp.so', 'libflutter.so')), *extra):
                z.writestr(name, b'fixture')
        return path

    def test_unsigned_inventory(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(inspect_unsigned_apk(self.apk(d))['abiCount'], 3)

    def test_v1_signing_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaisesRegex(ValueError, 'signing entries'):
                inspect_unsigned_apk(self.apk(d, ['META-INF/CERT.RSA']))

    def test_v2_signing_block_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            p = self.apk(d)
            with zipfile.ZipFile(p) as z:
                central = z.start_dir
            raw = p.read_bytes()
            # Synthetic marker at the exact central-directory boundary.
            eocd = raw.rfind(b'PK\x05\x06')
            changed = bytearray(raw[:central] + b'APK Sig Block 42' + raw[central:])
            changed[eocd + 16 + 16:eocd + 16 + 20] = (central + 16).to_bytes(4, 'little')
            p.write_bytes(changed)
            with self.assertRaisesRegex(ValueError, 'signing block'):
                inspect_unsigned_apk(p)

    def test_signing_graph(self):
        base = ':app:compileFlutterBuildRelease SKIPPED\n:app:assembleRelease SKIPPED\n'
        self.assertEqual(signing_tasks(base), [])
        self.assertEqual(signing_tasks(':app:validateSigningRelease SKIPPED\n' + base),
                         [':app:validateSigningRelease'])
        with self.assertRaisesRegex(ValueError, 'dry-run'):
            signing_tasks('BUILD SUCCESSFUL')

    def test_external_resolution_drift(self):
        base = {key: 'fixture' for key in ('pin', 'sourceDigest', 'staged', 'packageConfigSha256',
                   'pubspecSha256', 'lockSha256', 'packageConfigVersion')}
        before = {**base, 'packages': [{'name': 'external', 'sha256': 'before'}]}
        after = {**base, 'packages': [{'name': 'external', 'sha256': 'after'}]}
        with self.assertRaisesRegex(ValueError, 'External Dart dependency'):
            verify_resolution(before, after)
        self.assertEqual(verify_resolution(before, before), [])


if __name__ == '__main__':
    unittest.main()
