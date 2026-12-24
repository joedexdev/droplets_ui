"""Synthetic validator/cleanup tests only; never benchmark evidence."""
import copy
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

import run_b13_native_matrix as runner


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding='utf-8')
    return path


def dump(path, obj):
    return write(path, json.dumps(obj))


def rows(root):
    return [{'Path': key.replace('/', '\\'), 'Bytes': value['bytes'],
             'SHA256': value['sha256']} for key, value in runner.inventory(root).items()]


class CustodyTests(unittest.TestCase):
    def setUp(self):
        self.scratch = tempfile.TemporaryDirectory(prefix='b13-native-synthetic-')
        self.addCleanup(self.scratch.cleanup)
        self.root = Path(self.scratch.name).resolve()

    def make_batch(self):
        root = self.root
        original = root/'original/liquidglass_ui'
        staged = root/'b01-stage/liquidglass_ui'
        batch = root/'b01'
        sdk = root/'sdk'
        files = {}
        for path in ('example/pubspec.lock', 'lib/scene.dart',
                     'example/lib/competitive_fixture_benchmark.dart'):
            for dest in (original, staged):
                write(dest/path, 'synthetic '+path)
            files[path] = runner.sha(original/path)
        digest = hashlib.sha256(json.dumps(files,sort_keys=True,separators=(',', ':')).encode()).hexdigest()
        identity = dict(pin=runner.PIN, mainHead='a'*40, includesValidation=True,
                        files=files, sourceCount=len(files), sourceDigest=digest,
                        originalExampleLock=files['example/pubspec.lock'], staged=str(original))
        identity_path = dump(original.parent/'source-identity.json',identity)
        dump(batch/'expected-source-identity.json',identity)
        # Exact byte copy; matching JSON objects alone are insufficient.
        (batch/'expected-source-identity.json').write_bytes(identity_path.read_bytes())
        copied = dict(identity,staged=str(staged),source=str(original),
                      copiedFromIdentitySha256=runner.sha(identity_path))
        dump(batch/'staged-source-identity.json',copied)
        config = dict(isolatedD=True, buildMode='profile', diagnosticsEnabled=True,
                      motion='static',screenOnly=False,buildTarget='lib/competitive_fixture_benchmark.dart',
                      flutterRoot=str(sdk),stagedSourceDirectory=str(staged.parent),
                      resolutionExample=str(original/'example'),buildExample=str(staged/'example'),
                      fixture='edge-isolated-1x')
        dump(batch/'run-config.json',config)
        dump(batch/'batch-status.json',dict(status='pixelGateFailed',motion='static',fixture=config['fixture']))
        dump(batch/'flutter-version.json',dict(frameworkVersion='3.50.4',dartSdkVersion='3.14.4',
             frameworkRevision='fd84ba6db81a704a5cc59ea539c3ecc244c930b3',
             engineRevision='9cd60c2018612c4602571f959abc20236181c996',flutterRoot=str(sdk)))
        write(batch/'build.log',r'Built build\windows\x64\runner\Profile\liquidglass_ui_example.exe')
        for name in ('offline-pub.log','staged-CMakeCache.txt','staged-CMakeCXXCompiler.cmake'):
            write(batch/name,'synthetic')
        for label, source, manifest_name in (
            ('staged-generated-inputs',staged,'staged-generated-input-hashes.json'),
            ('reference-resolution-inputs',original,'reference-resolution-input-hashes.json')):
            member = '.dart_tool/package_config.json'
            write(source/'example'/member,'synthetic resolution')
            write(batch/label/member,'synthetic resolution')
            dump(batch/manifest_name,rows(batch/label))
        fixture = batch/'input-snapshot/reference/captures/manifest.json'
        dump(fixture,dict(upstream=dict(commit=runner.PIN,fragmentSha256=runner.FRAGMENT,
             sourceSha256='039cdf773335016243c7db7e60faf7038e555878bd8b6f34295e9a280acbd680',
             vertexSha256='655c244ab7ccf501775f354df686e623d04b0ac274b3386472de7c127afe5227')))
        dump(batch/'input-hashes.json',rows(batch/'input-snapshot'))
        for name in ('liquidglass_ui_example.exe','flutter_windows.dll','data/app.so','data/icudtl.dat'):
            write(batch/'profile-bundle'/name,'synthetic bundle')
        dump(batch/'profile-bundle-hashes.json',rows(batch/'profile-bundle'))
        packages = {'liquidglass_ui':'<local-package>','liquidglass_ui_example':'<local-example>',
                    'flutter':str(sdk/'packages/flutter'),'sky_engine':str(sdk/'bin/cache/pkg/sky_engine')}
        dump(batch/'resolved-package-roots.json',[dict(Name=k,Root=v) for k,v in packages.items()])
        deps = []
        for name in ('flutter','sky_engine'):
            path = Path(packages[name])
            write(path/'pubspec.yaml','synthetic package')
            deps.extend(dict(row,Package=name,Root=str(path)) for row in rows(path))
        dump(batch/'resolved-dependency-hashes.json',deps)
        tools = []
        for name in ('bin/flutter.bat','bin/cache/dart-sdk/bin/dart.exe','bin/cache/flutter_tools.snapshot',
                     'bin/cache/artifacts/engine/windows-x64-profile/gen_snapshot.exe',
                     'bin/cache/artifacts/engine/windows-x64-profile/flutter_windows.dll',
                     'bin/cache/artifacts/engine/windows-x64/impellerc.exe','cmake.exe','cl.exe','link.exe','lib.exe'):
            path = write(sdk/name,'synthetic tool')
            tools.append(dict(Path=str(path),Bytes=path.stat().st_size,SHA256=runner.sha(path)))
        dump(batch/'external-tool-hashes.json',tools)
        dump(batch/'configured-native-tools.json',[row['Path'] for row in tools[-4:]])
        dump(batch/'evidence-hashes.json',rows(batch))
        return batch,identity_path,sdk

    def test_actual_manifest_schema_and_historical_vs_current(self):
        batch,identity,sdk = self.make_batch()
        runner.verify_build(batch,identity,current_external=True)
        write(sdk/'packages/flutter/pubspec.yaml','changed external dependency')
        # Reusing a frozen binary does not establish current compiler or cache bytes.
        runner.verify_build(batch,identity)
        with self.assertRaisesRegex(ValueError,'Current external dependency'):
            runner.verify_build(batch,identity,current_external=True)

    def test_bound_evidence_replacement_and_generated_tamper(self):
        batch,identity,_ = self.make_batch()
        before = runner.sha(batch/'evidence-hashes.json')
        write(batch/'evidence-hashes.json',(batch/'evidence-hashes.json').read_text()+' ')
        with self.assertRaisesRegex(ValueError,'evidence manifest replaced'):
            runner.verify_build(batch,identity,expected_evidence=before)
        write(batch/'staged-generated-inputs/.dart_tool/package_config.json','tampered')
        with self.assertRaisesRegex(ValueError,'Retained tree changed'):
            runner.verify_build(batch,identity)

    def test_manifest_rejects_traversal_and_case_duplicates(self):
        row = dict(Path='a\\b',Bytes=1,SHA256='a'*64)
        for bad in ('../b','C:/b','/b','a//b'):
            with self.assertRaises(ValueError):
                runner.recorded([dict(row,Path=bad)])
        with self.assertRaises(ValueError):
            runner.recorded([row,dict(row,Path='A/b')])

    def test_missing_real_build_witness(self):
        batch,identity,_ = self.make_batch()
        write(batch/'build.log','started, not completed')
        evidence = batch/'evidence-hashes.json'
        old = runner.read(evidence)
        for row in old:
            if row['Path']=='build.log':
                row.update(Bytes=(batch/'build.log').stat().st_size,SHA256=runner.sha(batch/'build.log'))
        dump(evidence,old)
        with self.assertRaisesRegex(ValueError,'successful Profile build'):
            runner.verify_build(batch,identity)


class ValidatorTests(unittest.TestCase):
    def test_statistics_and_alpha(self):
        actual = dict(count=4,mean=2.5,p50=2,p95=4,p99=4,max=4)
        runner.verify_stats(actual,[4,2,3,1],'synthetic')
        with self.assertRaisesRegex(ValueError,'reconstructed'):
            runner.verify_stats(dict(actual,p95=3),[4,2,3,1],'synthetic')
        self.assertEqual(runner.premultiplied(255,128),128)
        self.assertEqual(runner.premultiplied(50,255),50)
        self.assertEqual(runner.premultiplied(255,0),0)

    def test_fixture_geometry_and_schedule(self):
        entry = dict(id='edge-isolated-2x',dpr=2,width=640,height=448,phase=0,
                     layers=[dict(values=dict(uUnit=2,uCenter=[160,112],uHalf=[110,60],
                                               uCorners=[59.5]*4))])
        runner.validate_fixture(entry,'edge-isolated-2x')
        for bad in (dict(entry,dpr=1),dict(entry,width=639),dict(entry,phase=1)):
            with self.assertRaises(ValueError):
                runner.validate_fixture(bad,'edge-isolated-2x')
        escaped = copy.deepcopy(entry)
        escaped['layers'][0]['values']['uCenter'][0] = 100
        with self.assertRaisesRegex(ValueError,'leaves viewport'):
            runner.validate_fixture(escaped,'edge-isolated-2x')
        schedule = list(runner.plan())
        self.assertEqual(len(schedule),12)
        self.assertEqual(len(set(schedule)),12)
        self.assertEqual(schedule[4],(2,'scroll','fallback'))

    def test_owned_timeout_and_checkpoint_exception_cleanup(self):
        for initial_failure in ('timeout','checkpoint'):
            with tempfile.TemporaryDirectory() as scratch:
                proc=Mock(pid=123,returncode=1)
                proc.poll.return_value=None
                proc.wait.side_effect=([subprocess.TimeoutExpired('synthetic',1),1]
                                       if initial_failure=='timeout' else [1])
                save=Mock(side_effect=OSError('checkpoint') if initial_failure=='checkpoint' else None)
                row={}
                with patch.object(runner.subprocess,'Popen',return_value=proc):
                    with self.assertRaises((subprocess.TimeoutExpired,OSError)):
                        runner.owned_trial(['synthetic'],Path(scratch),{},Path(scratch)/'log',row,save,1)
                proc.kill.assert_called_once()
                self.assertTrue(row['ownedProcessExited'])
                self.assertEqual(row['exitCode'],1)
                self.assertTrue(row['forcedCleanup'])


if __name__ == '__main__':
    unittest.main()
