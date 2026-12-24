"""Read-only local phase evidence audit; never a cross-runtime match.

Retained CDP frames can have timestamps and digests without retained PNG
bytes. Actual adjacent DOM observations can establish a local state/geometry
bracket, not the optical input frame or executed renderer identity.
"""
import argparse
import hashlib
import json
import math
import struct
from collections import Counter
from pathlib import Path


def finite(x):
    return type(x) in (int, float) and math.isfinite(x)


def equal(a, b):
    return json.dumps(a, sort_keys=True, allow_nan=False) == json.dumps(
        b, sort_keys=True, allow_nan=False)


def stage_sample(sample, view):
    """Validate the independently acquired stage read, not stateStart.dom."""
    s = sample.get("stageObservation")
    interval = sample.get("observationInterval")
    if not isinstance(s, dict) or not isinstance(interval, dict):
        return None, "no actual per-sample stage observation and read interval"
    t = [interval.get("startT"), s.get("t"), interval.get("endT"), sample.get("t")]
    epoch = [interval.get("epochStart"), interval.get("epochEnd"), sample.get("epoch")]
    if not (all(finite(x) for x in t+epoch) and t[0] <= t[1] <= t[2] == t[3]
            and epoch[0] <= epoch[1] == epoch[2]
            and abs((epoch[1]-epoch[0])-(t[2]-t[0])) < .01):
        return None, "invalid stage observation clock/read interval"
    if (s.get("stage") is not True or s.get("count") != 1 or s.get("previewActive") is not True
            or s.get("theme") != sample.get("theme")):
        return None, "stage not uniquely mounted/active in observed theme"
    r = s.get("rect")
    clip = s.get("clip")
    if not isinstance(r, dict) or not isinstance(clip, dict):
        return None, "missing actual stage/clip rectangle"
    vals = [r.get(k) for k in ("x","y","w","h")]
    clips = [clip.get(k) for k in ("left","top","right","bottom")]
    if not all(finite(x) for x in vals+clips):
        return None, "invalid stage/clip rectangle"
    x,y,w,h = vals
    l,t0,right,bottom = clips
    if (w <= 0 or h <= 0 or not (0 <= x <= x+w <= view["width"] and
            0 <= y <= y+h <= view["height"]) or not
            (l <= x and t0 <= y and right >= x+w and bottom >= y+h) or
            not finite(s.get("visibleFraction")) or s["visibleFraction"] != 1):
        return None, "stage is clipped or not fully visible"
    pixels = [n*view["dpr"] for n in vals]
    if not all(float(n).is_integer() for n in pixels):
        return None, "fractional physical stage bounds; no exact crop"
    if not isinstance(s.get("controls"), list) or not isinstance(s.get("text"), str):
        return None, "missing actual stage control/text observation"
    markers = s.get("engineMarkers")
    if not isinstance(markers, dict) or not all(k in markers for k in ("hosts","ready","canvases")):
        return None, "missing observed engine markers"
    return dict(pixelRect=list(map(int,pixels)), stage=s, interval=interval), None


def local_bracket(frame, samples, label, view, overflow=False):
    """Return local-only observations and reasons; never infer shared state."""
    gaps = []
    result = {"phase":label, "frameSha256":frame.get("sha256"),
              "dimensions":[frame.get("width"),frame.get("height")],
              "sessionId":frame.get("sessionId"), "gaps":gaps,
              "scope":"local-compositor-observation", "crossRuntimeMatch":False,
              "localStageBracketVerified":False}
    width,height = view["width"]*view["dpr"],view["height"]*view["dpr"]
    if result["dimensions"] != [width,height]:
        gaps.append("compositor dimensions differ from required physical viewport")
    if overflow:
        gaps.append("trace sample overflow")
    timestamp = (frame.get("metadata") or {}).get("timestamp")
    epoch = timestamp*1000 if finite(timestamp) else None
    result["frameEpoch"] = epoch
    times = [s.get("epoch") for s in samples]
    if epoch is None or not all(finite(x) for x in times) or any(
            a >= b for a,b in zip(times,times[1:])):
        gaps.append("invalid or ambiguous compositor/sample timestamp")
        return result
    i = next((i for i,t in enumerate(times) if t>epoch),0)
    if i<=0:
        gaps.append("no adjacent before/after sample")
        return result
    a,b = samples[i-1],samples[i]
    result["sampleEpochs"] = [a["epoch"],b["epoch"]]
    if (b["epoch"]-a["epoch"]>250 or
            not all((s.get("states") or {}).get(label) is True for s in (a,b))):
        gaps.append("phase state not true in both tight adjacent samples")
    if any(a.get(k)!=b.get(k) for k in ("url","scrollY","theme")):
        gaps.append("route, scroll or theme changed across phase bracket")
    for s in (a,b):
        v=s.get("viewport") or {}
        if (v.get("w"),v.get("h"),v.get("dpr")) != (view["width"],view["height"],view["dpr"]):
            gaps.append("sample viewport/DPR differs from capture profile")
            break
    ga,ea=stage_sample(a,view)
    gb,eb=stage_sample(b,view)
    if ea: gaps.append("before: "+ea)
    if eb: gaps.append("after: "+eb)
    if ga and gb:
        if ga["pixelRect"]!=gb["pixelRect"]:
            gaps.append("stage geometry changed across adjacent samples")
        if not ga["interval"]["epochEnd"] <= epoch < gb["interval"]["epochStart"]:
            gaps.append("frame timestamp overlaps observation read interval")
        result["stageBracket"]={"before":ga,"after":gb}
    result["localStageBracketVerified"] = not gaps
    return result


def trace_bytes(manifest_path, descriptor):
    name=descriptor["file"]
    if Path(name).name!=name or ":" in name or "\\" in name or not name.endswith("-transient-trace.json"):
        raise ValueError("unsafe trace filename")
    raw=(manifest_path.parent/name).read_bytes()
    if hashlib.sha256(raw).hexdigest()!=descriptor["sha256"]:
        raise ValueError("trace bytes differ from manifest digest")
    return json.loads(raw)


def verified_capture(path, shot):
    name=shot["file"]
    if Path(name).name!=name or ":" in name or "\\" in name:
        raise ValueError("unsafe capture filename")
    raw=(path.parent/name).read_bytes()
    return (hashlib.sha256(raw).hexdigest()==shot["sha256"] and
            len(raw)>=24 and raw[:8]==b"\x89PNG\r\n\x1a\n" and raw[12:16]==b"IHDR" and
            struct.unpack(">II",raw[16:24])==(shot["pixelWidth"],shot["pixelHeight"]))


def audit_reference(path, manifest):
    views={v["name"]:v for v in manifest["viewports"]}
    rows=[]
    for descriptor in manifest.get("transientTraces",[]):
        origin={"trace":descriptor["file"],"traceSha256":descriptor["sha256"],
                "page":descriptor["page"],"demo":descriptor["demo"],
                "viewport":descriptor["viewport"],"theme":descriptor["theme"]}
        trace=trace_bytes(path,descriptor)
        scope_keys=("viewport","theme","page","demo")
        view=views[descriptor["viewport"]]
        shots=[s for s in manifest["captures"] if s.get("screencast") and
               s["screencast"].get("trace")=={"file":descriptor["file"],"sha256":descriptor["sha256"]} and
               all(s.get(k)==descriptor[k] for k in scope_keys)]
        for frame in trace["frames"]:
            retained=[s for s in shots if s["sha256"]==frame.get("sha256") and
                      s["screencast"]["sessionId"]==frame.get("sessionId") and
                      equal(s["screencast"]["metadata"],frame["metadata"])]
            labels=list(trace["queries"])
            for label in labels:
                obs=local_bracket(frame,trace["trace"]["samples"],label,view,trace["trace"]["overflow"])
                selected=[s for s in retained if s["screencast"]["label"]==label]
                valid=False
                if len(selected)==1:
                    shot=selected[0]
                    samples=trace["trace"]["samples"]
                    i=next((i for i,s in enumerate(samples) if s["epoch"]>obs["frameEpoch"]),0) if obs["frameEpoch"] is not None else 0
                    valid=(i>0 and equal(shot["before"],samples[i-1]) and
                           equal(shot["after"],samples[i]) and
                           shot["screencast"].get("epoch")==obs["frameEpoch"] and
                           (shot["pixelWidth"],shot["pixelHeight"])==(frame["width"],frame["height"]) and
                           equal(shot["screencast"]["query"],trace["queries"][label]) and
                           verified_capture(path,shot))
                obs.update(origin, retainedPngVerified=valid,
                           retainedPng=selected[0]["file"] if len(selected)==1 else None,
                           runtimeRenderer={"browserMode":manifest.get("browserMode"),
                               "gpuRenderer":(manifest.get("gpu") or {}).get("auxAttributes",{}).get("glRenderer"),
                               "browser":(manifest.get("browser") or {}).get("Browser")},
                           limitations=["no observed optical source raster digest",
                               "no per-frame executed renderer identity; engine markers are not shader proof",
                               "no common audited cross-runtime phase/state contract"])
                if not valid: obs["gaps"].append("no uniquely retained, verified compositor PNG for this phase/frame")
                rows.append(obs)
        if trace.get("droppedFrames"):
            rows.append(dict(origin, scope="unretained-frame-count", count=trace["droppedFrames"],
                             gaps=["recorder dropped frames; no retained identities"],crossRuntimeMatch=False))
    return rows


def audit_flutter(report):
    rows=[]
    for name,shot in report.get("screenshots",{}).items():
        if "-interaction-" not in name:
            continue
        stage=shot.get("stageEvidence")
        rows.append(dict(name=name, sha256=shot.get("sha256"),
                         before=shot.get("before"),after=shot.get("after"),
                         stageEvidence=stage, crossRuntimeMatch=False,
                         motionEvidencePresent=isinstance(shot.get("motionEvidence"),dict),
                         runtimeRenderer={"browserMode":report.get("browserMode"),
                             "gpuRenderer":report.get("gpuRenderer") or
                             (report.get("gpu") or {}).get("auxAttributes",{}).get("glRenderer"),
                             "browser":(report.get("browserVersion") or {}).get("Browser")},
                         gaps=(["no per-frame stage observation"] if not stage else [])+
                             ["screenshot request bracket is not compositor timestamp/state custody",
                              "optical source raster and per-frame renderer identity not verified by this local audit"]))
    return rows


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--reference-manifest",type=Path,action="append",default=[])
    p.add_argument("--flutter-report",type=Path,action="append",default=[])
    p.add_argument("--out",type=Path)
    args=p.parse_args()
    reports=[]
    for side,paths in (("reference",args.reference_manifest),("flutter",args.flutter_report)):
        for path in paths:
            raw=path.read_bytes()
            report=json.loads(raw)
            rows=audit_reference(path,report) if side=="reference" else audit_flutter(report)
            reports.append(dict(side=side,report=str(path),sha256=hashlib.sha256(raw).hexdigest(),
                status=report.get("status"),rows=rows,
                summary=dict(observations=len(rows),localStageBrackets=sum(r.get("localStageBracketVerified",False) for r in rows),
                    retainedPngs=sum(r.get("retainedPngVerified",False) for r in rows),
                    crossRuntimeMatches=0,gaps=dict(Counter(g for r in rows for g in r["gaps"])))))
    result=dict(scope="local diagnostics only; no cross-runtime phase parity",reports=reports)
    if args.out:
        with args.out.open("x",encoding="utf-8") as f: json.dump(result,f,indent=2,allow_nan=False)
    print(json.dumps([{k:v for k,v in r.items() if k!="rows"} for r in reports],indent=2))


if __name__=="__main__":
    main()
