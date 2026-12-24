"""Synthetic custody contracts only: no Flutter invocation."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import prepare_standard_motion_build as motion


class CustodyTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.stage = self.root / 'stage'
        self.package = self.stage / 'liquidglass_ui'
        self.path = self.stage / 'source-identity.json'
        self.files = {}
        for name in motion.REQUIRED:
            path = self.package / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(name, encoding='utf-8')
            self.files[name] = motion.sha(path)
        self.identity = dict(pin=motion.PIN, staged=str(self.package), mainHead='a'*40,
                             includesValidation=True, files=self.files, sourceCount=len(self.files),
                             originalExampleLock=self.files['example/pubspec.lock'])
        self.rewrite_identity()

    def rewrite_identity(self):
        self.identity['sourceDigest'] = hashlib.sha256(json.dumps(self.files, sort_keys=True,
                                                                   separators=(',', ':')).encode()).hexdigest()
        motion.write(self.path, self.identity, 'w')

    def test_exact_source_and_unmanifested_addition(self):
        self.assertEqual(motion.verify_source(self.path)[1], self.package / 'example')
        (self.package / 'example/lib/injected.dart').write_text('unexpected')
        with self.assertRaisesRegex(ValueError, 'Unmanifested authored'):
            motion.verify_source(self.path)

    def test_changed_bytes_and_escaping_member(self):
        (self.package / motion.REQUIRED[0]).write_text('changed')
        with self.assertRaisesRegex(ValueError, 'Source changed'):
            motion.verify_source(self.path)
        with self.assertRaisesRegex(ValueError, 'Unsafe member'):
            motion.member(self.package, '../outside')

    def test_lock_identity(self):
        self.identity['originalExampleLock'] = '0'*64
        self.rewrite_identity()
        with self.assertRaisesRegex(ValueError, 'Frozen lock identity mismatch'):
            motion.verify_source(self.path)

    def test_verify_rejects_wrong_target_dependency_or_build(self):
        # Source/build bytes are real temporary files. Mock only SDK identity
        # and dependency inventory acquisition; no external processes.
        prep = self.root / 'prep'
        prep.mkdir()
        report_path = prep / 'preparation.json'
        sdk = self.root / 'sdk'
        sdk.mkdir()
        version = dict(motion.SDK, frameworkVersion='3.50.4', flutterRoot=str(sdk))
        motion.write(prep / 'flutter-version.json', version)
        (prep / 'build.log').write_text('synthetic log')
        before, after, transition = {'before': 1}, {'after': 2}, {'status': 'verified'}
        for name, data in [('dependency-before.json', before), ('dependency-after.json', after),
                           ('dependency-transition.json', transition)]:
            motion.write(prep / name, data)
        build = self.package / 'example' / motion.BUILD
        build.mkdir(parents=True)
        (build / 'index.html').write_text('diagnostic fixture')
        motion.write(prep / 'build-tree.json', {'build': str(build), 'sourceDigest': self.identity['sourceDigest'],
                                               'files': motion.file_tree(build)})
        report = dict(status='prepared', finishedUtc='synthetic', sourceIdentity=str(self.path),
                      sourceIdentitySha256=motion.sha(self.path), sourceDigest=self.identity['sourceDigest'],
                      sdk=str(sdk), evidence={p.name: motion.sha(p) for p in prep.iterdir()},
                      arguments=motion.ARGS, buildExitCode=0, versionExitCode=0, toolHashes=motion.tool_hashes())
        motion.write(report_path, report)
        with patch.object(motion, 'verify_sdk_files'), patch.object(motion, 'verify_build_transition', return_value=transition), \
                patch.object(motion, 'dependencies', return_value=after) as deps:
            self.assertEqual(motion.verify_build(report_path), report)
            deps.return_value = {'changed': True}
            with self.assertRaisesRegex(ValueError, 'Resolved dependency bytes changed'):
                motion.verify_build(report_path)
            deps.return_value = after
            (build / 'new.js').write_text('extra')
            with self.assertRaisesRegex(ValueError, 'Diagnostic build tree changed'):
                motion.verify_build(report_path)
            report['arguments'] = ['build', 'web', '--target', 'lib/docs_main.dart']
            motion.write(report_path, report, 'w')
            with self.assertRaisesRegex(ValueError, 'Wrong diagnostic build command'):
                motion.verify_build(report_path)


if __name__ == '__main__':
    unittest.main()
