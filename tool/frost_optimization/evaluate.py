"""Bounded CPU-only frost-kernel screening. No native renderer/benchmark.
Run from repository root; requires only existing Pillow. Fixed candidates and
split, no adaptive tuning on validation. Outputs JSON to stdout.
"""
import hashlib
import json
import math
from pathlib import Path
from PIL import Image

ROOT = Path("reference/captures")
RESULT = Path("reference/results/production-milestone")
M = json.loads((ROOT / "manifest.json").read_text())
assert M["upstream"]["commit"] == "54339a38f2c8df4fd52243ece1e813cc4eeeaa86"
F = {f["id"]: f for f in M["captures"]}
GOLD = 2.39996323


def load(id, kind="source"):
    record = F[id][kind]
    p = ROOT / record["file"]
    assert hashlib.sha256(p.read_bytes()).hexdigest() == record["sha256"]
    return Image.open(p).convert("RGB")


class Texture:
    def __init__(self, image):
        self.levels = []
        while True:
            self.levels.append((image.width, image.height, list(image.getdata())))
            if image.width == image.height == 1:
                break
            image = image.resize((max(1, image.width // 2), max(1, image.height // 2)), Image.Resampling.BOX)

    def sample(self, x, y, level=0):
        w, h, pixels = self.levels[level]
        w0, h0, _ = self.levels[0]
        x = max(0., min(w-1., x*w/w0-.5))
        y = max(0., min(h-1., y*h/h0-.5))
        ix, iy = int(x), int(y)
        fx, fy = x-ix, y-iy
        j = iy*w+ix
        k = min(iy+1,h-1)*w+ix
        o = int(ix+1 < w)
        a,b,c,d = pixels[j],pixels[j+o],pixels[k],pixels[k+o]
        return tuple((a[i]*(1-fx)+b[i]*fx)*(1-fy)+(c[i]*(1-fx)+d[i]*fx)*fy for i in range(3))


def spiral(n, radius=2.5, phase=0., angle=GOLD):
    return [(r*math.cos(a),r*math.sin(a),math.exp(-.5*r*r))
            for i in range(n) for r,a in [(math.sqrt((i+.5)/n)*radius,(i+.5)*angle+phase)]]


def rings(counts, phase=0.):
    # Equal-area radial strata, with rings staggered to avoid aligned spokes.
    out = []
    used = 0
    for j,n in enumerate(counts):
        r = 2.5*math.sqrt((used+n/2)/sum(counts))
        lo, hi = 2.5*math.sqrt(used/sum(counts)), 2.5*math.sqrt((used+n)/sum(counts))
        mass = math.exp(-lo*lo/2)-math.exp(-hi*hi/2)
        for i in range(n):
            a = 2*math.pi*i/n+j*GOLD+phase
            out.append((r*math.cos(a),r*math.sin(a),mass/n))
        used += n
    return out


def paired(radius=2.5, phase=0.):
    # Antithetic pairs; cancel first moment exactly.
    out = []
    for i in range(12):
        r=math.sqrt((i+.5)/12)*radius
        a=(i+.5)*GOLD+phase
        x,y=r*math.cos(a),r*math.sin(a)
        w=math.exp(-.5*r*r)
        out.extend([(x,y,w),(-x,-y,w)])
    return out


# Fixed candidate family selected before any measurement.
PATTERNS = {"baseline":spiral(24)}
for radius in (2.3,2.5,2.7,2.9):
    PATTERNS[f"spiral-r{radius}"] = spiral(24,radius)
    PATTERNS[f"paired-r{radius}"] = paired(radius)
for counts in ((4,8,12),(6,8,10),(4,6,6,8)):
    for phase in (0., .37):
        PATTERNS[f"rings-{counts}-{phase}"] = rings(counts,phase)
for phase in (.37,.79,1.57):
    PATTERNS[f"rotated-{phase}"] = spiral(24,phase=phase)
assert all(len(p)==24 for p in PATTERNS.values())


def normalize(pattern):
    total=sum(w for _,_,w in pattern)
    return [(x,y,w/total) for x,y,w in pattern]


PATTERNS={name:normalize(p) for name,p in PATTERNS.items()}
REF=normalize(spiral(32))


def kernel(tex, x, y, sigma, pattern, mip=False):
    lod=max(math.log2(sigma*.8)-.5,0.) if mip else 0.
    low=min(int(lod),len(tex.levels)-1)
    high=min(low+1,len(tex.levels)-1)
    frac=lod-int(lod)
    r=g=b=0.
    for dx,dy,w in pattern:
        p,q=x+dx*sigma,y+dy*sigma
        v=tex.sample(p,q,low)
        if frac>0 and high!=low:
            z=tex.sample(p,q,high)
            v=tuple(a+(b-a)*frac for a,b in zip(v,z))
        r+=v[0]*w;g+=v[1]*w;b+=v[2]*w
    return r,g,b


def metrics(errors):
    e=sorted(errors)
    return {"mae":sum(e)/len(e),"p95":e[math.ceil(.95*len(e))-1],"channels":len(e)}


def raw_case(id,sigma,split):
    image=load(id)
    tex=Texture(image)
    dpr=F[id]["dpr"]
    # Disjoint logical centers between train and validation. The sigma values
    # differ too. Pixel centers are physical, source phase held out entirely.
    shift=0 if split=="train" else 7
    centers=[((x+.5)*dpr,(y+.5)*dpr) for y in range(15+shift,211,19)
             for x in range(15+shift,308,23)]
    expected=[kernel(tex,x,y,sigma*dpr,REF,True) for x,y in centers]
    errors={}
    for name,pattern in PATTERNS.items():
        errors[name]=metrics([abs(a-b) for (x,y),ref in zip(centers,expected)
            for a,b in zip(kernel(tex,x,y,sigma*dpr,pattern),ref)])
    return {"id":id,"sigmaLogical":sigma,"split":split,"centers":len(centers),"metrics":errors}


def clamp(x,a=0.,b=1.):
    return min(b,max(a,x))


def smooth(a,b,x):
    t=clamp((x-a)/(b-a))
    return t*t*(3-2*t)


def dist(x,y,hx,hy,r):
    qx,qy=abs(x)-hx+r,abs(y)-hy+r
    return math.hypot(max(qx,0),max(qy,0))+min(max(qx,qy),0)-r


def geometry(x,y,v):
    cx,cy=v["uCenter"];hx,hy=v["uHalf"];r=v["uCorners"][0]
    x-=cx;y-=cy
    d=dist(x,y,hx,hy,r)
    e=1.25
    dx=dist(x+e,y,hx,hy,r);dy=dist(x,y+e,hx,hy,r)
    ux,uy=dx-d+1e-6,dy-d+1e-6
    n=math.hypot(ux,uy);ux/=n;uy/=n
    bevel=v["uBevel"]
    height=lambda q:math.sqrt(max(0.,1-(1-clamp(-q/bevel)**(1/1.4))**2))
    h=height(d)
    nz=1/math.sqrt(1+((height(dx)-h)*42/e)**2+((height(dy)-h)*42/e)**2)
    band=50.4*.35*v["uEdgeBand"]/.35
    edge=1-smooth(0,band,-d)
    bend=v["uRefract"]*edge**v["uBendCurve"]
    at=(cx+x/(1+v["uMag"]*h)-ux*bend,cy+y/(1+v["uMag"]*h)-uy*bend)
    up,right,left,down=clamp(-uy),clamp(ux),clamp(-ux),clamp(uy)
    top=((1-smooth(-.05,.75,y/hy))*(1-x/hx*.12)*.3*.6+.02)
    dim=lambda x:clamp(x)**(1/2.2)
    inner=dim(1-smooth(-.19*bevel,-.024*bevel,d)*(up+left*.6+right*.3+down*.15)*.1*2.2)
    deep=dim(1-smooth(-.73*bevel,-.13*bevel,d)*left*.1*2)
    ring=dim(1-math.exp(-((d+bevel*.45)/(bevel*.26))**2)*(right*.9+up*.5+left*.4+down*.3)*.1*1.5)
    rim=1-smooth(0,1.1*1.6,abs(d+1.1*1.8))
    studio=right**2*math.exp(-(y/30)**2)*.9+down**2*.2+left**2*.55
    add=(1-.4*left*.85)*(rim*studio*.55+(1-nz)**6*right*.02)
    caustic=smooth(.72,.98,1-h)*down*.08
    def shade(rgb):
        lum=sum(c*w for c,w in zip(rgb,(.2126,.7152,.0722)))
        out=[]
        for i,c in enumerate(rgb):
            sat=clamp((lum+(c-lum)*v["uSaturation"])/255)
            tint=v["uFrost"]
            val=(sat*dim(1-top*(.72 if i==2 else 1))*(1-tint)+v["uColor"][i]*tint)
            val=val*inner*deep*ring+add+caustic*(1,.92,.86)[i]
            out.append(clamp(val)*255)
        return out
    return d,at,shade


def anchor(selected):
    id="frost-isolated-1x"
    source=load(id)
    ref=load(id,"composite")
    baseline_path=RESULT/"frost-isolated-1x-efficient-profile.png"
    native=Image.open(baseline_path).convert("RGB")
    tex=Texture(source)
    v=F[id]["layers"][0]["values"]
    # Sparse deterministic grid, not the full 72,852-channel native gate.
    errors={name:[] for name in ("retainedNative","cpuBaseline","cpuCandidate","nativeResidualPlusCandidateDelta","cpuVsNative")}
    count=0
    for y in range(53,172,4):
        for x in range(51,270,4):
            d,at,shade=geometry(x+.5,y+.5,v)
            if d>=-2:continue
            count+=1
            r=ref.getpixel((x,y));n=native.getpixel((x,y))
            b=shade(kernel(tex,*at,v["uFrostBlur"],PATTERNS["baseline"]))
            c=shade(kernel(tex,*at,v["uFrostBlur"],PATTERNS[selected]))
            for i in range(3):
                errors["retainedNative"].append(abs(n[i]-r[i]))
                errors["cpuBaseline"].append(abs(b[i]-r[i]))
                errors["cpuCandidate"].append(abs(c[i]-r[i]))
                errors["cpuVsNative"].append(abs(b[i]-n[i]))
                errors["nativeResidualPlusCandidateDelta"].append(abs(clamp(n[i]+c[i]-b[i],0,255)-r[i]))
    return {"selected":selected,"centers":count,"nativePngSha256":hashlib.sha256(baseline_path.read_bytes()).hexdigest(),
            "metrics":{name:metrics(e) for name,e in errors.items()}}


def main():
    train=[raw_case("frost-isolated-1x",s,"train") for s in (4,7,10)]
    # Select using train only: minimize equal-case mean normalized MAE.
    scores={name:sum(c["metrics"][name]["mae"]/c["metrics"]["baseline"]["mae"] for c in train)/len(train) for name in PATTERNS}
    selected=min(scores,key=scores.get)
    # No reselection using these held-out cases or the composite anchor.
    validation=[raw_case(id,s,"validation") for id in ("moving-press-b","edge-isolated-2x") for s in (3,7,12)]
    # Report actual native metrics separately, not projected.
    native=json.loads((RESULT/"profile-comparisons.json").read_text())
    native_rows=[e for e in native["results"] if e["fixture"]=="frost-isolated-1x"]
    print(json.dumps({"method":"CPU bilinear / approximate Pillow BOX mip chain; raw kernel vs 32-tap mip proxy; anchor CPU optical model, residual projection diagnostic only",
        "upstream":M["upstream"],"selection":"mean normalized train MAE only","selected":selected,
        "trainScores":scores,"patterns":PATTERNS,"train":train,"validation":validation,
        "anchor":anchor(selected),"retainedNative":native_rows},indent=2))


if __name__=="__main__":
    main()

