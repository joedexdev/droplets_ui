"""Compare untimed actual Flutter images to pinned phase references.
Existing Pillow only; no browser or engine launched. Exit nonzero for a failed
gate but preserve the report. Run only on fresh output directories.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
from PIL import Image

PIN = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86'
FRAGMENT = '481c4051eecc623b95cc6b5d89a220efed27587559e43257b416b92d4ab5c44a'
PHASES = [0, 17, 30, 90]
FLUTTER_IDLE_KEYS = ('stagePaint','sourcePaint','layerPaint','artifactCapture',
                     'phaseStep','explicitPaint','explicitBind','captureInvalidation',
                     'captureScheduled','captureAttempt','captureStarted','capturePublished')
ORIGINAL_IDLE_KEYS = ('renderCalls','sourceCanvasDraws','webglDraws',
                      'compositeDraws','artifactCaptures','requestedRaf')


def validate_idle(record, runtime):
    """Validate real idle evidence without requiring synthetic frame samples."""
    s = record['staticIdle']
    flutter = runtime == 'flutter'
    keys = FLUTTER_IDLE_KEYS if flutter else ORIGINAL_IDLE_KEYS
    unit = 'Us' if flutter else 'Ms'
    scale = 1000000 if flutter else 1000
    warmup = record['warmupSeconds'] * scale if flutter else record['warmupMs']
    duration = record['measurementSeconds'] * scale if flutter else record['measurementMs']
    elapsed = record['elapsed' + unit]
    if (record['freshness'] != 'retained' or s['phase'] != 0 or
            s['zeroWorkPassed'] is not True or
            s['warmupElapsed' + unit] < warmup or
            s['measurementElapsed' + unit] != elapsed or elapsed < duration):
        raise ValueError(f'{runtime} idle duration/identity mismatch')
    for window in ('warmupDeltas','measurementDeltas'):
        if set(s[window]) != set(keys) or any(s[window][key] != 0 for key in keys):
            raise ValueError(f'{runtime} unexpected or missing idle work: {window}')
    pre = s['preflightWork']
    if flutter:
        if (record.get('diagnosticsEnabled') is not True or
                record['cycles'] or pre['artifactCapture'] != 3 or
                pre['phaseStep'] != 0 or pre['explicitPaint'] < 1 or
                pre['layerPaint'] < 1 or record['summary']['cycleWallUs']['count'] != 0):
            raise ValueError('Flutter static preflight/timing mismatch')
        for key in ('frameTimingCallbackRows','frameTimingWindowRows'):
            if not isinstance(record[key], list):
                raise ValueError('Missing actual Flutter callback inventory')
        window = record['frameTimingWindow']
        selected = [row for row in record['frameTimingCallbackRows']
                    if window['afterUs'] < row['vsyncUs'] <= window['throughUs']]
        if selected != record['frameTimingWindowRows']:
            raise ValueError('Flutter static callback attribution mismatch')
    elif (record['samples'] or record['gpuSamples'] or s['rafCallbackRows'] or
          pre['renderCalls'] != 1 or pre['webglDraws'] != 1 or
          pre['artifactCaptures'] != 3 or pre['requestedRaf'] != 0 or
          pre['sourceCanvasDraws'] != 0 or pre['compositeDraws'] != 2):
        raise ValueError('Original static preflight/timing mismatch')
    if any(not isinstance(record.get(k), int) or record[k] <= 0
           for k in ('processRssStartBytes','processRssEndBytes')):
        raise ValueError(f'{runtime} missing owned process RSS')


def select_phases(f, r, requested=None):
    motion = f.get('motion','animated')
    if motion not in ('static','animated') or (requested is not None and requested != motion):
        raise ValueError('Motion mismatch')
    phases = [0] if motion == 'static' else PHASES
    reference_phases = [c['motionPhase'] for c in r['captures']]
    if ([c['phase'] for c in f['preflightPhases']] != phases or
            reference_phases not in ([phases, PHASES] if motion == 'static' else [phases])):
        raise ValueError('Missing or unordered preflight phases')
    if motion == 'static':
        validate_idle(f, 'flutter')
    return motion, phases


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_image(path, size, digest=None):
    if digest is not None and sha(path) != digest:
        raise ValueError(f'Hash mismatch: {path}')
    with Image.open(path) as image:
        if image.size != size:
            raise ValueError(f'Wrong image dimensions: {path}')
        return image.convert('RGBA').tobytes()


def metric(hist):
    n = sum(hist)
    if not n:
        raise ValueError('Empty metric region')
    total = 0
    p95 = None
    for i, count in enumerate(hist):
        total += count
        if p95 is None and total >= .95 * n:
            p95 = i
    return {'channels': n, 'mae': sum(i*c for i,c in enumerate(hist))/n,
            'p95': p95, 'max': max(i for i,c in enumerate(hist) if c)}


def distance(x,y,v,dpr):
    unit=v['uUnit']/dpr
    x-=v['uCenter'][0]*unit
    y-=v['uCenter'][1]*unit
    radius=v['uCorners'][0 if x<0 and y<0 else 3 if x<0 else 1 if y<0 else 2]*unit
    qx=abs(x)-v['uHalf'][0]*unit+radius
    qy=abs(y)-v['uHalf'][1]*unit+radius
    return math.hypot(max(qx,0),max(qy,0))+min(max(qx,qy),0)-radius


def measure(source,expected,actual,ref_layer,actual_layer,size,v,dpr):
    w,h=size
    hist=[0]*256
    frame=[0]*256
    exterior=[0]*256
    upstream_exterior=[0]*256
    intersection=union=0
    alpha_error=0
    changed=0
    # RGB SSIM over nonoverlapping 8x8 physical-pixel interior windows.
    # Include only the designated interior; avoid dilution by unchanged page.
    windows={}
    for y in range(h):
        for x in range(w):
            d=distance((x+.5)/dpr,(y+.5)/dpr,v,dpr)
            i=(y*w+x)*4
            ra,aa=ref_layer[i+3],actual_layer[i+3]
            intersection+=ra>=128 and aa>=128
            union+=ra>=128 or aa>=128
            alpha_error+=abs(ra-aa)
            for c in range(3):
                e=abs(actual[i+c]-expected[i+c])
                frame[e]+=1
                if d<-2/dpr:
                    hist[e]+=1
                    changed+=abs(actual[i+c]-source[i+c])>12
                    stats=windows.setdefault((x//8,y//8,c),[0,0,0,0,0,0])
                    a,b=expected[i+c],actual[i+c]
                    stats[0]+=1;stats[1]+=a;stats[2]+=b
                    stats[3]+=a*a;stats[4]+=b*b;stats[5]+=a*b
                elif d>2/dpr:
                    exterior[abs(actual[i+c]-source[i+c])]+=1
                    upstream_exterior[abs(expected[i+c]-source[i+c])]+=1
    c1=(.01*255)**2;c2=(.03*255)**2
    structural=[]
    for n,sa,sb,saa,sbb,sab in windows.values():
        if n<16: continue
        ma,mb=sa/n,sb/n
        va=max(0,saa/n-ma*ma);vb=max(0,sbb/n-mb*mb);cov=sab/n-ma*mb
        ssim=((2*ma*mb+c1)*(2*cov+c2))/((ma*ma+mb*mb+c1)*(va+vb+c2))
        structural.append((n,ssim))
    if not structural: raise ValueError('No valid interior SSIM windows')
    return {'interior':metric(hist),'fullFrame':metric(frame),
            'interiorSsim':sum(n*s for n,s in structural)/sum(n for n,s in structural),
            'ssimWindowChannels':len(structural),
            'outsideVsSource':metric(exterior),'upstreamOutsideVsSource':metric(upstream_exterior),
            'silhouetteIou':intersection/union,'layerAlphaMae':alpha_error/(w*h),
            'changedInteriorChannels':changed}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--flutter',required=True,type=Path)
    p.add_argument('--reference',required=True,type=Path)
    p.add_argument('--original',type=Path,help='Optional actual run_original.mjs phase-zero result')
    p.add_argument('--motion',choices=('static','animated'),help='Require this trial motion; default from Flutter report')
    p.add_argument('--out',required=True,type=Path)
    a=p.parse_args()
    if a.out.exists():
        raise ValueError('Use a new comparison report path')
    f=read_json(a.flutter/'report.json')
    r=read_json(a.reference/'manifest.json')
    if f['status']!='completed' or r['status']!='completed':
        raise ValueError('Incomplete Flutter/reference trial')
    for record in (f,r):
        if record['upstream']['commit']!=PIN or record['upstream']['fragmentSha256']!=FRAGMENT:
            raise ValueError('Pin mismatch')
    if (f['fixture'],f['freshness'])!=(r['fixture'],r['freshness']):
        raise ValueError('Fixture/freshness mismatch')
    size=(f['width'],f['height']);dpr=f['dpr']
    if size!=(320*dpr,224*dpr):
        raise ValueError('Invalid Flutter viewport')
    motion, phases = select_phases(f, r, a.motion)
    if f['fixtureEntry']['layers'][0]['values']!=r['captures'][0]['layers'][0]['values']:
        raise ValueError('Pinned phase-zero material uniform mismatch')
    rows=[]
    for cap,pre in zip(r['captures'][:len(phases)],f['preflightPhases']):
        phase=cap['motionPhase']
        if cap['dpr']!=dpr or cap['sourceShiftLogical']!=pre['wrapLogical']:
            raise ValueError('DPR/source offset mismatch')
        v=cap['layers'][0]['values']
        unit=v['uUnit']/dpr
        cx,cy=(c*unit for c in v['uCenter'])
        hx,hy=(c*unit for c in v['uHalf'])
        bounds=[cx-hx,cy-hy,cx+hx,cy+hy]
        if any(abs(x-y)>1e-6 for x,y in zip(bounds,pre['boundsLogical'])):
            raise ValueError('Geometry mismatch')
        ref={k:read_image(a.reference/cap[k]['file'],size,cap[k]['sha256'])
             for k in ('source','composite','layer')}
        actual={k:read_image(a.flutter/f'phase-{phase}-{k}.png',size)
                for k in ('source','composite','layer')}
        same=actual['source']==ref['source']
        m=measure(ref['source'],ref['composite'],actual['composite'],ref['layer'],actual['layer'],size,v,dpr)
        passed=(pre['passed'] and same and m['interior']['mae']<=3 and
                m['interior']['p95']<=10 and m['outsideVsSource']['max']<=1 and
                m['silhouetteIou']>=.98 and m['interiorSsim']>=.98 and m['changedInteriorChannels']>100)
        rows.append({'phase':phase,'sourcePixelsExact':same,'boundsLogical':bounds,
                     'flutterPngHashes':{k:sha(a.flutter/f'phase-{phase}-{k}.png') for k in actual},
                     'referencePngHashes':{k:cap[k]['sha256'] for k in ref},
                     **m,'passedInteriorAndSilhouetteGate':passed})
    original=None
    if a.original:
        o=read_json(a.original/'report.json')
        if o['status']!='completed' or o['upstream']['commit']!=PIN or o['upstream']['fragmentSha256']!=FRAGMENT:
            raise ValueError('Original timed trial incomplete or wrong pin')
        q=o['result'];conf=o['configuration']
        if conf.get('motion','animated') != motion or q.get('motion','animated') != motion:
            raise ValueError('Original timed trial motion mismatch')
        if motion == 'static':
            validate_idle(q, 'original')
        if (q['fixture'],q['freshness'],q['dpr'],q['width'],q['height'])!=(f['fixture'],f['freshness'],dpr,*size):
            raise ValueError('Original timed trial configuration mismatch')
        if conf['seconds']!=f['measurementSeconds'] or conf['warmup']!=f['warmupSeconds']:
            raise ValueError('Trial durations mismatch')
        images={k:read_image(a.original/q['preflight'][k]['file'],size,q['preflight'][k]['sha256'])
                for k in ('source','composite','layer')}
        cap=r['captures'][0]
        expected={k:read_image(a.reference/cap[k]['file'],size,cap[k]['sha256'])
                  for k in ('source','composite','layer')}
        v=cap['layers'][0]['values']
        m=measure(expected['source'],expected['composite'],images['composite'],
                  expected['layer'],images['layer'],size,v,dpr)
        # Original contains the expected exterior shadow; use direct full-frame
        # parity instead of Flutter's exterior-identity requirement.
        original={'sourcePixelsExact':images['source']==expected['source'],
                  **m,'hardwareRequested':conf['hardware'],
                  'renderer':q['environment']['renderer'],
                  'passedPhaseZeroGate':images['source']==expected['source'] and m['fullFrame']['mae']<=3
                      and m['fullFrame']['p95']<=10 and m['silhouetteIou']>=.98 and m['interiorSsim']>=.98}
    passed=all(row['passedInteriorAndSilhouetteGate'] for row in rows) and (original is None or original['passedPhaseZeroGate'])
    report={'fixture':f['fixture'],'freshness':f['freshness'],'motion':motion,'dpr':dpr,'quality':f['quality'],
            'passed':passed,'phases':rows,'originalTimedPhaseZero':original,
            'fullFrameEquivalent':False,
            'limitations':['Original exterior shader shadow is not implemented by LiquidSurface.',
                'Reference software capture does not prove original hardware moving-phase parity.',
                'Flutter timing includes actual committed framework frames; original submission/rAF/query timing measures different work.',
                'No direct GPU-time, presentation FPS, or full application speedup claim.'],
            'timingInterpretation':'Pixel gate is necessary, not sufficient for cross-runtime performance equivalence.'}
    a.out.parent.mkdir(parents=True,exist_ok=True)
    a.out.write_text(json.dumps(report,indent=2)+'\n',encoding='utf8')
    print(f'{"PASS" if passed else "FAIL"}: {a.out}')
    return 0 if passed else 1


if __name__=='__main__':
    raise SystemExit(main())

