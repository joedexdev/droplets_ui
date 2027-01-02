"""Synthetic identity rejection tests only; no actual trial evidence."""
import copy
import json
import tempfile
import unittest
from pathlib import Path

from compare_b01_web import HERE, ROOT, PINNED, SDK, verify_pair_identity, verify_files
from compare_fixture_phases import ORIGINAL_IDLE_KEYS, read_json, sha


class WebPairContract(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.identity = self.root/'identity.json'
        self.tree = self.root/'tree.json'
        for path in (self.identity,self.tree):
            path.write_text(json.dumps({'sourceDigest':'synthetic'}),encoding='utf-8')
        self.base = read_json(PINNED)
        upstream = self.base['upstream']
        config = {'fixture':'edge-isolated-1x','motion':'static','freshness':'retained',
                  'seconds':30,'warmup':5,'angle':'default','hardware':True}
        self.launcher = {'status':'completedDescriptive','rankingAllowed':False,
            'configuration':{**config,'arm':'optical'},
            'sourceIdentitySha256':sha(self.identity),'buildManifestSha256':sha(self.tree),
            'sourceDigest':'synthetic','sdk':dict(zip(
                ('frameworkRevision','engineRevision','dartSdkVersion'),SDK)),
            'upstream':upstream,'gpuRenderer':'synthetic-hardware',
            'actualRendererResources':{'successfulLocalWasm':['canvaskit/canvaskit.wasm']},
            'browserRaf':{'requestedRaf':0,'samples':0},
            'appValidation':{'timedExplicitPaints':0}}
        self.flutter = {**config,'status':'completed','web':True,'release':True,'profile':False,
            'diagnosticsEnabled':True,'rankingAllowed':False,'crossArm':'optical','quality':'reference',
            'launcherSourceDigest':'synthetic','launcherBuildManifestSha256':sha(self.tree),
            'upstream':upstream,'measurementSeconds':30,'warmupSeconds':5,'elapsedUs':30000000,
            'dpr':1,'width':320,'height':224,'browserGpuRenderer':'synthetic-hardware',
            'browserUserAgent':'synthetic-user-agent','browserRequestedHardware':True,
            'browserBuildRenderer':'canvaskit','browserCompileTarget':'dart2js',
            'processRssStartBytes':None,'processRssEndBytes':None,
            'staticIdle':{'zeroWorkPassed':True},'cycles':[]}
        zero = dict.fromkeys(ORIGINAL_IDLE_KEYS,0)
        result = {**config,'status':'completed','dpr':1,'width':320,'height':224,
            'elapsedMs':30000,'measurementMs':30000,'warmupMs':5000,
            'environment':{'actualDevicePixelRatio':1,'renderer':'synthetic-hardware',
                           'userAgent':'synthetic-user-agent'},
            'samples':[],'gpuSamples':[],'processRssStartBytes':1,'processRssEndBytes':1,
            'staticIdle':{'phase':0,'zeroWorkPassed':True,'warmupElapsedMs':5000,
                'measurementElapsedMs':30000,'warmupDeltas':zero,'measurementDeltas':zero,
                'preflightWork':{**zero,'renderCalls':1,'webglDraws':1,'compositeDraws':2,
                                 'artifactCaptures':3},'rafCallbackRows':[]}}
        original_fixture = {'id': config['fixture'], 'dpr': 1, 'phase': 0, 'layers': []}
        self.original = {'status':'completed',
            'configuration':{**config, 'fixture': original_fixture, 'queries':False},
            'result':result,'upstream':{**upstream,'sourcePath':upstream['path']},
            'referenceDriverSha256':sha(ROOT/'tool/reference_capture/driver.js'),
            'fixtureFileSha256':sha(ROOT/'tool/reference_capture/fixtures.json'),
            'trialSha256':sha(HERE/'original_trial.js'),'launcherSha256':sha(HERE/'run_original.mjs')}

    def verify(self,l=None,f=None,o=None):
        return verify_pair_identity(l or self.launcher,f or self.flutter,o or self.original,
                                    self.base,self.identity,self.tree)

    def test_static_passes_without_fabricated_flutter_rss(self):
        self.assertEqual(self.verify(),('static','retained'))
        string_fixture = copy.deepcopy(self.original)
        string_fixture['configuration']['fixture'] = 'edge-isolated-1x'
        self.assertEqual(self.verify(o=string_fixture),('static','retained'))
        wrong_fixture = copy.deepcopy(self.original)
        wrong_fixture['configuration']['fixture']['id'] = 'other'
        with self.assertRaisesRegex(ValueError, 'Trial identity mismatch: fixture'):
            self.verify(o=wrong_fixture)

    def test_rejects_identity_and_timing_mismatches(self):
        for field,value in [('browserGpuRenderer','other'),('launcherSourceDigest','other'),
                            ('processRssStartBytes',123),('elapsedUs',29999999),
                            ('motion','animated'),('browserUserAgent','other')]:
            with self.subTest(field=field):
                with self.assertRaises(ValueError):
                    self.verify(f={**self.flutter,field:value})
        for field,value in [('sourceDigest','other'),('sourceIdentitySha256','bad'),
                            ('browserRaf',{'requestedRaf':1,'samples':0})]:
            with self.subTest(field=field):
                with self.assertRaises(ValueError):
                    self.verify(l={**self.launcher,field:value})
        wrong = copy.deepcopy(self.original)
        wrong['result']['staticIdle']['measurementDeltas']['webglDraws'] = 1
        with self.assertRaises(ValueError):
            self.verify(o=wrong)

    def test_rejects_changed_artifact_inventory_or_bytes(self):
        directory = self.root/'artifacts'
        directory.mkdir()
        p = directory/'report.json'
        p.write_bytes(b'{}')
        records = {p.name:{'bytes':2,'sha256':sha(p)}}
        verify_files(directory,records)
        p.write_bytes(b'[]')
        with self.assertRaises(ValueError):
            verify_files(directory,records)
        p.write_bytes(b'{}')
        (directory/'extra').touch()
        with self.assertRaises(ValueError):
            verify_files(directory,records)


if __name__ == '__main__':
    unittest.main()
