"""Package genuine matched gallery screenshot pairs for offline review; Python 3 + Pillow.

Usage: python gallery_evidence.py CAPTURE_DIR CLEAN_BUNDLE_DIR [--final] [--reviews FILE]
Input layout is produced by tool/compare_gallery.mjs. Never traverses build/source symlinks.
"""
import argparse
import base64
import csv
import hashlib
import json
import math
import re
import shutil
import zipfile
from collections import Counter
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

PROFILES = {"light": (680, 520), "dark": (680, 520), "light-393-1x": (393, 520), "dark-393-1x": (393, 520)}
PIN = "54339a38f2c8df4fd52243ece1e813cc4eeeaa86"
PHASE = re.compile(r"[a-z0-9-]+$")
TITLES = {"check": "01 Choice and range", "actions": "02 Actions and buttons", "groups":"03 Button groups", "badges":"04 Badges", "surface":"05 Cards and accordions", "dialogs":"06 Dialogs and popovers", "menu":"07 Menus and select", "fields":"08 Fields and navigation", "gestures":"09 Slide and sweep", "notice":"10 Notifications"}
def group(s):
    s=s.removeprefix("glass-")
    if s.startswith(("checkbox","range-slider","switch")): return "check"
    if s.startswith("button-group"): return "groups"
    if s.startswith(("button","action-button")): return "actions"
    if s.startswith("badge"): return "badges"
    if s.startswith(("card","accordion")): return "surface"
    if s.startswith(("dialog","popover")): return "dialogs"
    if s.startswith(("dropdown","menu","select")): return "menu"
    if s.startswith(("input","date-reel","search","tabs")): return "fields"
    if s.startswith(("slide","sweep")): return "gestures"
    if s.startswith("toast"): return "notice"
    raise ValueError(s)
def font(size,bold=False):
    opts=("/System/Library/Fonts/Supplemental/Arial Bold.ttf" if bold else "/System/Library/Fonts/Supplemental/Arial.ttf","/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")
    for x in opts:
        if Path(x).is_file(): return ImageFont.truetype(x,size)
    return ImageFont.load_default(size=size)
def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def pair_roi(images):
    boxes=[]
    w,h=images[0].size
    for im in images:
        bg=Image.new("RGB",im.size,im.getpixel((0,0)))
        # One shared box, computed symmetrically from all captures. Never align controls.
        d=ImageChops.difference(im,bg)
        grids=[c.point(lambda t: 255 if t>25 else 0) for c in d.split()]
        b=ImageChops.lighter(ImageChops.lighter(*grids[:2]),grids[2]).getbbox()
        if b: boxes.append(b)
    if not boxes: return (0,0,w,h)
    l,t,r,b=min(q[0] for q in boxes),min(q[1] for q in boxes),max(q[2] for q in boxes),max(q[3] for q in boxes)
    return max(0,l-22),max(0,t-18),min(w,r+22),min(h,b+18)
def atlas(dst,slug,ids,rows,p1,p2,title,phase,partial):
    tilew,tileh=258,142; width,height=1060,155+len(ids)*179+39
    im=Image.new("RGB",(width,height),"#f3f5f6"); d=ImageDraw.Draw(im)
    d.rectangle((0,0,width,7),fill="#0d797a");d.text((18,22),"LIQUID UI  /  VISUAL AUDIT",font=font(14,True),fill="#087071")
    d.text((18,47),title,font=font(27,True),fill="#182430")
    d.text((18,85),f"{PROFILES[p1][0]} × 520 · DPR 1 · {phase} · shared crop per row · full viewport PNGs in HTML",font=font(15),fill="#3d5364")
    for i,t in enumerate(("01   Light · React source","02   Light · Flutter","03   Dark · React source","04   Dark · Flutter")):
        d.text((18+i*260,119),t,font=font(16,True),fill="#25394b")
    for n,(s,ph) in enumerate(ids):
        y=149+n*179; d.text((18,y),s+("   /   "+ph if ph!="rest" else ""),font=font(15,True),fill="#17384b")
        paths=[rows.get((s,p,ph)) for p in (p1,p2)]
        pics=[Image.open(dst/row[k]).convert("RGB") if row and row.get("status")=="captured" else None for row in paths for k in ("r","f")]
        good=[pic for pic in pics if pic]
        roi=pair_roi(good) if good else None
        for i,pic in enumerate(pics):
            x=10+i*260; top=y+27
            d.rounded_rectangle((x,top,x+tilew,top+tileh),radius=6,fill="#ffffff",outline="#d3dbe0")
            if not pic: d.text((x+12,top+57),"Not captured",font=font(14),fill="#875e32"); continue
            crop=pic.crop(roi)
            w,h=crop.size; fac=min((tilew-4)/w,(tileh-4)/h,1.6); size=(max(1,int(w*fac)),max(1,int(h*fac)))
            crop=crop.resize(size,Image.Resampling.LANCZOS)
            im.paste(crop,(x+(tilew-size[0])//2,top+(tileh-size[1])//2))
    d.text((18,height-27),"Actual browser captures; matching canvases do not establish device, interaction or optical parity.",font=font(13),fill="#48616e")
    path=dst/"sheets"/(slug+".png"); im.save(path,optimize=True); return path
def main():
    ap=argparse.ArgumentParser(description=__doc__); ap.add_argument("capture",type=Path); ap.add_argument("bundle",type=Path); ap.add_argument("--final",action="store_true"); ap.add_argument("--reviews",type=Path); ap.add_argument("--followup",type=Path,help="Separate follow-up capture root; never replaces a baseline pair.")
    a=ap.parse_args(); src=a.capture; dst=a.bundle;dst.mkdir(parents=True,exist_ok=True);(dst/"sheets").mkdir(exist_ok=True);(dst/"captures").mkdir(exist_ok=True)
    ids=json.loads((src/"names.json").read_text()); ordered=sorted(ids,key=len,reverse=True); assert len(set(ids))==len(ids) and all(PHASE.fullmatch(s) for s in ids)
    reviews=json.loads(a.reviews.read_text()) if a.reviews else {}
    rows={}; metas={}; builds=set(); hashes={}; sheets=[]
    for p,dim in PROFILES.items():
        source=src/p; directory=dst/"captures"/p; directory.mkdir(exist_ok=True)
        meta_path=source/"capture.json"; meta=json.loads(meta_path.read_text()) if meta_path.is_file() else {}
        if meta:
            assert meta["pin"]==PIN and (meta["viewport"]["width"],meta["viewport"]["height"])==dim and meta["dpr"]==1 and meta["theme"]==p.split("-")[0], (p,meta_path)
            builds.add(meta["flutterMainSha256"]);metas[p]={k:meta[k] for k in ("pin","viewport","dpr","theme","warmupMs","clockStepMs","flutterMainSha256","sourceIndexSha256","driverSha256","motionDriverSha256")}
        stems={s for s in ids}
        if source.is_dir(): stems|={x.name[:-6] for x in source.glob("*.png") if x.name.endswith(("-r.png","-f.png"))}
        for st in sorted(stems):
            s=next((s for s in ordered if st==s or st.startswith(s+"-")),None)
            if not s: continue
            ph=st[len(s)+1:] or "rest"; assert PHASE.fullmatch(ph)
            pair=[source/(st+"-"+k+".png") for k in ("r","f")];row={"demo":s,"family":TITLES[group(s)],"profile":p,"phase":ph,"status":"not captured"}
            if meta and all(x.exists() for x in pair):
                try:
                    imgs=[Image.open(q) for q in pair]
                    assert all(im.size==dim for im in imgs)
                    for im in imgs: im.load()
                except (OSError,AssertionError):
                    row["status"]="invalid raster";rows[s,p,ph]=row;continue
                row["status"]="captured"
                for k,x in zip(("r","f"),pair):
                    out=directory/x.name
                    if not out.exists() or digest(out)!=digest(x): shutil.copyfile(x,out)
                    name=out.relative_to(dst).as_posix(); row[k]=name;hashes[name]=digest(out)
            elif any(x.exists() for x in pair): row["status"]="incomplete pair"
            rows[s,p,ph]=row
    if len(builds)>1: raise ValueError("Mixed Flutter binaries across profiles")
    followup_metas = {}
    if a.followup:
        for p,dim in PROFILES.items():
            parent = a.followup/p
            manifest = parent/"capture.json"
            if not manifest.exists(): continue
            meta = json.loads(manifest.read_text())
            assert meta["pin"] == PIN and meta["dpr"] == 1 and meta["theme"] == p.split("-")[0]
            assert (meta["viewport"]["width"],meta["viewport"]["height"]) == dim
            assert meta["flutterMainSha256"] not in builds
            followup_metas[p] = {k:meta[k] for k in ("pin","viewport","dpr","theme","flutterMainSha256","sourceIndexSha256","driverSha256")}
            if p in metas: assert meta["sourceIndexSha256"] == metas[p]["sourceIndexSha256"]
            for s in ids:
                raster = [parent/(s+"-"+k+".png") for k in "rf"]
                if not all(x.is_file() for x in raster): continue
                out = dst/"followup"/p; out.mkdir(exist_ok=True,parents=True)
                row=dict(demo=s,family=TITLES[group(s)],profile=p,phase="follow-up-rest",status="captured")
                for k,x in zip("rf", raster):
                    with Image.open(x) as image:
                        image.load()
                        if image.size != dim: raise ValueError("Unmatched follow-up viewport")
                    name=(out/x.name).relative_to(dst).as_posix()
                    shutil.copyfile(x,dst/name); row[k]=name; hashes[name]=digest(dst/name)
                rows[s,p,row["phase"]] = row
        assert len({m["flutterMainSha256"] for m in followup_metas.values()}) <= 1
    for g,title in TITLES.items():
        these=[s for s in ids if group(s)==g]
        for suffix,p1,p2 in (("wide","light","dark"),("narrow","light-393-1x","dark-393-1x")):
            for i in range(0,len(these),5):
                sel=[(s,"rest") for s in these[i:i+5]]
                if not a.final and not all(rows[s,p,ph]["status"]=="captured" for s,ph in sel for p in (p1,p2)): continue
                name=f"{g}-{suffix}-{i//5+1}";sheets.append(atlas(dst,name,sel,rows,p1,p2,f"{title}  /  {i//5+1}","rest",not a.final).relative_to(dst).as_posix())
    for s in ids:
        phases=sorted({ph for ss,p,ph in rows if ss==s and ph not in ("rest","follow-up-rest") and p in ("light","dark")},key=lambda x:(0,int(x)) if x.isdigit() else (1,x))
        if not phases: continue
        for i in range(0,len(phases),5):
            sel=[(s,ph) for ph in phases[i:i+5]]
            if not all(rows.get((s,p,ph),{}).get("status")=="captured" for s,ph in sel for p in ("light","dark")): continue
            name=f"state-{s}-{i//5+1}";sheets.append(atlas(dst,name,sel,rows,"light","dark",s,"interaction state",not a.final).relative_to(dst).as_posix())
    if followup_metas:
        for suffix,p1,p2 in (("wide","light","dark"),("narrow","light-393-1x","dark-393-1x")):
            sel=[(s,"follow-up-rest") for s in ids if all(rows.get((s,p,"follow-up-rest"),{}).get("status")=="captured" for p in (p1,p2))]
            for i in range(0,len(sel),5):
                path=atlas(dst, f"followup-{suffix}-{i//5+1}", sel[i:i+5], rows,p1,p2,"Follow-up fixes / separate build", "follow-up rest",False)
                sheets.append(path.relative_to(dst).as_posix())
    data={"pin":PIN,"demos":ids,"profiles":list(PROFILES),"metadata":metas,"followupMetadata":followup_metas,"rows":list(rows.values()),"sheets":sheets,"reviews":reviews}
    # Include verified coordinate-level diagnostics when the independent job has completed.
    auxiliary = set()
    metrics_path = src / "stage-metrics.json"
    if metrics_path.is_file():
        metric = json.loads(metrics_path.read_text())
        if metric["pin"] != PIN or metric["flutterMainSha256"] not in builds:
            raise ValueError("Metrics from a different capture build")
        target = dst / "stage-metrics.json"
        shutil.copyfile(metrics_path,target)
        data["stageMetrics"]="stage-metrics.json"; auxiliary.add("stage-metrics.json")
    # Extra reviewed captures are kept out of the baseline pair counts. Only
    # explicit, plain filenames in this dedicated directory are accepted.
    addenda=src/"appendix"/"index.json"
    if addenda.is_file():
        data["appendix"]=[]
        for item in json.loads(addenda.read_text()):
            name=item["file"]
            if Path(name).name!=name or Path(name).suffix.lower() not in (".zip",".png"): raise ValueError(name)
            source=addenda.parent/name
            if not source.is_file() or source.is_symlink(): raise ValueError(name)
            target=dst/"appendix"/name;target.parent.mkdir(exist_ok=True);shutil.copyfile(source,target)
            k=target.relative_to(dst).as_posix();auxiliary.add(k)
            data["appendix"].append({"file":k,"label":item["label"],"scope":item["scope"]})
    (dst/"manifest.json").write_text(json.dumps(data,indent=2)+"\n"); render_html(dst,data)
    with (dst/"coverage.csv").open("w",newline="") as f:
        writer=csv.DictWriter(f,fieldnames=["demo","family","profile","phase","status","r","f"]);writer.writeheader();writer.writerows(rows.values())
    static=sum(r["status"]=="captured" and r["phase"]=="rest" for r in rows.values()); extra=sum(r["phase"]=="follow-up-rest" for r in rows.values()); print(f"{static}/{len(ids)*4} static pairs; {len(hashes)//2-static-extra} interaction pairs; {extra} independent follow-ups; {len(sheets)} sheets",flush=True)
    if a.final:
        # Source review sheets are contact overviews, not replacements for the native PNGs.
        overview = [k for k in sheets if "-wide-" in k and not k.startswith(("sheets/state","sheets/followup"))]
        if overview:
            images = [Image.open(dst/k).convert("RGB") for k in overview]
            pdf = dst/"Desktop-contact-sheets.pdf"
            pages = []
            for im in images:
                page = Image.new("RGB", (1240, 1754), "white")
                im.thumbnail((1180, 1630), Image.Resampling.LANCZOS)
                page.paste(im, ((1240-im.width)//2, 45))
                pages.append(page)
            pages[0].save(pdf,save_all=True,append_images=pages[1:],resolution=150,quality=92)
        allowed = set(hashes) | set(sheets) | auxiliary | {"manifest.json","coverage.csv","index.html"}
        if overview: allowed.add("Desktop-contact-sheets.pdf")
        assert all((dst/k).is_file() and not (dst/k).is_symlink() for k in allowed)
        (dst/"SHA256SUMS.txt").write_text("".join(f"{digest(dst/k)}  {k}\n" for k in sorted(allowed)))
        allowed.add("SHA256SUMS.txt")
        template=(dst/"index.html").read_text()
        mime={".zip":"application/zip",".png":"image/png",".json":"application/json",".csv":"text/csv",".txt":"text/plain",".pdf":"application/pdf"}
        assets={k:[mime[(dst/k).suffix],base64.b64encode((dst/k).read_bytes()).decode()] for k in sorted(allowed) if k!="index.html" and (dst/k).suffix!=".pdf"}
        insert='<script type="application/json" id="inlineAssets">'+json.dumps(assets,separators=(",",":"))+'</script>'
        standalone=dst.with_suffix(".html")
        standalone.write_text(template.replace('<script type="application/json" id="facts">',insert+'<script type="application/json" id="facts">'))
        output=dst.with_suffix(".zip")
        with zipfile.ZipFile(output,"w",zipfile.ZIP_DEFLATED,compresslevel=5) as z:
            for k in sorted(allowed): z.write(dst/k,k)
        with zipfile.ZipFile(output) as z: assert z.testzip() is None
        print(f"{output} ({output.stat().st_size:,} bytes)",flush=True)

def render_html(dst,data):
    template=(Path(__file__).parent/"gallery_evidence.html").read_text()
    (dst/"index.html").write_text(template.replace("__DATA__",json.dumps(data,separators=(",",":")).replace("<","\\u003c")))

if __name__=="__main__": main()
