"""Lower-read screening against the accepted rotated 24-read edge kernel.
CPU only; run from repository root with existing Pillow. No shader changes.
The prior held-out sources are reused, so this is a validation split, not a
fresh blind test of the broader optimization effort.
"""
import argparse
import json
import math
from pathlib import Path

from evaluate import (F, REF, GOLD, Texture, load, normalize, spiral, kernel,
                      metrics, geometry, clamp)

BASE = normalize(spiral(24, phase=.37))
BUDGETS = (12, 16, 20)
PATTERNS = {}


def symmetric(n, phase):
    """Antithetic pairs with matched radial Gaussian weight."""
    points = []
    for i in range(n // 2):
        r = 2.5 * math.sqrt((i+.5)/(n/2))
        a = (i+.5)*GOLD + phase
        x,y = r*math.cos(a),r*math.sin(a)
        w = math.exp(-.5*r*r)
        points.extend(((x,y,w),(-x,-y,w)))
    return points


def rings(counts, phase):
    """Integrate radial Gaussian mass per equal-area annulus."""
    points=[]
    done=0
    n=sum(counts)
    for j,k in enumerate(counts):
        lo=2.5*math.sqrt(done/n)
        hi=2.5*math.sqrt((done+k)/n)
        r=math.sqrt((lo*lo+hi*hi)/2)
        w=(math.exp(-lo*lo/2)-math.exp(-hi*hi/2))/k
        for i in range(k):
            a=2*math.pi*i/k+j*GOLD+phase
            points.append((r*math.cos(a),r*math.sin(a),w))
        done+=k
    return points


for n,counts in ((12,(4,8)),(16,(4,4,8)),(20,(4,8,8))):
    for phase in (0.,.37,.79,1.57):
        for radius in (2.5,2.7):
            PATTERNS[f'{n}-spiral-r{radius}-p{phase}']=normalize(spiral(n,radius,phase))
        PATTERNS[f'{n}-pair-p{phase}']=normalize(symmetric(n,phase))
        PATTERNS[f'{n}-rings-p{phase}']=normalize(rings(counts,phase))
assert all(len(p)==int(k.split('-')[0]) for k,p in PATTERNS.items())


def cases(id, sigmas, shift, patterns):
    tex=Texture(load(id))
    dpr=F[id]['dpr']
    centers=[((x+.5)*dpr,(y+.5)*dpr) for y in range(15+shift,211,19)
             for x in range(15+shift,308,23)]
    out=[]
    for sigma in sigmas:
        ref=[kernel(tex,x,y,sigma*dpr,REF,True) for x,y in centers]
        rows={}
        for name,p in patterns.items():
            errors=[abs(a-b) for (x,y),r in zip(centers,ref)
                    for a,b in zip(kernel(tex,x,y,sigma*dpr,p),r)]
            rows[name]=metrics(errors)
        out.append({'id':id,'sigmaLogical':sigma,'centers':len(centers),'metrics':rows})
    return out


def anchor(patterns):
    # Whole pinned interior, exact retained upstream composite and production
    # optical equations from previous validated CPU proxy, not native renders.
    id='frost-isolated-1x'
    tex=Texture(load(id))
    ref=load(id,'composite')
    v=F[id]['layers'][0]['values']
    errors={name:[] for name in patterns}
    count=0
    for y in range(52,172):
        for x in range(50,270):
            d,at,shade=geometry(x+.5,y+.5,v)
            if d>=-2:continue
            count+=1
            r=ref.getpixel((x,y))
            for name,p in patterns.items():
                color=shade(kernel(tex,*at,v['uFrostBlur'],p))
                errors[name].extend(abs(a-b) for a,b in zip(color,r))
    return {'centers':count,'metrics':{name:metrics(e) for name,e in errors.items()}}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output',type=Path,default=Path('tool/frost_optimization/lower_reads_results.json'))
    args=parser.parse_args()
    train=cases('frost-isolated-1x',(4,7,10),0,{'accepted24':BASE,**PATTERNS})
    scores={name:sum(c['metrics'][name]['mae']/c['metrics']['accepted24']['mae']
                     for c in train)/len(train) for name in PATTERNS}
    winners={n:min((k for k in PATTERNS if len(PATTERNS[k])==n),key=scores.get)
             for n in BUDGETS}
    selected={'accepted24':BASE,**{k:PATTERNS[k] for k in winners.values()}}
    print('Training winners:',winners,flush=True)
    validation=[]
    for id in ('moving-press-b','edge-isolated-2x'):
        validation.extend(cases(id,(3,7,12),7,selected))
    # Predeclared conservative screening: full CPU anchor MAE<=3 and P95<=10;
    # held-out mean relative MAE<=1.05 and no case >1.15, p95 <=1.15 per case.
    # These are selection diagnostics only; never substitute for native gates.
    optical=anchor(selected)
    decisions={}
    for n,k in winners.items():
        ratios=[c['metrics'][k]['mae']/c['metrics']['accepted24']['mae'] for c in validation]
        tails=[c['metrics'][k]['p95']/max(c['metrics']['accepted24']['p95'],1e-9) for c in validation]
        a=optical['metrics'][k]
        passed=sum(ratios)/len(ratios)<=1.05 and max(ratios)<=1.15 and max(tails)<=1.15 and a['mae']<=3 and a['p95']<=10
        decisions[k]={'reads':n,'reduction':1-n/24,'meanValidationRatio':sum(ratios)/len(ratios),
                      'worstValidationRatio':max(ratios),'worstP95Ratio':max(tails),
                      'cpuScreenPass':passed}
    output={'method':'CPU bilinear, 32-tap approximate mip target; full pinned optical interior vs actual upstream PNG',
            'reportedNative24':{'mae':2.666543,'p95':8,'exteriorMax':0,'source':'prime reported native gate, not independently executed here'},
            'selection':'per budget train mean relative MAE; no reselection on validation or anchor',
            'limitations':'reused held-out sources from earlier search, synthetic image family, CPU not native, 24 reads refers to blur kernel only',
            'trainScores':scores,'winners':winners,'patterns':selected,'train':train,
            'validation':validation,'anchor':optical,'decisions':decisions}
    args.output.write_text(json.dumps(output,indent=2)+'\n',encoding='utf8')
    print(json.dumps({'anchor':optical,'decisions':decisions},indent=2))


if __name__=='__main__':
    main()

