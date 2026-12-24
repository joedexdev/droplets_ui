"""Offline composite-only comparison of isolated adapters to pinned phases.

No synthetic alpha, no renderer or browser launch. A composite pass is only a
necessary pixel check: equivalent-quality ranking remains disallowed.
"""
import argparse
import json
import math
from pathlib import Path
import sys

# Share the production comparator's metric and geometric mask definitions.
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from compare_fixture_phases import (PIN, FRAGMENT, PHASES, distance, metric,
                                    read_json, sha, read_image)

PINS = {
    'g1455': '9b0f62827c64618648b39772117969bafa7c51a1',
    'liquid_glass_widgets': '7f6370053d5562356c6a677e6ade81d54a2431ae',
    'liquid_glass_easy': 'ba732aa38927a05c2a8604f843fa4bb54b87fb14',
    'liquid_glass_renderer': '9292da98aa1b07953cab098b725a988546f22414',
    'liquidum': 'a0541304526209c00b9a62a98cac5a29793bda14',
}
STOCK = {'stock-no-glass', 'stock-blur'}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def reference_image(root, descriptor, size):
    path = (root / descriptor['file']).resolve()
    require(path.is_relative_to(root.resolve()), 'Reference path escapes manifest directory')
    require(path.stat().st_size == descriptor['bytes'], f'Reference size mismatch: {path}')
    return read_image(path, size, descriptor['sha256'])


def wrap_source(source, size, shift, dpr):
    """Exact integer wrapped source, independent of any optical layer."""
    w, h = size
    cut = (shift * dpr % w) * 4
    stride = w * 4
    return b''.join(source[i+cut:i+stride] + source[i:i+cut]
                    for i in range(0, h*stride, stride))


def regions(size, v, dpr):
    """Same physical-pixel guard bands as compare_fixture_phases.py."""
    w, h = size
    interior, edge, exterior, fresh = [], [], [], []
    for y in range(h):
        for x in range(w):
            d = distance((x+.5)/dpr, (y+.5)/dpr, v, dpr)
            i = y*w+x
            if d < -2/dpr:
                interior.append(i)
            elif d > 2/dpr:
                exterior.append(i)
            else:
                edge.append(i)
            # Exact adapter freshness MAE mask, separate from parity mask.
            if d <= -3:
                fresh.append(i)
    return interior, edge, exterior, fresh


def rgb_metric(a, b, pixels):
    hist = [0]*256
    for i in pixels:
        j = i*4
        for c in range(3):
            hist[abs(a[j+c]-b[j+c])] += 1
    return metric(hist)


def measure(source, expected, actual, size, masks):
    interior, edge, exterior, _ = masks
    windows = {}
    changed = 0
    w, h = size
    for i in interior:
        y, x = divmod(i, w)
        j = i*4
        for c in range(3):
            a, b = expected[j+c], actual[j+c]
            changed += abs(b-source[j+c]) > 12
            s = windows.setdefault((x//8, y//8, c), [0]*6)
            s[0] += 1
            s[1] += a
            s[2] += b
            s[3] += a*a
            s[4] += b*b
            s[5] += a*b
    c1, c2 = (.01*255)**2, (.03*255)**2
    structural = []
    for n, sa, sb, saa, sbb, sab in windows.values():
        if n < 16:
            continue
        ma, mb = sa/n, sb/n
        va, vb = max(0, saa/n-ma*ma), max(0, sbb/n-mb*mb)
        cov = sab/n-ma*mb
        score = ((2*ma*mb+c1)*(2*cov+c2))/((ma*ma+mb*mb+c1)*(va+vb+c2))
        structural.append((n, score))
    require(structural, 'No valid interior SSIM windows')
    m = {
        'interior': rgb_metric(expected, actual, interior),
        'edgeBand': rgb_metric(expected, actual, edge),
        'fullFrame': rgb_metric(expected, actual, range(w*h)),
        'interiorSsim': sum(n*s for n,s in structural)/sum(n for n,s in structural),
        'ssimWindowChannels': len(structural),
        'outsideVsSource': rgb_metric(source, actual, exterior),
        'upstreamOutsideVsSource': rgb_metric(source, expected, exterior),
        'changedInteriorChannels': changed,
        'compositeAlphaExact': expected[3::4] == actual[3::4],
        'silhouetteIou': None,
        'layerAlphaMae': None,
    }
    m['passedCompositeMetrics'] = (
        m['interior']['mae'] <= 3 and m['interior']['p95'] <= 10
        and m['outsideVsSource']['max'] <= 1 and m['interiorSsim'] >= .98
        and changed > 100 and m['compositeAlphaExact'])
    return m


def classify(old, new, separation, noise):
    tolerance = max(.5, noise*3)
    if separation <= tolerance*2:
        return 'indeterminate'
    if new+tolerance < old:
        return 'closerCurrent'
    if old+tolerance < new:
        return 'closerOld'
    return 'indeterminate'


def number(value, name):
    require(type(value) in (int, float) and math.isfinite(value) and value >= 0,
            f'Invalid {name}')
    return value


def near(actual, claimed, name):
    require(abs(actual-number(claimed, name)) <= 1e-6, f'Freshness {name} mismatch')


def proxy_matches(probe, shift):
    """Validate reported actual-atlas evidence; raw atlas PNG is not retained."""
    if not isinstance(probe, dict) or probe.get('available') is not True:
        return False
    old = number(probe.get('oldMae'), 'atlas old MAE')
    new = number(probe.get('currentMae'), 'atlas current MAE')
    inferred = ('indeterminate' if abs(old-new) < max(1, min(old,new)*.1)
                else 'closerOld' if old < new else 'closerCurrent')
    return (probe.get('classification') == inferred
            == ('closerOld' if shift == 0 else 'closerCurrent')
            and probe.get('publicationTaggedShift') == shift
            and type(probe.get('generation')) is int and probe['generation'] > 0
            and number(probe.get('atlasPixelRatio'), 'atlas pixel ratio') > 0
            and number(probe.get('atlasWidth'), 'atlas width') > 0
            and number(probe.get('atlasHeight'), 'atlas height') > 0)


def freshness(adapter_root, f, source, ref, size, dpr, masks):
    p = f['freshnessProbe']
    require(p['sourceStepLogicalPixels'] == 34, 'Unexpected freshness source step')
    require([r['readbackIndex'] for r in p['samples']] == list(range(8)),
            'Missing/unordered freshness readbacks')
    load = lambda name: read_image(adapter_root / (name+'.png'), size)
    old = load('freshness-old')
    current = load('freshness-current')
    current_source = wrap_source(source, size, 34, dpr)
    exterior, fresh = masks[2], masks[3]
    sep = rgb_metric(old, current, fresh)['mae']
    near(sep, p['templateSeparationMae'], 'template separation')
    # repeatOld is not saved by the runner; this noise floor is reported evidence.
    noise = number(p['repeatOldNoiseMae'], 'repeat noise')
    old_gate = measure(source, ref, old, size, masks)
    current_outside = rgb_metric(current_source, current, exterior)
    current_alpha_exact = current[3::4] == current_source[3::4]
    rows = []
    last_stamp = -1
    for row in p['samples']:
        i = row['readbackIndex']
        snap = load(f'freshness-sample-{i}')
        od = rgb_metric(old, snap, fresh)['mae']
        nd = rgb_metric(current, snap, fresh)['mae']
        label = classify(od, nd, sep, noise)
        near(od, row['oldMae'], f'sample {i} old MAE')
        near(nd, row['currentMae'], f'sample {i} current MAE')
        require(label == row['classification'], f'Sample {i} classification mismatch')
        stamp = number(row['frameworkVsyncSinceStepUs'], 'framework timestamp')
        require(stamp >= last_stamp, 'Nonmonotonic freshness timestamps')
        last_stamp = stamp
        rows.append({
            'readbackIndex': i, 'frameworkVsyncSinceStepUs': stamp,
            'oldMae': od, 'currentMae': nd, 'classification': label,
            'outsideVsCurrentSource': rgb_metric(current_source, snap, exterior),
            'compositeAlphaExact': snap[3::4] == current_source[3::4],
            'pngSha256': sha(adapter_root/f'freshness-sample-{i}.png'),
            'reportedAtlasMatchesCurrent': proxy_matches(row.get('proxyAtReadbackStart'), 34),
        })
    first = next((r['readbackIndex'] for r in rows
                  if r['classification'] == 'closerCurrent'), -1)
    require(first == p['firstCurrentReadbackIndex'], 'First current readback mismatch')
    atlas = (proxy_matches(p.get('oldProxy'), 0)
             and proxy_matches(p.get('currentProxy'), 34)
             and proxy_matches(p.get('proxyBeforeChange'), 0)
             and rows[-1]['reportedAtlasMatchesCurrent'])
    # A transparent live backdrop can advance even with stale captured refraction.
    composite_step = (old_gate['passedCompositeMetrics'] and current_outside['max'] <= 1
                      and current_alpha_exact
                      and all(r['outsideVsCurrentSource']['max'] <= 1
                              and r['compositeAlphaExact'] for r in rows)
                      and rows[-1]['classification'] == 'closerCurrent')
    return {
        'oldVsPinnedPhaseZero': old_gate,
        'currentOutsideVsExactWrappedSource': current_outside,
        'currentCompositeAlphaExact': current_alpha_exact,
        'templateSeparationMae': sep, 'reportedRepeatOldNoiseMae': noise,
        'firstCurrentReadbackIndex': first, 'samples': rows,
        'templatePngSha256': {k: sha(adapter_root/f'freshness-{k}.png')
                              for k in ('old','current')},
        'compositeStepConsistent': composite_step,
        'reportedControlledAtlasEvidence': atlas,
        'fixedLensCurrentPinnedCompositeAvailable': False,
        'scope': ('Fixed geometry, source shift 0 to 34. The original phase-17 '
                  'composite has moved geometry and cannot serve as this template. '
                  'Current lens optics are not independently compared to a fixed-lens '
                  'original. Noise and actual atlas diagnostics are reported, not '
                  'recomputed from raw textures. Readback index is not display age.'),
    }


def compare(adapter_root, reference_root, pinned):
    f = read_json(adapter_root/'report.json')
    r = read_json(reference_root/'manifest.json')
    base = read_json(pinned)
    for record in (f,r,base):
        require(record['upstream']['commit'] == PIN
                and record['upstream']['fragmentSha256'] == FRAGMENT,
                'Upstream pin mismatch')
        require(record['upstream'] == base['upstream'], 'Upstream hash metadata mismatch')
    for key in ('driverSha256','fixtureFileSha256'):
        require(r[key] == base[key], f'Reference {key} mismatch')
    root = Path(__file__).resolve().parents[3]
    for name, path in (
        ('driverSha256', root/'tool/reference_capture/driver.js'),
        ('fixtureFileSha256', root/'tool/reference_capture/fixtures.json'),
        ('launcherSha256', root/'tool/competitive_benchmark/capture_fixture_phases.mjs'),
    ):
        require(r[name] == sha(path), f'Reference {name} differs from audited capture source')
    require(f['status'] == r['status'] == 'completed', 'Incomplete adapter/reference run')
    require(f['profile'] is True, 'Adapter is not a profile run')
    require(f['motion'] == 'animated',
            'Static lens has no matching exact moving-phase reference')
    require(f['fixture'] in ('edge-isolated-1x','edge-isolated-2x')
            and f['freshness'] in ('scroll','retained')
            and (f['fixture'],f['freshness']) == (r['fixture'],r['freshness']),
            'Fixture/freshness mismatch')
    adapter = f['adapter']
    require(adapter in PINS or adapter in STOCK, 'Unknown adapter')
    if adapter in PINS:
        require(f['configuration']['commit'] == PINS[adapter], 'Competitor pin mismatch')
    entries = [e for e in base['captures'] if e['id'] == f['fixture']]
    require(len(entries) == 1 and f['fixtureEntry'] == entries[0],
            'Exact pinned phase-zero fixture entry mismatch')
    entry = entries[0]
    dpr = entry['dpr']
    size = (entry['width'],entry['height'])
    require(dpr in (1,2) and size == (320*dpr,224*dpr)
            and f['fixture'] == f'edge-isolated-{dpr}x', 'Invalid viewport')
    require(r['phases'] == PHASES
            and [c['motionPhase'] for c in r['captures']] == PHASES
            and [c['phase'] for c in f['preflight']] == PHASES,
            'Missing or unordered preflight phases')
    require(len(entry['layers']) == 1, 'Expected one pinned layer')
    base_v = entry['layers'][0]['values']
    require(base_v['uUnit'] == dpr and base_v['uCenter'] == [160,112]
            and base_v['uHalf'] == [110,60] and base_v['uCorners'] == [59.5]*4,
            'Unexpected pinned phase-zero geometry')
    source0 = reference_image(pinned.parent, entry['source'], size)
    composite0 = reference_image(pinned.parent, entry['composite'], size)
    rows = []
    masks0 = None
    for cap, pre in zip(r['captures'], f['preflight']):
        phase = cap['motionPhase']
        shift = (phase*2)%320 if f['freshness'] == 'scroll' else 0
        require((cap['width'],cap['height']) == size and cap['dpr'] == dpr
                and cap['sourceShiftLogical'] == cap['phase'] == shift
                and cap['id'] == f'phase-{phase}', 'Reference geometry/shift identity mismatch')
        require(len(cap['layers']) == 1, 'Expected one reference layer')
        v = cap['layers'][0]['values']
        require({k:x for k,x in v.items() if k != 'uCenter'} ==
                {k:x for k,x in base_v.items() if k != 'uCenter'},
                'Reference material uniform mismatch')
        unit = v['uUnit']/dpr
        expected_center = (160+16*math.sin(phase*math.pi/60),112)
        require(len(v['uCenter']) == 2 and
                all(abs(a*unit-b) <= 1e-6 for a,b in zip(v['uCenter'],expected_center)),
                'Reference moving center mismatch')
        src = reference_image(reference_root, cap['source'], size)
        ref = reference_image(reference_root, cap['composite'], size)
        require(src == wrap_source(source0,size,shift,dpr), 'Reference source wrap mismatch')
        if phase == 0:
            require(ref == composite0, 'Reference phase-zero composite mismatch')
        paths = {k: adapter_root/f'phase-{phase}-{k}.png' for k in ('source','composite')}
        a_source, actual = (read_image(paths[k],size) for k in ('source','composite'))
        same = a_source == src
        masks = regions(size,v,dpr)
        if phase == 0:
            masks0 = masks
        m = measure(src,ref,actual,size,masks)
        rows.append({
            'phase':phase,'sourceShiftLogical':shift,
            'sourcePixelsExact':same,'reportedSourceExact':pre['sourceExact'],
            'reportedConfirmedOptics':pre.get('confirmedOptics'),
            'adapterPngSha256':{k:sha(p) for k,p in paths.items()},
            'referencePngSha256':{k:cap[k]['sha256'] for k in paths},
            **m,
            'passedCompositeGate':same and pre['sourceExact'] is True
                and m['passedCompositeMetrics'],
        })
    fresh = freshness(adapter_root,f,source0,composite0,size,dpr,masks0)
    composite_pass = all(row['passedCompositeGate'] for row in rows)
    reasons = ['Actual transparent optical layer absent: existing silhouette IoU gate cannot be evaluated.']
    if not composite_pass:
        reasons.append('At least one phase failed source equality or unchanged composite metric thresholds.')
    if adapter in STOCK:
        reasons.append('Stock baseline is a control, not a real glass renderer.')
    if adapter in {'liquid_glass_renderer','liquidum'}:
        reasons.append('Pinned real optical route is unsupported on Windows.')
    confirmed = adapter == 'g1455' and all(
        pre.get('confirmedOptics') is True
        and (pre.get('diagnostics',{}).get('opticalPaints') or 0) > 0
        and pre['diagnostics'].get('hasProxy') is True
        and pre['diagnostics'].get('cheapPaints') == 0
        and pre['diagnostics'].get('opaquePaints') == 0
        for pre in f['preflight'])
    if not confirmed:
        reasons.append('Real optical draw path not confirmed by public per-phase diagnostics.')
    if adapter == 'liquid_glass_widgets' and f['freshness'] == 'scroll':
        reasons.append('Pinned lightweight capture ignores source-pixel-only changes; stale scroll.')
    if not fresh['compositeStepConsistent']:
        reasons.append('Controlled composite source-step evidence failed or was inconclusive.')
    if not fresh['reportedControlledAtlasEvidence']:
        reasons.append('Actual sampled-texture freshness is unproven.')
    if f['freshness'] == 'retained':
        reasons.append('Held source has no changing-content requirement, but post-probe timed texture custody is unverified.')
    else:
        reasons.append('Controlled step/settled samples do not establish current-source freshness on every timed draw.')
    return {
        'status':'completed','adapter':adapter,'configuration':f['configuration'],
        'fixture':f['fixture'],'freshness':f['freshness'],'motion':f['motion'],'dpr':dpr,
        'sourceAndCompositeGatePassed':composite_pass,'phases':rows,
        'freshnessEvidence':fresh,'reportedRealOpticalPathConfirmed':confirmed,
        'existingOpticalGatePassed':False,'layerGateStatus':'unmeasured',
        'rankingAllowed':False,'equivalentQualityRankingExcludedReasons':reasons,
        'manifestSha256':{'adapter':sha(adapter_root/'report.json'),
                          'reference':sha(reference_root/'manifest.json'),'pinned':sha(pinned)},
        'scope': 'Untimed composite-only preflight; no alpha reconstruction, timing equivalence or GPU/presentation claim.',
    }


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--adapter', required=True, type=Path)
    p.add_argument('--reference', required=True, type=Path)
    p.add_argument('--pinned', type=Path,
                   default=Path(__file__).resolve().parents[3]/'reference/captures/manifest.json')
    p.add_argument('--out', required=True, type=Path)
    a = p.parse_args()
    if a.out.exists():
        p.error('Use a new output report path')
    try:
        report = compare(a.adapter,a.reference,a.pinned)
    except (ValueError, KeyError, TypeError, IndexError, OSError) as error:
        report = {'status':'invalid','error':str(error),'rankingAllowed':False,
                  'existingOpticalGatePassed':False}
    a.out.parent.mkdir(parents=True,exist_ok=True)
    with a.out.open('x',encoding='utf-8') as out:
        json.dump(report,out,indent=2,allow_nan=False)
        out.write('\n')
    passed = report.get('sourceAndCompositeGatePassed') is True
    print(f'{"COMPOSITE PASS" if passed else "COMPOSITE FAIL/INVALID"}; ranking disallowed: {a.out}')
    return 0 if passed else 1


if __name__ == '__main__':
    raise SystemExit(main())
