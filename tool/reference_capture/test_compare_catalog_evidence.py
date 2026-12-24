"""Lightweight gate tests only; fixtures are NOT catalog evidence."""
import copy
import hashlib
import json
import struct
import zlib
import tempfile
import unittest
from pathlib import Path

from compare_catalog_evidence import compare, compare_motion, motion_bracket, png, safe_file, stage_geometry, stage_bracket, pinned_pages, scoped_pass, select_attempt, PIN


KEY = ("desktop", "light", "button", "glass-button-clear")
MAPPING = dict(reference="src/docs/demos/glass-button-clear.tsx",
               normalizedReferenceSha256="a"*64, flutter="lib/button.dart",
               flutterSha256="b"*64)


def frame(side):
    asset, sha = ((MAPPING["reference"], MAPPING["normalizedReferenceSha256"])
                  if side == "reference" else (MAPPING["flutter"], MAPPING["flutterSha256"]))
    observed = dict(rect=dict(x=20, y=100, w=300, h=200), theme="light",
                    visibleFraction=1, clipped=False, phase="idle", rendererReady=True,
                    renderer="fixture-renderer", stateKey="fixture-idle",
                    sourceFrameSha256="c"*64, witness={"actual": "fixture"})
    return dict(file=side+".png", phase="idle", dimensions=[1200,900],
                before={"t":100}, after={"t":110},
                stageEvidence=dict(scope="demo-stage", page=KEY[2], demo=KEY[3], asset=asset,
                                   assetSha256=sha, before=dict(observed,t=99), after=dict(observed,t=111)))


def paired():
    provenance = dict(gpuRenderer="fixture", browser="fixture-browser")
    reference = dict(frames=[frame("reference")], renderer=provenance)
    flutter = dict(frame=frame("flutter"), source=dict(status="passed", mainVerified=True,
                   renderer=provenance, errors=[], blockedExternal=[]),
                   scopedStepStatus="passed", assetVerified=True)
    return reference, flutter


def synthetic_motion(root, *, source_variant=False, second_renderer=None, idle_grid=None):
    """Synthetic schema/custody fixture only; generated pixels are NOT render evidence."""
    reference, flutter = paired()
    reference.update(selectedAttempt={"valid": True})
    reference["renderer"]["mode"] = "fixture-browser-mode"
    state = {"progress": 0.5, "pointerHeld": True}
    contract = dict(pin=PIN, page=KEY[2], demo=KEY[3],
                    referenceAssetSha256=MAPPING["normalizedReferenceSha256"],
                    flutterAssetSha256=MAPPING["flutterSha256"],
                    phases=[dict(id="fixture-half", stateKey="fixture-half-held", observedState=state,
                                 witnesses={"reference":{"dom":"fixture-half"},
                                            "flutter":{"ax":"fixture-half"}})])
    def write(path, data):
        path.write_bytes(data)
        return dict(file=path.name, sha256=hashlib.sha256(data).hexdigest())
    def js(path, data):
        return write(path, json.dumps(data, sort_keys=True).encode())
    def raster(w,h,rgba):
        def chunk(kind,data):
            return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data))
        return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",w,h,8,6,0,0,0))+
                chunk(b"IDAT",zlib.compress((b"\0"+bytes(rgba)*w)*h))+chunk(b"IEND",b""))
    for side, record in (("reference",reference), ("flutter",flutter)):
        folder = root/side
        folder.mkdir()
        idle = reference["frames"][0] if side=="reference" else flutter["frame"]
        idle_name = "idle" if side=="reference" else "desktop-variant-button-glass-button-clear"
        idle.update(write(folder/(idle_name+".png"),raster(1200,900,(0,0,0,128 if idle_grid and side=="reference" else 255))))
        idle["file"]=str(folder/(idle_name+".png"))
        if idle_grid:
            x,y=idle_grid[side]
            for bound in ("before","after"):
                idle["stageEvidence"][bound]["rect"].update(x=x,y=y)
        f = frame(side)
        name = ("ref-phase" if side == "reference" else
                "desktop-variant-button-glass-button-clear-interaction-00-press")
        f.update(write(folder/(name+".png"), raster(1200,900,(255,0,0,128 if side=="reference" else 255))))
        f["file"] = str(folder/(name+".png"))
        f.update(phase="same-display-name", name=name)
        src = write(folder/"source.png", raster(2,2,(1 if source_variant and side=="flutter" else 0,0,0,255)))
        src["dimensions"] = [2,2]
        offset = 0 if side=="reference" else 900
        for bound in ("before","after"):
            obs = f["stageEvidence"][bound]
            obs.update(phase="fixture-half",stateKey="fixture-half-held", observedState=state,
                       sourceFrameSha256=src["sha256"], t=obs["t"]+offset,
                       witness=contract["phases"][0]["witnesses"][side])
            if side=="flutter" and second_renderer:
                obs["renderer"] = second_renderer
            f[bound]["t"] += offset
        a,b = [f["stageEvidence"][bound] for bound in ("before","after")]
        con = js(folder/"contract.json",contract)
        trace = dict(scope="demo-stage",page=KEY[2],demo=KEY[3],
                     asset=f["stageEvidence"]["asset"], assetSha256=f["stageEvidence"]["assetSha256"],
                     captureKind="compositor",clock="page-monotonic-ms",overflow=False,
                     samples=[a,b],frames=[dict(id="frame-1",t=105+offset,
                        sha256=f["sha256"],dimensions=f["dimensions"],contractSha256=con["sha256"],
                        **{k:a[k] for k in ("phase","stateKey","observedState","witness","sourceFrameSha256","renderer","rect")})])
        f["motionEvidence"]=dict(contract=con,source=src,trace=js(folder/"trace.json",trace),frameId="frame-1")
        if side=="reference":
            record["frames"].append(f)
            report = dict(browserMode="fixture-browser-mode", gpuRenderer="fixture",
                          browser={"Browser":"fixture-browser"},
                          captures=[dict(shot,file=Path(shot["file"]).name,viewport=KEY[0],theme=KEY[1],page=KEY[2],demo=KEY[3]) for shot in (idle,f)])
            identity=js(folder/"manifest.json",report)
            record.update(manifest=str(folder/"manifest.json"),manifestSha256=identity["sha256"])
        else:
            record["additionalFrames"]=[f]
            report=dict(browserMode="fixture-browser-mode", gpuRenderer="fixture",
                        browserVersion={"Browser":"fixture-browser"},catalogTheme=KEY[1],screenshots={name:f,idle_name:idle})
            identity=js(folder/"report.json",report)
            record["source"].update(report=str(folder/"report.json"),reportSha256=identity["sha256"])
    return reference,flutter


class EvidenceGates(unittest.TestCase):
    def test_motion_fixture_matches_only_explicit_contract_and_adjacent_trace(self):
        with tempfile.TemporaryDirectory() as td:
            r,f=synthetic_motion(Path(td))
            phase=compare_motion(KEY,r,f,MAPPING)
            self.assertEqual(len(phase["matches"]),1)
            self.assertEqual(phase["unmatched"],[])
            pair=phase["matches"][0]
            self.assertEqual(pair["referenceBracket"]["frameTime"],105)
            self.assertEqual(pair["flutterBracket"]["frameTime"],1005)
            # Equal display names and clocks cannot substitute for evidence.
            del f["additionalFrames"][0]["motionEvidence"]
            phase=compare_motion(KEY,r,f,MAPPING)
            self.assertFalse(phase["matches"])
            self.assertEqual(len(phase["unmatched"]),2)

    def test_motion_mismatched_source_and_renderer_never_match(self):
        for options,field in (({"source_variant":True},"sourceFrameSha256"),
                              ({"second_renderer":"other"},"renderer")):
            with self.subTest(field=field), tempfile.TemporaryDirectory() as td:
                r,f=synthetic_motion(Path(td),**options)
                result=compare_motion(KEY,r,f,MAPPING)
                self.assertFalse(result["matches"])
                self.assertTrue(all(any(field in x for x in u["reasons"]) for u in result["unmatched"]))

    def test_motion_rejects_ambiguous_and_tampered_trace(self):
        with tempfile.TemporaryDirectory() as td:
            r,f=synthetic_motion(Path(td))
            f["additionalFrames"].append(copy.deepcopy(f["additionalFrames"][0]))
            result=compare_motion(KEY,r,f,MAPPING)
            self.assertFalse(result["matches"])
            self.assertEqual(len(result["unmatched"]),3)
            self.assertTrue(all("ambiguous" in u["reasons"][0] for u in result["unmatched"]))
            f["additionalFrames"].pop()
            (Path(td)/"flutter"/"trace.json").write_text("{}")
            result=compare_motion(KEY,r,f,MAPPING)
            self.assertFalse(result["matches"])
            self.assertTrue(any("trace bytes changed" in reason for u in result["unmatched"] for reason in u["reasons"]))

    def test_motion_rejects_hash_consistent_but_wrong_trace_state_and_clock(self):
        for change, reason in (
                ("timestamp","timestamp outside"),
                ("adjacent","not actual adjacent"),
                ("typed-state","per-frame source/state"),
                ("frame-sha","frame digest/dimensions")):
            with self.subTest(change=change), tempfile.TemporaryDirectory() as td:
                _,f=synthetic_motion(Path(td))
                frame=f["additionalFrames"][0]
                path=Path(td)/"flutter"/"trace.json"
                trace=json.loads(path.read_bytes())
                if change=="timestamp":
                    trace["frames"][0]["t"]=1012
                elif change=="adjacent":
                    trace["samples"].insert(1,dict(trace["samples"][0],t=1001))
                elif change=="typed-state":
                    trace["frames"][0]["observedState"]["pointerHeld"]=1
                else:
                    trace["frames"][0]["sha256"]="f"*64
                raw=json.dumps(trace).encode()
                path.write_bytes(raw)
                frame["motionEvidence"]["trace"]["sha256"]=hashlib.sha256(raw).hexdigest()
                result,error=motion_bracket(frame,KEY,MAPPING,"flutter")
                self.assertIsNone(result)
                self.assertIn(reason,error)

    def test_motion_missing_and_unselected_attempts_are_retained(self):
        r,f=paired()
        r["frames"].append(dict(file="held.png",phase="press",sha256="d"*64))
        r["interaction"]={"steps":[{"label":"release","status":"blocked"}]}
        f["additionalFrames"]=[dict(file="blocked.png",name="x-interaction-blocked",sha256="e"*64)]
        historical=copy.deepcopy(r)
        result=compare_motion(KEY,None,f,MAPPING,[historical])
        self.assertFalse(result["matches"])
        self.assertEqual(len(result["unmatched"]),3)
        self.assertTrue(any("nonselected" in u["reasons"][0] for u in result["unmatched"]))
        self.assertTrue(any(u["frame"] is None and u["reportedPhase"]=="release" for u in result["unmatched"]))

    def test_recipe_evolution_does_not_change_placement_identity(self):
        a = {"pages":[dict(slug="button", title="Button", group="components", route="/docs/button",
                           variants=[dict(id=KEY[3], index=0, kind="hero", publicVisible=True,
                                          sourceSha256="a"*64, interactionRecipe=["press"])])]}
        b = copy.deepcopy(a)
        b["pages"][0]["variants"][0]["interactionRecipe"] = ["hold"]
        self.assertEqual(pinned_pages(a), pinned_pages(b))
        b["pages"][0]["variants"][0]["publicVisible"] = False
        self.assertNotEqual(pinned_pages(a), pinned_pages(b))

    def test_tab_and_dom_metadata_do_not_create_stage(self):
        reference, flutter = paired()
        for f in (reference["frames"][0], flutter["frame"]):
            del f["stageEvidence"]
        flutter["preview"] = {"tab": {"left":20,"top":100,"width":300,"height":200}}
        reference["frames"][0]["dom"] = {"rect":dict(x=20,y=100,w=300,h=200)}
        row = compare(KEY, reference, flutter, MAPPING)
        self.assertEqual(row["scope"], "exact-placement-review")
        self.assertNotIn("stagePixelEvidence", row)

    def test_complete_contract_is_only_candidate_not_parity(self):
        reference, flutter = paired()
        row = compare(KEY, reference, flutter, MAPPING)
        self.assertEqual(row["scope"], "stage-pixel-scope-candidate")
        self.assertEqual(row["stageGeometry"]["sizeDeltaCss"], [0,0])
        self.assertNotIn("similarity", row)

    def test_phase_source_and_renderer_mismatch_blocks_candidate(self):
        for field, changed in [("stateKey","other"), ("sourceFrameSha256","d"*64),
                               ("renderer","fallback"), ("phase","success"), ("rendererReady",False)]:
            with self.subTest(field=field):
                reference, flutter = paired()
                for phase in ("before", "after"):
                    flutter["frame"]["stageEvidence"][phase][field] = changed
                self.assertEqual(compare(KEY,reference,flutter,MAPPING)["scope"], "exact-placement-review")

    def test_geometry_rejects_wrong_placement_time_clip_or_fractional_crop(self):
        for change in ("placement", "time", "clip", "shift", "fractional"):
            with self.subTest(change=change):
                f = frame("flutter")
                e = f["stageEvidence"]
                if change == "placement": e["page"] = "dropdown-menu"
                elif change == "time": e["before"]["t"] = 105
                elif change == "clip": e["after"]["clipped"] = True
                elif change == "shift": e["after"]["rect"] = dict(x=21,y=100,w=300,h=200)
                else:
                    for x in ("before", "after"):
                        e[x]["rect"] = dict(x=20.5,y=100,w=300,h=200)
                self.assertIsNone(stage_bracket(f,KEY,MAPPING["flutter"],MAPPING["flutterSha256"]))
                if change == "fractional":
                    self.assertIsNone(stage_geometry(f,KEY,MAPPING["flutter"],MAPPING["flutterSha256"])["pixelRect"])

    def test_failed_run_and_mobile_configuration_not_comparable(self):
        reference, flutter = paired()
        flutter["source"]["status"] = "failed"
        self.assertEqual(compare(KEY,reference,flutter,MAPPING)["scope"], "exact-placement-review")
        reference, flutter = paired()
        self.assertEqual(compare(("mobile",*KEY[1:]),reference,flutter,MAPPING)["scope"], "exact-placement-review")

    def test_partial_scoped_recovery_preserves_failures(self):
        _, old = paired()
        old['source'].update(status='partial', completedUtc='observed')
        old['scopedStepStatus'] = 'failed'
        _, new = paired()
        new['source'].update(status='partial', completedUtc='observed')
        self.assertFalse(scoped_pass(old))
        self.assertTrue(scoped_pass(new))
        records = {}
        select_attempt(records, KEY, old, False)
        with self.assertRaises(ValueError):
            select_attempt(records, KEY, new, False)
        select_attempt(records, KEY, new, True)
        self.assertIs(records[KEY], new)
        self.assertEqual([a['scopedStepStatus'] for a in new['attempts']], ['failed','passed'])
        _, later = paired()
        select_attempt(records, KEY, later, True)
        self.assertIs(records[KEY], new)
        self.assertEqual(len(new['attempts']), 3)
        new['source']['cleanupFailure'] = 'owned browser did not exit'
        self.assertFalse(scoped_pass(new))

    def test_mobile_config_requires_observed_metrics(self):
        reference, flutter = paired()
        config = dict(name="mobile", width=393, height=852, dpr=2, mobile=True)
        reference["viewportConfig"] = dict(config)
        flutter["viewportConfig"] = dict(config)
        flutter["viewportMetrics"] = dict(width=393, height=852, dpr=2, maxTouchPoints=1,
                                           visualViewport=dict(width=393,height=852,scale=1))
        reference["frames"][0]["before"]["viewport"] = dict(w=393,h=852,dpr=2)
        for f in (reference["frames"][0], flutter["frame"]):
            f["dimensions"] = [786,1704]
        mobile = ("mobile",*KEY[1:])
        row = compare(mobile,reference,flutter,MAPPING)
        self.assertEqual(row["scope"], "stage-pixel-scope-candidate")
        flutter["viewportMetrics"]["maxTouchPoints"] = 0
        self.assertEqual(compare(mobile,reference,flutter,MAPPING)["scope"], "exact-placement-review")

    def test_page_top_scope_and_missing(self):
        reference, flutter = paired()
        reference["frames"][0]["phase"] = "page-top"
        row = compare(KEY[:3], reference, flutter)
        self.assertEqual(row["scope"], "page-composition-review")
        self.assertNotIn("stagePixelEvidence", row)
        self.assertEqual(compare(KEY,None,flutter,MAPPING)["scope"], "unpaired")

    def test_paths_and_hash_custody(self):
        # Minimal header for the header/hash verifier; not a render fixture.
        raw = bytes.fromhex("89504e470d0a1a0a0000000d494844520000000100000001")
        with tempfile.TemporaryDirectory() as td:
            root=Path(td)
            p=root/"fixture.png"
            p.write_bytes(raw)
            sha=hashlib.sha256(raw).hexdigest()
            self.assertEqual(png(p,sha,(1,1)),len(raw))
            for path in ("../fixture.png", "C:/fixture.png", "foo\\bar.png"):
                with self.assertRaises(ValueError): safe_file(root,path)
            with self.assertRaises(ValueError): png(p,sha,(2,1))
            p.write_bytes(raw+b"changed")
            with self.assertRaises(ValueError): png(p,sha,(1,1))


if __name__ == "__main__":
    unittest.main()
