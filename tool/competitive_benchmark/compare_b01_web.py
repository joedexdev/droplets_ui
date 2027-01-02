"""Independent B01 web pair pixel comparison; never synthesize browser RSS."""
import argparse
import json
import math
from pathlib import Path

from compare_fixture_phases import (
    FRAGMENT, PIN, PHASES, measure, read_image, read_json, sha, validate_idle,
)

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
PINNED = ROOT / 'reference/captures/manifest.json'
SDK = ('fd84ba6db81a704a5cc59ea539c3ecc244c930b3',
       '9cd60c2018612c4602571f959abc20236181c996', '3.14.4')


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def verify_files(directory, records):
    require(set(p.name for p in directory.iterdir()) == set(records),
            'Artifact inventory mismatch')
    for name, info in records.items():
        p = directory / name
        require(p.is_file() and not p.is_symlink() and
                p.stat().st_size == info['bytes'] and sha(p) == info['sha256'],
                f'Artifact custody mismatch: {name}')


def image_record(directory, item, size):
    name = item['file']
    require(Path(name).name == name and '/' not in name and '\\' not in name,
            'Unexpected image path')
    p = directory / name
    if 'bytes' in item:
        require(p.stat().st_size == item['bytes'], 'Image byte count mismatch')
    return read_image(p, size, item['sha256'])


def fixture_id(entry):
    fixture = entry.get('fixture') if isinstance(entry, dict) else None
    if isinstance(fixture, dict):
        fixture = fixture.get('id')
    require(isinstance(fixture, str) and fixture, 'Invalid fixture identity')
    return fixture


def verify_pair_identity(launcher, f, o, base, identity, build_tree):
    c, oc, q = launcher['configuration'], o['configuration'], o['result']
    require(launcher['status'] == 'completedDescriptive' and
            launcher['rankingAllowed'] is False and
            f['status'] == 'completed' and f['web'] is True and
            f['release'] is True and f['profile'] is False and
            f['diagnosticsEnabled'] is True and f['rankingAllowed'] is False and
            o['status'] == q['status'] == 'completed', 'Incomplete browser trial')
    require(launcher['sourceIdentitySha256'] == sha(identity) and
            launcher['buildManifestSha256'] == sha(build_tree) and
            launcher['sourceDigest'] == read_json(identity)['sourceDigest'] ==
            read_json(build_tree)['sourceDigest'] == f['launcherSourceDigest'] and
            launcher['buildManifestSha256'] == f['launcherBuildManifestSha256'],
            'Frozen source/build identity mismatch')
    require(tuple(launcher['sdk'][k] for k in ('frameworkRevision', 'engineRevision',
                                              'dartSdkVersion')) == SDK,
            'Unexpected pinned Flutter SDK')
    require(f['upstream'] == launcher['upstream'] == base['upstream'] and
            all(o['upstream'][k] == base['upstream'][k] for k in
                ('commit', 'sourceSha256', 'vertexSha256', 'fragmentSha256')) and
            o['upstream']['sourcePath'] == base['upstream']['path'],
            'Upstream source/shader identity mismatch')
    for key, path in [('referenceDriverSha256', ROOT/'tool/reference_capture/driver.js'),
                      ('fixtureFileSha256', ROOT/'tool/reference_capture/fixtures.json'),
                      ('trialSha256', HERE/'original_trial.js'),
                      ('launcherSha256', HERE/'run_original.mjs')]:
        require(o[key] == sha(path), f'Original tool custody mismatch: {key}')
    require(o['referenceDriverSha256'] == base['driverSha256'] and
            o['fixtureFileSha256'] == base['fixtureFileSha256'], 'Reference tool mismatch')
    motion, freshness = c['motion'], c['freshness']
    require(motion in ('static', 'animated') and freshness in ('retained', 'scroll') and
            (motion != 'static' or freshness == 'retained') and
            c['arm'] == f['crossArm'] == 'optical' and f['quality'] == 'reference' and
            c['hardware'] is oc['hardware'] is True and c['angle'] == oc['angle'] and
            oc['queries'] is False, 'Unsupported B01 web comparison')
    for key in ('motion', 'freshness'):
        require(c[key] == f[key] == oc[key] == q[key], f'Trial identity mismatch: {key}')
    require(fixture_id(c) == fixture_id(f) == fixture_id(oc) == fixture_id(q),
            'Trial identity mismatch: fixture')
    require(c['seconds'] == oc['seconds'] == f['measurementSeconds'] >= 30 and
            c['warmup'] == oc['warmup'] == f['warmupSeconds'] >= 5 and
            f['elapsedUs'] >= c['seconds'] * 1000000 and
            q['measurementMs'] == c['seconds'] * 1000 and
            q['elapsedMs'] >= q['measurementMs'] and
            q['warmupMs'] == c['warmup'] * 1000, 'Trial duration mismatch')
    require(q['environment']['actualDevicePixelRatio'] == q['dpr'] == f['dpr'] and
            (q['width'], q['height']) == (f['width'], f['height']),
            'Actual DPR/dimensions mismatch')
    require(f['browserGpuRenderer'] == launcher['gpuRenderer'] ==
            q['environment']['renderer'] and
            f['browserUserAgent'] == q['environment']['userAgent'] and
            f['browserRequestedHardware'] is True and
            f['browserBuildRenderer'] == 'canvaskit' and
            f['browserCompileTarget'] == 'dart2js' and
            launcher['actualRendererResources']['successfulLocalWasm'],
            'Actual browser renderer/user-agent mismatch or missing CanvasKit evidence')
    require(f['processRssStartBytes'] is None and f['processRssEndBytes'] is None,
            'Dart browser RSS must remain unavailable')
    if motion == 'static':
        validate_idle(q, 'original')
        require(f['staticIdle']['zeroWorkPassed'] is True and
                not f['cycles'] and launcher['browserRaf']['requestedRaf'] == 0 and
                launcher['browserRaf']['samples'] == 0 and
                launcher['appValidation']['timedExplicitPaints'] == 0,
                'Missing web static launcher validation')
    else:
        require(f['cycles'] and q['samples'] and
                launcher['appValidation']['timedExplicitPaints'] > 0 and
                launcher['browserRaf']['samples'] >= 2 and
                all(row['phase'] == i for i, row in enumerate(q['samples'])),
                'Missing animated work/timing evidence')
    return motion, freshness


def compare(a):
    launcher = read_json(a.flutter/'launcher-report.json')
    artifacts = a.flutter/'artifacts'
    verify_files(artifacts, launcher['artifacts'])
    f, o, base = read_json(artifacts/'report.json'), read_json(a.original/'report.json'), read_json(PINNED)
    require(base['upstream']['commit'] == PIN and base['upstream']['fragmentSha256'] == FRAGMENT,
            'Pinned reference identity mismatch')
    motion, freshness = verify_pair_identity(launcher, f, o, base, a.source_identity, a.build_tree)
    matches = [e for e in base['captures'] if e['id'] == f['fixture']]
    require(len(matches) == 1 and f['fixtureEntry'] == matches[0], 'Pinned fixture mismatch')
    e = matches[0]
    dpr = e['dpr']
    size = (e['width'], e['height'])
    require(size == (320*dpr, 224*dpr) == (f['width'], f['height']) and
            e['phase'] == 0 and len(e['layers']) == 1, 'Pinned dimensions/geometry mismatch')
    kinds = ('source', 'layer', 'composite')
    pinned = {k: image_record(PINNED.parent, e[k], size) for k in kinds}
    phases = [0] if motion == 'static' else PHASES
    require([p['phase'] for p in f['preflightPhases']] == phases, 'Actual phase inventory mismatch')
    if motion == 'static':
        require(a.reference is None, 'Static uses original pinned phase-zero manifest')
        captures, directory = [{**e, 'motionPhase': 0, 'sourceShiftLogical': 0}], PINNED.parent
    else:
        require(a.reference is not None, 'Animated requires retained moving reference')
        directory = a.reference
        r = read_json(directory/'manifest.json')
        require(r['status'] == 'completed' and r['fixture'] == e['id'] and
                r['freshness'] == freshness and r['upstream'] == base['upstream'] and
                r['phases'] == phases and r['driverSha256'] == base['driverSha256'] and
                r['fixtureFileSha256'] == base['fixtureFileSha256'] and
                r['launcherSha256'] == sha(HERE/'capture_fixture_phases.mjs'),
                'Moving reference provenance mismatch')
        captures = r['captures']
    require([c['motionPhase'] for c in captures] == phases, 'Reference phase inventory mismatch')
    v0 = e['layers'][0]['values']
    rows = []
    for cap, pre, phase in zip(captures, f['preflightPhases'], phases):
        shift = (phase*2)%320 if freshness == 'scroll' else 0
        require((cap['width'],cap['height']) == size and cap['dpr'] == dpr and
                cap['sourceShiftLogical'] == cap['phase'] == pre['wrapLogical'] == shift and
                len(cap['layers']) == 1, 'Phase source/dimension mismatch')
        v = cap['layers'][0]['values']
        unit = v['uUnit']/dpr
        require({k:x for k,x in v.items() if k!='uCenter'} ==
                {k:x for k,x in v0.items() if k!='uCenter'}, 'Phase material mismatch')
        cx, cy = (x*unit for x in v['uCenter'])
        require(abs(cx-(v0['uCenter'][0]*unit+16*math.sin(phase*math.pi/60))) <= 1e-6 and
                abs(cy-v0['uCenter'][1]*unit) <= 1e-6, 'Phase center mismatch')
        hx, hy = (x*unit for x in v['uHalf'])
        bounds = [cx-hx,cy-hy,cx+hx,cy+hy]
        require(len(pre['boundsLogical'])==4 and all(abs(x-y)<=1e-6 for x,y in
                zip(bounds,pre['boundsLogical'])), 'Phase geometry mismatch')
        ref = {k:image_record(directory,cap[k],size) for k in kinds}
        stride, cut = size[0]*4, shift*dpr*4
        expected = b''.join(pinned['source'][i+cut:i+stride]+pinned['source'][i:i+cut]
                            for i in range(0,len(pinned['source']),stride))
        require(ref['source']==expected and (phase!=0 or ref==pinned),
                'Reference source wrap or phase-zero image mismatch')
        actual = {k:read_image(artifacts/f'phase-{phase}-{k}.png',size) for k in kinds}
        m = measure(ref['source'],ref['composite'],actual['composite'],ref['layer'],actual['layer'],size,v,dpr)
        same = actual['source']==ref['source']
        passed = (pre['passed'] is True and same and m['interior']['mae']<=3 and
                  m['interior']['p95']<=10 and m['outsideVsSource']['max']<=1 and
                  m['silhouetteIou']>=.98 and m['interiorSsim']>=.98 and m['changedInteriorChannels']>100)
        rows.append({'phase':phase,'sourcePixelsExact':same,'boundsLogical':bounds,
                     'passedInteriorAndSilhouetteGate':passed,**m})
    q = o['result']
    actual = {k:image_record(a.original,q['preflight'][k],size) for k in kinds}
    m = measure(pinned['source'],pinned['composite'],actual['composite'],pinned['layer'],
                actual['layer'],size,v0,dpr)
    same = actual['source']==pinned['source']
    original_passed = (same and m['fullFrame']['mae']<=3 and m['fullFrame']['p95']<=10 and
                       m['silhouetteIou']>=.98 and m['interiorSsim']>=.98)
    passed = original_passed and all(row['passedInteriorAndSilhouetteGate'] for row in rows)
    return {'status':'completedPixelGates' if passed else 'pixelGateFailed',
            'passed':passed,'rankingAllowed':False,'motion':motion,'freshness':freshness,
            'fixture':e['id'],'sourceDigest':launcher['sourceDigest'],'renderer':launcher['gpuRenderer'],
            'flutterLauncherSha256':sha(a.flutter/'launcher-report.json'),
            'originalReportSha256':sha(a.original/'report.json'),
            'referenceManifestSha256':sha(directory/'manifest.json'),
            'phases':rows,'originalTimedPhaseZero':{'sourcePixelsExact':same,
                'passedPhaseZeroGate':original_passed,**m},
            'limitations':['Original hardware phase-zero parity only; moving references are software captures.',
                'Exterior shader shadow differs; no full-frame optical equivalence.',
                'Dart committed cycles and original WebGL submission/rAF do not measure equivalent work.',
                'Flutter web RSS unavailable; original root-process RSS is not total browser memory.',
                'No presentation, GPU-time, energy or speedup claim.']}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for key in ('flutter','original','source-identity','build-tree','out'):
        p.add_argument('--'+key, required=True, type=Path)
    p.add_argument('--reference',type=Path,help='Animated moving-phase reference directory')
    a = p.parse_args()
    if a.out.exists():
        raise ValueError('Use a fresh comparison report path')
    try:
        result = compare(a)
    except Exception as exc:
        result = {'status':'failed','passed':False,'rankingAllowed':False,'error':str(exc)}
    with a.out.open('x',encoding='utf-8') as out:
        json.dump(result,out,indent=2)
        out.write('\n')
    print(f"{result['status']}: {a.out}")
    return 0 if result['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
