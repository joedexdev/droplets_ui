"""Lightweight CPU checks only; never invokes a build or a native process."""
import copy
import json
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from run_windows_adapters import (
    ARMS, PROJECTS, ROOT, PINNED, PHASES, git_blob, parse_lock,
    read_json, trial_plan, validate_reference, validate_report, static_oracle,
    compare_static, preflight_class, regions, rgb_metric,
    SDK_PIN, check_sdk, check_machine_version, static_observation, workload_name,
    required_shader_assets,
)


def add_static_observation(report, *, active=False):
    # Synthetic schema witness only. The actual runner records these values
    # from its passive counters, framework timestamps and endpoint PNGs.
    state=dict(driverSteps=10,forcedFrames=20,stageBuilds=10,stagePaints=10,
               sourcePaints=5,sourcePhase=0,lensPhase=0,shift=0,sourceScroll=0,
               frameworkVsyncUs=2)
    end=copy.deepcopy(state)
    raw=[]
    if active:
        end.update(stagePaints=11,frameworkVsyncUs=3)
        raw=[dict(vsyncUs=3,buildUs=20,rasterUs=30,totalUs=100)]
    report.update(motion='static',freshness='retained',cycles=[],warmupSeconds=5,
                  committedPhasesPerSecond=0.0,windowAfterUs=2,
                  windowThroughUs=end['frameworkVsyncUs'],frameTimingRaw=raw,
                  frameTimingWindow=copy.deepcopy(raw),rssStart=100,rssEnd=100,
                  diagnosticsStart={},diagnosticsEnd={},staticObservation=dict(
                      warmupStart=copy.deepcopy(state),warmupEnd=copy.deepcopy(state),
                      measurementStart=copy.deepcopy(state),measurementEnd=end,
                      warmupElapsedUs=5000000,sourceExactBefore=True,sourceExactAfter=True,
                      compositeBytesEqual=True))


def add_idle_observation(report, *, active=False, late=False):
    """Synthetic callback/resource schema only, not a native observation."""
    add_static_observation(report,active=active)
    report.update(motion='idle-retained',workload=workload_name('idle-retained'),
                  measurementSeconds=30,elapsedUs=30000000,
                  idleResourceReadings=dict(start=dict(rssBytes=100,peakRssBytes=150),
                      end=dict(rssBytes=100,peakRssBytes=150),cpuTimeUs=None,gpuTimeUs=None),
                  idleTimingObservation=dict(clock='fixtureMonotonicStopwatchUs',
                      warmupStartUs=10,warmupEndUs=5000010,
                      measurementStartUs=5000020,measurementEndUs=35000020,
                      drainEndUs=36500020,callbackBatches=[]))
    for name in ('warmupStart','warmupEnd','measurementStart','measurementEnd'):
        report['staticObservation'][name]['readbacks']=4
    report['staticObservation'].update(startCompositeInteriorRgbMae=0,
                                       startConfirmedOptics=None)
    if active or late:
        if late:
            report['frameTimingRaw']=[dict(vsyncUs=2,buildUs=20,rasterUs=30,totalUs=100)]
        report['idleTimingObservation']['callbackBatches']=[
            dict(arrivalUs=35000030,firstRow=0,rowCount=1)]


class OrchestrationTest(unittest.TestCase):
    def test_explicit_sdk_pin(self):
        with tempfile.TemporaryDirectory() as tmp:
            sdk=Path(tmp).resolve()
            stamps={'bin/internal/engine.version':SDK_PIN['engineRevision'],
                    'bin/cache/engine.stamp':SDK_PIN['engineRevision'],
                    'bin/cache/engine-dart-sdk.stamp':SDK_PIN['engineRevision'],
                    'bin/cache/dart-sdk/version':SDK_PIN['dartSdkVersion']}
            for name,value in stamps.items():
                path=sdk/name
                path.parent.mkdir(parents=True,exist_ok=True)
                path.write_text(value+'\n',encoding='utf-8')
            with patch('run_windows_adapters.assert_d',return_value=sdk), \
                 patch('run_windows_adapters.command_path',return_value='git'), \
                 patch('run_windows_adapters.capture',return_value=SDK_PIN['frameworkRevision'].encode()) as git:
                self.assertEqual(check_sdk(sdk,{}),sdk)
                for name,value in stamps.items():
                    (sdk/name).write_text('wrong',encoding='utf-8')
                    with self.assertRaises(ValueError):
                        check_sdk(sdk,{})
                    (sdk/name).write_text(value,encoding='utf-8')
                git.return_value=b'wrong'
                with self.assertRaises(ValueError):
                    check_sdk(sdk,{})
            version=dict(SDK_PIN,flutterRoot=str(sdk))
            check_machine_version(version,sdk)
            for key in (*SDK_PIN,'flutterRoot'):
                with self.assertRaises(ValueError):
                    check_machine_version(dict(version,**{key:str(sdk/'wrong')}),sdk)

    def test_trial_schedule(self):
        arms = [a for project in PROJECTS for a in ARMS[project]]
        plan = list(trial_plan(arms))
        self.assertEqual(len(plan), 30)
        for cohort in ('retained', 'scroll'):
            for arm in arms:
                self.assertEqual([r['repetition'] for r in plan
                                  if r['arm']==arm and r['freshness']==cohort],
                                 [1, 2, 3])
        for offset in range(0, len(plan), len(arms)):
            block = plan[offset:offset+len(arms)]
            self.assertEqual(set(r['arm'] for r in block), set(arms))
            self.assertEqual([r['position'] for r in block], list(range(1,6)))
        self.assertEqual([r['arm'] for r in plan[:5]],
                         [r['arm'] for r in reversed(plan[5:10])])
        self.assertEqual(len(list(trial_plan(['g1455']))), 6)
        with self.assertRaises(ValueError):
            list(trial_plan(['g1455','g1455']))

    def test_static_schedule(self):
        arms = [a for project in PROJECTS for a in ARMS[project]]
        plan = list(trial_plan(arms,'static'))
        self.assertEqual(len(plan),15)
        self.assertTrue(all(r['motion']=='static' and r['freshness']=='retained' for r in plan))
        for arm in arms:
            self.assertEqual([r['repetition'] for r in plan if r['arm']==arm],[1,2,3])
        self.assertEqual([r['arm'] for r in plan[5:10]],(arms[1:]+arms[:1])[::-1])
        self.assertEqual([r['arm'] for r in plan[10:]],arms[2:]+arms[:2])
        with self.assertRaises(ValueError):
            list(trial_plan(arms,'idle'))
        for mode in ('idle-retained','static-submission'):
            distinct=list(trial_plan(arms,mode))
            self.assertEqual(len(distinct),15)
            self.assertTrue(all(r['motion']==mode and r['freshness']=='retained' for r in distinct))
        self.assertNotEqual(workload_name('idle-retained'),workload_name('static-submission'))

    def test_idle_callback_and_resource_contract(self):
        report={}
        add_idle_observation(report)
        self.assertTrue(static_observation(report,5))
        for mutate in (
            lambda r:r.update(workload='stationaryExplicitFrameSubmission'),
            lambda r:r['staticObservation']['measurementEnd'].update(readbacks=5),
            lambda r:r['idleTimingObservation'].update(measurementEndUs=35000019),
            lambda r:r['idleTimingObservation'].update(drainEndUs=35000020),
            lambda r:r['idleTimingObservation']['callbackBatches'].append(
                dict(arrivalUs=35000030,firstRow=0,rowCount=1)),
            lambda r:r['idleResourceReadings']['end'].update(peakRssBytes=99),
            lambda r:r['idleResourceReadings'].update(gpuTimeUs=0),
        ):
            bad=copy.deepcopy(report)
            mutate(bad)
            with self.assertRaises(ValueError):
                static_observation(bad,5)
        add_idle_observation(report,active=True)
        self.assertFalse(static_observation(report,5))
        add_idle_observation(report,late=True)
        self.assertFalse(static_observation(report,5))

    def test_git_blob_and_lock_schema(self):
        self.assertEqual(git_blob(b''), 'e69de29bb2d1d6434b8b29ae775ad8c2e48c5391')
        lock = parse_lock(ROOT/'pkg/droplets_ui/example/pubspec.lock')
        self.assertEqual(lock['droplets_ui']['source'], 'path')
        self.assertEqual(lock['droplets_ui']['path'], '..')
        self.assertEqual(lock['flutter']['source'], 'sdk')
        self.assertEqual(lock['meta']['source'], 'hosted')
        self.assertEqual(len(lock['meta']['sha256']), 64)

    def test_existing_reference_inputs(self):
        base = read_json(PINNED)
        entry = next(e for e in base['captures'] if e['id']=='edge-isolated-1x')
        root = ROOT/'reference/results/performance-milestone/rc1-validation/matched-screen-6'
        if not root.is_dir():
            self.skipTest('Existing matched-screen-6 reference archive not mounted')
        for cohort in ('retained','scroll'):
            validate_reference(root/f'reference-{cohort}',cohort,base,entry)
        with self.assertRaises(ValueError):
            validate_reference(root/'reference-scroll','retained',base,entry)

    def test_owned_native_report_validation(self):
        base = read_json(PINNED)
        entry = next(e for e in base['captures'] if e['id']=='edge-isolated-1x')
        exe = Path('D:/unexecuted/bundle/competitive_adapter.exe')
        row = {'arm':'stock-no-glass','freshness':'scroll'}
        process = {'pid':123}
        timing = {'vsyncUs':3,'buildUs':20,'rasterUs':30,'totalUs':100}
        # Deliberately synthetic schema checks, not native evidence.
        report = {
            'status':'completed','profile':True,'rankingAllowed':False,
            'pid':123,'exe':str(exe),'adapter':'stock-no-glass','freshness':'scroll',
            'motion':'animated','fixture':entry['id'],'fixtureEntry':entry,
            'upstream':base['upstream'],'configuration':{'blurSigma':0},
            'measurementSeconds':30,'warmupSeconds':5,'elapsedUs':30000000,
            'windowPhysical':[800,600],'refreshHz':60,'sdk':'test','os':'test',
            'shaderFilterSupported':False,
            'preflight':[{'phase':p,'sourceExact':True} for p in PHASES],
            'cycles':[{'sourcePhase':0,'lensPhase':0,'shift':0,'cycleUs':50,
                       'submitUs':10,'vsyncUs':3},
                      {'sourcePhase':1,'lensPhase':1,'shift':2,'cycleUs':50,
                       'submitUs':10,'vsyncUs':4}],
            'windowAfterUs':2,'windowThroughUs':4,
            'frameTimingRaw':[timing],'frameTimingWindow':[timing],
        }
        def check(r):
            return validate_report(r,row,process,exe,entry,30,5,base['upstream'])
        self.assertEqual(check(report)[1],60)
        for mutate in (
            lambda r:r.update(pid=999),
            lambda r:r.update(profile=False),
            lambda r:r.update(elapsedUs=29999999),
            lambda r:r['cycles'][1].update(shift=1),
            lambda r:r['preflight'][0].update(sourceExact=False),
            lambda r:r.update(frameTimingWindow=[]),
        ):
            bad=copy.deepcopy(report)
            mutate(bad)
            with self.assertRaises(ValueError):
                check(bad)

        # Static actually observes no driver submissions. A competitor may
        # autonomously schedule frames, which must remain in the raw evidence.
        row.update(motion='static',freshness='retained')
        add_static_observation(report)
        self.assertEqual(check(report)[1],60)
        for mutate in (
            lambda r:r.update(motion='animated'),
            lambda r:r['staticObservation']['measurementEnd'].update(lensPhase=1),
            lambda r:r['staticObservation']['measurementEnd'].update(shift=2),
            lambda r:r['staticObservation']['measurementEnd'].update(driverSteps=11),
            lambda r:r['staticObservation']['warmupEnd'].update(forcedFrames=21),
            lambda r:r['staticObservation'].update(warmupElapsedUs=4999999),
            lambda r:r.update(cycles=[{}]),
            lambda r:r.update(rssStart=0),
        ):
            bad=copy.deepcopy(report)
            mutate(bad)
            with self.assertRaises(ValueError):
                check(bad)
        add_static_observation(report,active=True)
        self.assertEqual(check(report)[1],60)
        report.update(frameTimingWindow=[],frameTimingRaw=[])
        with self.assertRaises(ValueError):
            check(report)
        row.update(motion='idle-retained')
        add_idle_observation(report)
        self.assertEqual(check(report)[1],60)
        row.update(motion='static-submission')
        report.update(motion='static-submission',workload=workload_name('static-submission'),
                      cycles=[dict(sourcePhase=0,lensPhase=0,shift=0,cycleUs=20,submitUs=10,vsyncUs=3),
                              dict(sourcePhase=1,lensPhase=0,shift=0,cycleUs=20,submitUs=10,vsyncUs=4)],
                      windowAfterUs=2,windowThroughUs=4,frameTimingRaw=[timing],frameTimingWindow=[timing])
        self.assertEqual(check(report)[1],60)
        report['cycles']=[]
        with self.assertRaises(ValueError):
            check(report)

    def test_required_shader_assets_skips_comments_and_parses_entries(self):
        with tempfile.TemporaryDirectory() as tmp:
            prepared = Path(tmp)/'prepared'
            dependency = prepared/'dependency'
            dependency.mkdir(parents=True)
            (dependency/'pubspec.yaml').write_text(
                "name: g1455\nflutter:\n  shaders:\n"
                "    # comment one\n    # comment two\n"
                "    - packages/g1455/shaders/glass_surface.frag\n"
                "    - packages/g1455/shaders/glass_group.frag\n", encoding='utf-8')
            self.assertEqual(required_shader_assets('g1455', prepared), [
                'data/flutter_assets/packages/g1455/shaders/glass_surface.frag',
                'data/flutter_assets/packages/g1455/shaders/glass_group.frag'])
            (dependency/'pubspec.yaml').write_text(
                "name: liquid_glass_widgets\nflutter:\n  shaders:\n"
                "    - shaders/one.frag\n", encoding='utf-8')
            self.assertEqual(required_shader_assets('widgets', prepared), [
                'data/flutter_assets/packages/liquid_glass_widgets/shaders/one.frag'])

    def test_static_phase_zero_oracle(self):
        base=read_json(PINNED)
        for dpr in (1,2):
            entry=next(e for e in base['captures'] if e['id']==f'edge-isolated-{dpr}x')
            source,composite=static_oracle(PINNED,base,entry)
            self.assertEqual(len(source),320*224*dpr*dpr*4)
            self.assertNotEqual(source,composite)
            moved=copy.deepcopy(entry)
            moved['layers'][0]['values']['uCenter'][0]+=16
            with self.assertRaises(ValueError):
                static_oracle(PINNED,base,moved)
            corrupt=copy.deepcopy(entry)
            corrupt['source']['sha256']='0'*64
            with self.assertRaises(ValueError):
                static_oracle(PINNED,base,corrupt)

    def test_static_composite_uses_same_real_oracle_at_all_samples(self):
        base=read_json(PINNED)
        entry=next(e for e in base['captures'] if e['id']=='edge-isolated-1x')
        source,composite=static_oracle(PINNED,base,entry)
        size=(entry['width'],entry['height'])
        activity=rgb_metric(source,composite,regions(size,entry['layers'][0]['values'],1)[3])['mae']
        # Synthetic comparator control using the real pinned PNGs. This is
        # not a native report or an executed freshness probe.
        report=dict(status='completed',profile=True,rankingAllowed=False,
                    motion='static',freshness='retained',adapter='liquid_glass_easy',
                    configuration={},fixture=entry['id'],fixtureEntry=entry,
                    upstream=base['upstream'],preflight=[dict(phase=p,sourceExact=True,
                        interiorRgbMaeFromSource=activity) for p in PHASES])
        add_static_observation(report)
        with tempfile.TemporaryDirectory() as tmp:
            path=Path(tmp)
            (path/'report.json').write_text(json.dumps(report),encoding='utf-8')
            for p in PHASES:
                for kind in ('source','composite'):
                    shutil.copyfile(PINNED.parent/entry[kind]['file'],path/f'phase-{p}-{kind}.png')
            for endpoint in ('start','end'):
                for kind in ('source','composite'):
                    shutil.copyfile(PINNED.parent/entry[kind]['file'],path/f'static-{endpoint}-{kind}.png')
            with patch('run_windows_adapters.compare_freshness',return_value={
                'compositeStepConsistent':False,'reportedControlledAtlasEvidence':False,
            }) as probe:
                comparison=compare_static(path,PINNED)
                self.assertTrue(comparison['sourceAndCompositeGatePassed'])
                self.assertFalse(comparison['rankingAllowed'])
                self.assertFalse(comparison['existingOpticalGatePassed'])
                self.assertEqual([p['referenceMotionPhase'] for p in comparison['phases']],[0]*4)
                self.assertEqual([p['sourceShiftLogical'] for p in comparison['phases']],[0]*4)
                probe.assert_called_once()
                classification=preflight_class(report,comparison,path,entry,PINNED.parent)
                self.assertTrue(classification['idleMeasured'])
                self.assertTrue(classification['idleObservedInProbes'])
                self.assertEqual(classification['freshness'],'unchangedRetainedSourceNoChangingContentRequirement')
                shutil.copyfile(PINNED.parent/entry['composite']['file'],path/'phase-17-source.png')
                corrupt=compare_static(path,PINNED)
                self.assertFalse(corrupt['sourceAndCompositeGatePassed'])
                with self.assertRaises(ValueError):
                    preflight_class(report,corrupt,path,entry,PINNED.parent)
                shutil.copyfile(PINNED.parent/entry['source']['file'],path/'phase-17-source.png')
                shutil.copyfile(PINNED.parent/entry['source']['file'],path/'static-end-composite.png')
                with self.assertRaises(ValueError):
                    compare_static(path,PINNED)


if __name__=='__main__':
    unittest.main()
