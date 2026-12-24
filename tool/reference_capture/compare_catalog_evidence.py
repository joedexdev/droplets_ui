"""Index actual reference/Flutter catalog evidence without inventing parity.

Standard library only. Revalidate the merge selection, manifest/PNG custody,
and exact pinned demo-to-Dart asset mapping. Never crop, resize, rank, or
infer a common optical input or animation phase from a filename.
"""
import argparse
import hashlib
import json
import math
import re
import struct
import subprocess
from collections import Counter
from pathlib import Path

from merge_docs_captures import merge
from verify_docs_capture import PIN
from transient_phase_audit import local_bracket

ROOT = Path(__file__).resolve().parents[2]
VIEWS = {"desktop": (1200, 900, 1), "mobile": (393, 852, 2)}
THEMES = ("light", "dark")
MODES = ("canonical", "expanded")
SHA = re.compile(r"[0-9a-f]{64}\Z")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def load(path):
    raw = path.read_bytes()
    # Older PowerShell redirected inventory output is UTF-16 with a BOM.
    # The digest always covers the retained original bytes.
    return json.loads(raw), digest(raw)


def safe_file(parent, name):
    require(isinstance(name, str) and name and "\\" not in name and
            not name.startswith("/") and ":" not in name and
            all(p not in ("", ".", "..") for p in name.split("/")),
            f"unsafe relative path: {name!r}")
    path = (parent / name).resolve()
    require(path.is_relative_to(parent.resolve()), f"path escaped evidence: {path}")
    return path


def png(path, claimed, dimensions):
    data = path.read_bytes()
    require(SHA.fullmatch(claimed or "") and digest(data) == claimed,
            f"PNG hash mismatch: {path}")
    require(len(data) >= 24 and data[:8] == b"\x89PNG\r\n\x1a\n" and
            data[12:16] == b"IHDR", f"invalid PNG header: {path}")
    require(struct.unpack(">II", data[16:24]) == dimensions,
            f"PNG dimensions mismatch: {path}")
    return len(data)


def inventory(path, upstream):
    data, sha = load(path)
    require(data["pin"] == PIN, "audit pin mismatch")
    require(subprocess.check_output(["git", "-C", str(upstream), "rev-parse", "HEAD"],
                                    text=True).strip() == PIN, "upstream HEAD mismatch")
    require(not subprocess.check_output(
        ["git", "-C", str(upstream), "status", "--porcelain", "--untracked-files=no"],
        text=True).strip(), "upstream tracked files differ from pin")
    mappings = {}
    for row in data["variants"]:
        ref = row["reference"]
        require(re.fullmatch(r"src/docs/demos/[a-z0-9-]+\.tsx", ref),
                f"unexpected reference path {ref}")
        demo = Path(ref).stem
        raw = safe_file(upstream, ref).read_bytes()
        require(digest(raw) == row["referenceSha256"], f"raw reference source hash {demo}")
        require(demo not in mappings and SHA.fullmatch(row["flutterSha256"]),
                f"duplicate/unhashed mapping {demo}")
        # JS runner normalizes committed TSX; audit hashes raw checkout bytes.
        mappings[demo] = dict(row, normalizedReferenceSha256=digest(
            raw.decode("utf-8").replace("\r\n", "\n").rstrip().encode("utf-8")))
    require(len(mappings) == 54 and len({r["flutter"] for r in mappings.values()}) == 54,
            "not 54 unique audited source mappings")
    pages = {p["slug"]: p["hero"] for p in data["pages"]}
    require(len(pages) == 25 and sum(x is not None for x in pages.values()) == 21,
            "not 25 pinned pages / 21 component pages")
    # Independently reconstruct the exact placement order and visibility
    # from the *pinned* page source, not from an input manifest's filenames.
    # This parser is deliberately narrow to this one immutable revision.
    def committed(name):
        return subprocess.check_output(["git", "-C", str(upstream), "show", PIN+":"+name])
    content = committed("src/docs/content.ts")
    doc = committed("src/site/doc-page.tsx")
    require(all(x in doc for x in (b"const EXAMPLES_HIDDEN = true", b"'slide-to-confirm': 'all'",
                                   b"button: ['glass-button-props']")), "pinned visibility rule mismatch")
    blocks = re.split(r"(?m)^    slug: '([^']+)',", content.decode("utf-8").split("export const PAGES:",1)[1]
                      .split("export const pageBySlug",1)[0])
    source_placements = {}
    for slug, block in zip(blocks[1::2], blocks[2::2]):
        hero = re.search(r"(?m)^    hero: '([^']+)',", block)
        items = [(hero.group(1), True)] if hero else []
        hidden = False
        for line in block.splitlines():
            heading = re.match(r"^      h\('([^']+)'", line)
            if heading:
                hidden = heading.group(1) == "Examples"
            if line.startswith("      { type: 'install',"):
                hidden = False
            demo = re.match(r"^      \{ type: 'demo', id: '([^']+)'", line)
            if demo:
                name = demo.group(1)
                items.append((name, not hidden or slug == "slide-to-confirm" or
                              (slug == "button" and name == "glass-button-props")))
        source_placements[slug] = items
    require(set(source_placements) == set(pages) and sum(map(len,source_placements.values())) == 55 and
            sum(visible for rows in source_placements.values() for _,visible in rows) == 36,
            "pinned source placement parser mismatch")
    return mappings, pages, sha, source_placements, (digest(content), digest(doc))


def pinned_pages(manifest):
    # Recipe metadata evolved during recovery; it is not placement identity.
    # Actual per-attempt recipes and phases stay in the source manifests.
    return [dict(**{k:p[k] for k in ('slug','title','group','route')},
                 variants=[{k:v[k] for k in ('id','index','kind','publicVisible','sourceSha256')}
                           for v in p['variants']]) for p in manifest['pages']]


def reference_indexes(paths, mappings, audit_pages, source_placements, source_digests):
    selected = {mode: {"routes": {}, "placements": {}} for mode in MODES}
    identities, sources, inventory_pages, manifests = {}, [], None, {}
    for path in paths:
        old, index_sha = load(path)
        runs = old["runs"]
        originals = [Path(r["manifest"]).resolve() for r in runs]
        require(len(originals) == len(set(originals)) and originals, "duplicate/empty reference runs")
        for original, run in zip(originals, runs):
            raw, sha = load(original)
            require(sha == run["sha256"], f"changed retained manifest: {original}")
            require(all(v["name"] in VIEWS and
                        (v["width"], v["height"], v["dpr"]) == VIEWS[v["name"]] and
                        v.get("mobile") == (v["name"] == "mobile") for v in raw["viewports"]),
                    f"reference device profile differs: {original}")
            manifests[str(original)] = (raw, sha)
            pages = pinned_pages(raw)
            require(inventory_pages is None or inventory_pages == pages, "reference inventory mismatch")
            inventory_pages = pages
        themes = sorted({r["key"][1] for r in old["routes"]})
        views = sorted({r["key"][0] for r in old["routes"]})
        require(themes and views and set(themes) <= set(THEMES) and set(views) <= set(VIEWS),
                "invalid merge scope")
        fresh = merge(originals, themes, views)
        for key in ("identity", "routes", "placements", "coverageComplete"):
            require(fresh[key] == old[key], f"stale or changed merge selection {path}: {key}")
        ident = fresh["identity"]
        require((ident["contentSha256"], ident["docPageSha256"]) == source_digests,
                f"reference documentation source digest differs from pin: {path}")
        mode = "expanded" if ident["expanded"] else "canonical"
        require(mode not in identities or identities[mode] == ident,
                f"mixed {mode} reference builds/asset identity")
        identities[mode] = ident
        sources.append(dict(index=str(path), sha256=index_sha, mode=mode, identity=ident,
                            runs=runs, coverageComplete=fresh["coverageComplete"]))
        for scope in ("routes", "placements"):
            for row in fresh[scope]:
                key = tuple(row["key"])
                require(key not in selected[mode][scope],
                        f"overlapping {mode} {scope} index {key}; merge first")
                selected[mode][scope][key] = row
    require(inventory_pages is not None, "at least one reference merge index required")
    require({p["slug"]: next((v["id"] for v in p["variants"] if v["kind"] == "hero"), None)
             for p in inventory_pages} == audit_pages, "pinned page/hero mapping differs")
    placements = [(p["slug"], v["id"]) for p in inventory_pages for v in p["variants"]]
    require(len(placements) == len(set(placements)) == 55 and
            set(d for _, d in placements) == set(mappings), "placement inventory mismatch")
    require(sum(v["publicVisible"] for p in inventory_pages for v in p["variants"]) == 36,
            "canonical visibility mismatch")
    for p in inventory_pages:
        require([(v["id"],v["publicVisible"]) for v in p["variants"]] == source_placements[p["slug"]],
                f"reference page placement differs from pinned source: {p['slug']}")
        for v in p["variants"]:
            require(v["sourceSha256"] == mappings[v["id"]]["normalizedReferenceSha256"],
                    f"normalized pinned code hash differs: {v['id']}")
    return selected, manifests, inventory_pages, sources


def renderer(m, flutter=False):
    gpu = (m.get("gpu") or {}).get("auxAttributes", {})
    return dict(mode=m.get("browserMode"), gpuRenderer=m.get("gpuRenderer") or gpu.get("glRenderer"),
                browser=(m.get("browserVersion" if flutter else "browser") or {}).get("Browser"),
                assetMode="release-bundled; external blocked" if flutter else m.get("assetMode"))


def reference_record(entry, manifests, key, route=False):
    if not entry or not entry["selected"]:
        return None
    attempt = entry["selected"]
    m, sha = manifests[attempt["manifest"]]
    base = Path(attempt["manifest"]).parent
    record = next(r for r in m["routes"] if (r["viewport"], r["theme"], r["page"]) == key[:3])
    shots = [s for s in m["captures"] if (s["viewport"], s["theme"], s["page"]) == key[:3]]
    if route:
        shots = [s for s in shots if not s.get("demo")]
        variant = None
    else:
        variant = next(v for v in record["variants"] if v["id"] == key[3])
        shots = [s for s in shots if s.get("demo") == key[3]]
    frames = []
    for s in shots:
        record_frame = dict(file=str(safe_file(base, s["file"])), sha256=s["sha256"],
                           phase=s["phase"], dimensions=[s["pixelWidth"], s["pixelHeight"]],
                           before=s["before"], after=s["after"], dom=s.get("dom"),
                           stageVisibleFraction=s.get("stageVisibleFraction"),
                           stageEvidence=s.get("stageEvidence"),
                           motionEvidence=s.get("motionEvidence"),
                           screencast=s.get("screencast"), engineObservation=s.get("engineObservation"))
        if s.get("screencast"):
            cast = s["screencast"]
            view = next(v for v in m["viewports"] if v["name"] == key[0])
            # merge()/verify() has already checked the trace digest and
            # actual adjacency of these samples, including the PNG hash.
            # Local geometry/state is a diagnostic, never a phase match.
            record_frame["localPhaseObservation"] = local_bracket(
                dict(metadata=cast["metadata"], sessionId=cast["sessionId"],
                     sha256=s["sha256"], width=s["pixelWidth"], height=s["pixelHeight"]),
                [s["before"],s["after"]],cast["label"],view)
        frames.append(record_frame)
    return dict(manifest=attempt["manifest"], manifestSha256=sha,
                runStatus=m["status"], renderer=renderer(m), build=m["build"],
                viewportConfig=next((v for v in m.get("viewports", []) if v.get("name") == key[0]), None),
                profileCleanup=m.get("profileCleanup"),
                selectedAttempt=attempt, frames=frames, route=record["route"],
                guideSections=record.get("guideSections") if route else None,
                codeSha256=variant.get("observedCodeSha256") if variant else None,
                interaction=variant.get("interaction") if variant else None)


def scoped_pass(record):
    source = record['source']
    return (record['scopedStepStatus'] == 'passed' and
            not source['errors'] and not source['blockedExternal'] and
            (source['status'] == 'passed' or
             (source['status'] == 'partial' and source.get('completedUtc') and
              not source.get('failure') and not source.get('cleanupFailure'))))


def select_attempt(records, key, record, allow_recovery):
    old = records.get(key)
    if old is None:
        records[key] = record
        return
    require(allow_recovery, f"overlapping Flutter evidence {key}; choose one report or explicitly allow scoped recovery")
    # Keep the first successful exact scope. A later passing targeted recovery
    # may replace a failed scope, but never discard either retained attempt.
    selected = record if scoped_pass(record) and not scoped_pass(old) else old
    def attempt(r):
        return dict(source=r['source'], frame=r['frame'], scopedStepStatus=r['scopedStepStatus'],
                    additionalFrames=r.get('additionalFrames', []), interaction=r.get('interaction'))
    attempts = old.get('attempts', [attempt(old)])
    selected['attempts'] = attempts + [attempt(record)]
    records[key] = selected


def flutter_reports(paths, mappings, pages, allow_recovery=False):
    records, sources, hero_records, release = {}, [], {}, None
    expected = {p["slug"]: {v["id"] for v in p["variants"]} for p in pages}
    expected_heroes = {p["slug"]: next((v["id"] for v in p["variants"] if v["kind"] == "hero"), None)
                       for p in pages}
    for path in paths:
        m, report_sha = load(path)
        cat = m["catalogManifest"]
        require(m["scope"] == "catalog" and cat["pin"] == PIN and
                (cat["totalPages"], cat["totalVariants"], cat["totalVariantPlacements"]) == (26, 54, 55),
                f"invalid Flutter catalog identity: {path}")
        theme = m["catalogTheme"]
        require(theme in THEMES, f"unknown Flutter catalog theme: {path}")
        build = Path(m["build"]).resolve()
        main = m["buildMainSha256"]
        require(SHA.fullmatch(main), "missing Flutter main build digest")
        identity = (str(build), main)
        require(release is None or release == identity,
                "mixed Flutter build roots/main hashes; index releases separately")
        release = identity
        main_file = build / "main.dart.js"
        main_verified = main_file.is_file() and digest(main_file.read_bytes()) == main
        require(not main_file.is_file() or main_verified, f"changed Flutter main: {main_file}")
        verified_assets = {}
        def asset_check(asset, sha):
            require(SHA.fullmatch(sha or ""), f"invalid asset hash: {asset}")
            file = safe_file(build / "assets", asset)
            exists = file.is_file()
            require(not exists or digest(file.read_bytes()) == sha, f"changed release asset: {file}")
            verified_assets[asset] = exists
            return exists

        def frame(view, name, shot):
            w, h, dpr = VIEWS[view]
            file = safe_file(path.parent, view + "-" + name + ".png")
            n = png(file, shot["sha256"], (w*dpr, h*dpr))
            require((shot["width"], shot["height"]) == (w*dpr, h*dpr), f"Flutter PNG metadata {file}")
            for t in ("before", "after"):
                b = shot[t]
                require((b["width"], b["height"], b["dpr"]) == (w, h, dpr),
                        f"Flutter viewport mismatch: {file}")
                require(isinstance(b["t"], (int, float)) and math.isfinite(b["t"]), f"invalid time {file}")
            require(shot["before"]["t"] <= shot["after"]["t"], f"Flutter time order {file}")
            return dict(file=str(file), sha256=shot["sha256"], bytes=n,
                        dimensions=[w*dpr, h*dpr], before=shot["before"], after=shot["after"],
                        stageEvidence=shot.get("stageEvidence"), motionEvidence=shot.get("motionEvidence"))

        views = {v["name"]: v for v in m["viewports"]}
        require(len(views) == len(m["viewports"]) and all(
            k in VIEWS and (v["width"], v["height"], v["dpr"]) == VIEWS[k] for k, v in views.items()),
            "invalid Flutter viewport inventory")
        steps = {(s["viewport"], s["name"]): s for s in m["steps"]}
        require(len(steps) == len(m["steps"]), "duplicate Flutter step")
        previews = {(p["viewport"], p["name"]): p for p in m.get("catalogPreviews", [])}
        require(len(previews) == len(m.get("catalogPreviews", [])), "duplicate Flutter preview")
        interactions = {(r["viewport"], r["prefix"]): r for r in m.get("catalogInteractions", [])}
        require(len(interactions) == len(m.get("catalogInteractions", [])), "duplicate Flutter interaction")
        source = dict(report=str(path), reportSha256=report_sha, status=m["status"], theme=theme,
                      buildRoot=str(build), mainSha256=main, mainVerified=main_verified, renderer=renderer(m, True),
                      errors=m.get("errors", []), blockedExternal=m.get("blockedExternal", []),
                      completedUtc=m.get('completedUtc'), failure=m.get('failure'), cleanupFailure=m.get('cleanupFailure'),
                      sourceIdentity=m.get('sourceIdentity'), buildTree=m.get('buildTree'),
                      runnerPath=m.get('runnerPath'), runnerSha256=m.get('runnerSha256'), recipesSha256=m.get('recipesSha256'))
        sources.append(source)
        seen_pages = set()
        for row in cat["pages"]:
            slug = row["slug"]
            require(slug not in seen_pages and (slug in expected or slug == "flutter-range"),
                    f"duplicate/unknown Flutter page {slug}")
            seen_pages.add(slug)
            require(row.get("hero") == expected_heroes.get(slug), f"Flutter hero identity {slug}")
            require(row["guide"] == (slug != "flutter-range" and expected_heroes[slug] is None),
                    f"Flutter guide classification {slug}")
            variants = row["variants"]
            ids = [v["demo"] for v in variants]
            require(len(ids) == len(set(ids)) and set(ids) <= expected.get(slug, set()),
                    f"variant attached to wrong page {slug}: {ids}")
            entries = []
            if not row["guide"]:
                asset_check(row["heroAsset"], row["heroSha256"])
                entries.append(("hero-"+slug, None, row["heroAsset"], row["heroSha256"], "Catalog page "+slug))
            for v in variants:
                d = v["demo"]
                require((v["asset"], v["sha256"]) == (mappings[d]["flutter"], mappings[d]["flutterSha256"]),
                        f"stale or incorrect Flutter demo asset {slug}/{d}")
                asset_check(v["asset"], v["sha256"])
                entries.append(("variant-"+slug+"-"+d, d, v["asset"], v["sha256"], "Catalog variant "+slug+"/"+d))
            entries.append(("page-"+slug, None, None, None, "Catalog page "+slug))
            for view in views:
                for prefix, demo, asset, sha, step_name in entries:
                    shot = m["screenshots"].get(view+"-"+prefix)
                    if not shot:
                        continue
                    f = frame(view, prefix, shot)
                    step = steps.get((view, step_name), {})
                    preview = previews.get((view, prefix))
                    outcome = interactions.get((view, prefix))
                    extra = []
                    # Exact prefix, not phase-name matching. Preserve held and
                    # blocked frames separately; never call them equivalent.
                    for name, s in m["screenshots"].items():
                        if name.startswith(view+"-"+prefix+"-interaction-"):
                            extra.append(dict(name=name, **frame(view, name[len(view)+1:], s)))
                    if row["guide"]:
                        name = "guide-"+slug+"-body"
                        if view+"-"+name in m["screenshots"]:
                            extra.append(dict(name=name, **frame(view, name, m["screenshots"][view+"-"+name])))
                    if demo and view+"-code-"+slug+"-"+demo in m["screenshots"]:
                        name = "code-"+slug+"-"+demo
                        extra.append(dict(name=name, **frame(view, name, m["screenshots"][view+"-"+name])))
                    r = dict(source=source, frame=f, additionalFrames=extra,
                             viewportConfig=views[view], viewportMetrics=(m.get("labels", {}).get(view) or {}).get("metrics"),
                             asset=asset, assetSha256=sha,
                             assetVerified=verified_assets.get(asset),
                             scopedStepStatus=step.get("status"), preview=preview,
                             interaction=outcome, prefix=prefix,
                             themeEvidence="runner theme action and report scope; no per-frame theme proof")
                    if prefix.startswith("hero-"):
                        key = (view, theme, slug)
                        r['pinnedHero'] = row.get('hero')
                        r['mappedVariantAsset'] = mappings[row['hero']]['flutter'] if row.get('hero') else None
                        select_attempt(hero_records, key, r, allow_recovery)
                    else:
                        key = (view, theme, slug, demo) if demo else (view, theme, slug)
                        select_attempt(records, key, r, allow_recovery)
    heroes = [dict(key=list(k), pinnedHero=r['pinnedHero'], mappedVariantAsset=r['mappedVariantAsset'], record=r)
              for k, r in hero_records.items()]
    return records, heroes, sources


def rect(value):
    if not isinstance(value, dict):
        return None
    values = tuple(value.get(k) for k in ("x", "y", "w", "h"))
    if not all(type(x) in (int, float) and math.isfinite(x) for x in values):
        return None
    return values if values[2] > 0 and values[3] > 0 else None


def stage_geometry(frame, key, asset, sha):
    """Optional future runner contract. Legacy rect/tab metadata is NOT this."""
    evidence = frame.get("stageEvidence")
    if not isinstance(evidence, dict) or (
        evidence.get("scope"), evidence.get("page"), evidence.get("demo"),
        evidence.get("asset"), evidence.get("assetSha256")
    ) != ("demo-stage", key[2], key[3], asset, sha):
        return None
    a, b = evidence.get("before", {}), evidence.get("after", {})
    if not isinstance(a, dict) or not isinstance(b, dict):
        return None
    bounds = rect(a.get("rect"))
    w, h, dpr = VIEWS[key[0]]
    if not bounds or rect(b.get("rect")) != bounds:
        return None
    x, y, rw, rh = bounds
    if x < 0 or y < 0 or x+rw > w or y+rh > h:
        return None
    times = (a.get("t"), frame.get("before", {}).get("t"),
             frame.get("after", {}).get("t"), b.get("t"))
    if not all(type(t) in (float, int) and math.isfinite(t) for t in times) or not all(
            l <= r for l, r in zip(times, times[1:])):
        return None
    for observation in (a, b):
        if (observation.get("theme") != key[1] or type(observation.get("visibleFraction")) not in (int,float) or
                observation.get("visibleFraction") != 1 or
                observation.get("clipped") is not False):
            return None
        clip = observation.get("clip")
        if clip is not None:
            if not isinstance(clip, dict):
                return None
            edges = [clip.get(k) for k in ("left","top","right","bottom")]
            if not all(type(v) in (int,float) and math.isfinite(v) for v in edges):
                return None
            if not (edges[0] <= x and edges[1] <= y and edges[2] >= x+rw and edges[3] >= y+rh):
                return None
    pixels = tuple(v*dpr for v in bounds)
    return dict(rect=list(bounds), pixelRect=(list(map(int, pixels)) if all(
        v.is_integer() for v in map(float, pixels)) else None))


def stage_grid(geometry, key):
    """Physical stage edges and completely contained original pixel cells."""
    dpr=VIEWS[key[0]][2]
    x,y,w,h=(v*dpr for v in geometry["rect"])
    left,top,right,bottom=x,y,x+w,y+h
    # Never round to a nearby edge. Exclude every partially covered cell.
    interior=[math.ceil(left),math.ceil(top),math.floor(right)-math.ceil(left),
              math.floor(bottom)-math.ceil(top)]
    return dict(physicalEdges=[left,top,right,bottom],
                physicalSize=[w,h], originFraction=[left%1,top%1],
                interiorRect=interior if min(interior[2:])>0 else None)


def stage_grid_pair(rg, fg, key):
    a,b=stage_grid(rg,key),stage_grid(fg,key)
    gaps=[]
    if a["physicalSize"]!=b["physicalSize"]:
        gaps.append("stage physical sizes differ")
    if a["originFraction"]!=b["originFraction"]:
        gaps.append("stage subpixel origins differ; no translation/resampling")
    if not a["interiorRect"] or not b["interiorRect"] or a["interiorRect"][2:]!=b["interiorRect"][2:]:
        gaps.append("no equal nonempty fully contained pixel cells")
    return dict(reference=a,flutter=b,gaps=gaps,
                equalInteriorGrid=not gaps,
                limitation="Geometry-only; state, source and renderer equality are not established.")


def stage_bracket(frame, key, asset, sha):
    geometry = stage_geometry(frame, key, asset, sha)
    if not geometry or not geometry["pixelRect"]:
        return None
    a, b = (frame["stageEvidence"][k] for k in ("before", "after"))
    for observation in (a, b):
        if (observation.get("phase") != "idle" or observation.get("rendererReady") is not True or
                not isinstance(observation.get("witness"), dict) or not observation["witness"]):
            return None
    if not all(isinstance(a.get(k), str) and a[k] and a[k] == b.get(k)
               for k in ("stateKey", "sourceFrameSha256", "renderer")):
        return None
    if not SHA.fullmatch(a["sourceFrameSha256"]):
        return None
    return dict(**geometry, stateKey=a["stateKey"],
                sourceFrameSha256=a["sourceFrameSha256"], renderer=a["renderer"])


def motion_artifact(frame, descriptor):
    """Resolve a retained, hash-bound artifact next to the captured PNG."""
    path = safe_file(Path(frame["file"]).parent, descriptor["file"])
    require(isinstance(descriptor.get("sha256"), str) and
            SHA.fullmatch(descriptor["sha256"]), "missing artifact SHA-256")
    return path


def same_observation(a, b):
    # JSON equality must distinguish booleans and numbers; NaN is not an
    # observed finite state. Canonical ordering is only for typed comparison.
    def canonical(value):
        return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)
    return canonical(a) == canonical(b)


def motion_bracket(frame, key, mapping, side):
    """Strict opt-in contract; legacy screencast/DOM/AX samples cannot qualify.

    Return independently verifiable identities, or a concrete rejection.
    Time comparisons are within each runtime's own observed page clock.
    """
    if not isinstance(frame.get("motionEvidence"), dict):
        return None, ("missing motionEvidence: compositor frame/trace, "
                      "audited shared phase contract and actual source raster")
    try:
        asset, sha = ((mapping["reference"], mapping["normalizedReferenceSha256"])
                      if side == "reference" else (mapping["flutter"], mapping["flutterSha256"]))
        evidence = frame["motionEvidence"]
        geom = stage_geometry(frame, key, asset, sha)
        require(geom and geom["pixelRect"],
                "missing/mismatched bracketed placement, theme, visible integer stage geometry or time")
        a, b = (frame["stageEvidence"][k] for k in ("before", "after"))
        require(all(type(o["rect"][k]) in (int, float) for o in (a,b) for k in ("x","y","w","h")) and
                all(type(o["t"]) in (int, float) for o in (a,b,frame["before"],frame["after"])) and
                all(type(o.get("visibleFraction")) in (int, float) for o in (a,b)),
                "stage geometry/time/visibility must be numeric observations")
        for name in ("phase", "stateKey", "sourceFrameSha256", "renderer"):
            require(isinstance(a.get(name), str) and a[name] and a[name] == b.get(name),
                    f"missing or changing observed {name}")
        require(a["phase"] not in ("idle", "idle-tile", "page-top"),
                "idle/composition observation is not a motion phase")
        require(a.get("rendererReady") is True and b.get("rendererReady") is True,
                "actual renderer readiness not witnessed in both brackets")
        for observation in (a, b):
            require(isinstance(observation.get("witness"), dict) and observation["witness"],
                    "missing actual runtime DOM/AX/renderer witness")
        state = a.get("observedState")
        require(isinstance(state, dict) and state and same_observation(state, b.get("observedState")),
                "missing or changing comparable observed state")

        contract_path = motion_artifact(frame, evidence["contract"])
        contract, contract_sha = load(contract_path)
        require(contract_sha == evidence["contract"]["sha256"], "phase contract bytes changed")
        require((contract.get("pin"), contract.get("page"), contract.get("demo"),
                 contract.get("referenceAssetSha256"), contract.get("flutterAssetSha256")) ==
                (PIN, key[2], key[3], mapping["normalizedReferenceSha256"], mapping["flutterSha256"]),
                "phase contract does not bind exact pinned placement and both audited assets")
        definitions = [p for p in contract["phases"] if p.get("id") == a["phase"]]
        require(len(definitions) == 1 and definitions[0].get("stateKey") == a["stateKey"] and
                same_observation(definitions[0].get("observedState"), state),
                "observed phase/state not defined by the audited shared contract")
        expected_witness = definitions[0]["witnesses"][side]
        require(isinstance(expected_witness, dict) and expected_witness and
                all(same_observation(o["witness"], expected_witness) for o in (a,b)),
                "actual runtime witness does not satisfy the side-specific phase contract")

        source = evidence["source"]
        source_path = motion_artifact(frame, source)
        require(source_path != Path(frame["file"]).resolve(), "source artifact cannot be the output screenshot")
        require(source["sha256"] == a["sourceFrameSha256"], "source artifact differs from observed source digest")
        require(isinstance(source.get("dimensions"), list) and len(source["dimensions"]) == 2 and
                all(type(n) is int and n > 0 for n in source["dimensions"]), "invalid source raster dimensions")
        png(source_path, source["sha256"], tuple(source["dimensions"]))

        trace_path = motion_artifact(frame, evidence["trace"])
        trace, trace_sha = load(trace_path)
        require(trace_sha == evidence["trace"]["sha256"], "compositor trace bytes changed")
        require((trace.get("scope"), trace.get("page"), trace.get("demo"), trace.get("asset"),
                 trace.get("assetSha256")) == ("demo-stage", key[2], key[3], asset, sha),
                "compositor trace placement/source identity mismatch")
        require(trace.get("captureKind") == "compositor" and trace.get("clock") == "page-monotonic-ms"
                and trace.get("overflow") is False,
                "missing actual compositor capture/clock identity or trace overflow")
        require(isinstance(evidence.get("frameId"), str) and evidence["frameId"],
                "missing compositor frame ID")
        frames = [f for f in trace["frames"] if f.get("id") == evidence["frameId"]]
        require(len(frames) == 1, "compositor frame ID absent or ambiguous")
        captured = frames[0]
        require(captured.get("sha256") == frame["sha256"] and captured.get("dimensions") == frame["dimensions"],
                "compositor frame digest/dimensions differ from retained PNG")
        require(captured.get("contractSha256") == contract_sha and
                all(same_observation(captured.get(k), a[k]) for k in
                    ("phase", "stateKey", "observedState", "witness", "sourceFrameSha256", "renderer", "rect")),
                "compositor frame lacks matching per-frame source/state/geometry/renderer identity")
        require(frame["dimensions"] == [VIEWS[key[0]][0]*VIEWS[key[0]][2],
                                       VIEWS[key[0]][1]*VIEWS[key[0]][2]],
                "compositor viewport differs from expected physical viewport")
        png(Path(frame["file"]), frame["sha256"], tuple(frame["dimensions"]))
        t = captured.get("t")
        require(type(t) in (int, float) and math.isfinite(t) and
                a["t"] <= frame["before"]["t"] <= t <= frame["after"]["t"] <= b["t"] and
                t < b["t"] and b["t"]-a["t"] <= 250, "compositor timestamp outside tight observed bracket")
        samples = trace["samples"]
        times = [s["t"] for s in samples]
        require(all(type(x) in (int, float) and math.isfinite(x) for x in times) and
                all(x < y for x, y in zip(times, times[1:])), "invalid compositor trace sample clock")
        following = next((i for i, x in enumerate(times) if x > t), 0)
        require(following > 0 and same_observation(samples[following-1], a) and
                same_observation(samples[following], b),
                "stage observations are not actual adjacent trace samples around this frame")
        return dict(**geom, phase=a["phase"], stateKey=a["stateKey"], observedState=state,
                    renderer=a["renderer"], sourceFrameSha256=source["sha256"],
                    sourceDimensions=source["dimensions"], contractSha256=contract_sha,
                    traceSha256=trace_sha, frameId=evidence["frameId"], frameTime=t,
                    bracketTimes=[a["t"], b["t"]]), None
    except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError, struct.error) as error:
        return None, str(error)


def motion_frames(record, side):
    if not record:
        return []
    if side == "reference":
        return [f for f in record.get("frames", [])
                if f.get("phase") not in ("idle", "idle-tile", "page-top", "guide-section")]
    return [f for f in record.get("additionalFrames", []) if "-interaction-" in f.get("name", "")]


def capture_record_custody(frame, record, side, key, motion=False):
    """Recheck that a prospective crop is present in the retained report."""
    try:
        if side == "reference":
            path = Path(record["manifest"])
            expected = record["manifestSha256"]
        else:
            path = Path(record["source"]["report"])
            expected = record["source"]["reportSha256"]
        raw, sha = load(path)
        require(sha == expected, f"{side} capture report bytes changed")
        observed_renderer = renderer(raw, side == "flutter")
        indexed_renderer = record["renderer"] if side == "reference" else record["source"]["renderer"]
        require(all(observed_renderer.get(k) == indexed_renderer.get(k) for k in
                    ("mode","gpuRenderer","browser")),
                "retained report runtime renderer identity differs")
        require(Path(frame["file"]).resolve().parent == path.resolve().parent,
                "frame outside retained report directory")
        if side == "reference":
            shots = [s for s in raw["captures"] if s["file"] == Path(frame["file"]).name and
                     tuple(s.get(k) for k in ("viewport","theme","page","demo")) == tuple(key)]
            if not motion:
                require(len(shots)==1 and shots[0].get("phase")=="idle",
                        "reference idle stage not present in retained manifest")
        else:
            prefix = key[0]+"-variant-"+key[2]+"-"+key[3]
            shot_name = frame["name"] if motion else prefix
            require((not motion or shot_name.startswith(prefix+"-interaction-")) and
                    raw["catalogTheme"] == key[1] and Path(frame["file"]).name == shot_name+".png",
                    "Flutter phase does not belong to exact mapped variant capture")
            shots = [raw["screenshots"][shot_name]]
        require(len(shots) == 1 and all(same_observation(shots[0].get(k), frame.get(k)) for k in
                    ("sha256","before","after","stageEvidence","motionEvidence")),
                "motion frame metadata differs from original retained report")
        return None
    except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError) as error:
        return str(error)


def motion_record_custody(frame, record, side, key):
    return capture_record_custody(frame, record, side, key, motion=True)


def motion_provenance(reference, flutter, key):
    gaps = []
    if not reference or not flutter:
        return ["missing selected exact-placement peer"]
    if not (reference.get("selectedAttempt") or {}).get("valid"):
        gaps.append("reference placement lacks accepted manifest selection")
    if not scoped_pass(flutter):
        gaps.append("Flutter run or scoped step not passed")
    if not flutter["source"].get("mainVerified") or not flutter.get("assetVerified"):
        gaps.append("Flutter release main or bundled asset bytes not verified")
    rr, fr = reference["renderer"], flutter["source"]["renderer"]
    for field in ("mode", "gpuRenderer", "browser"):
        if not rr.get(field) or rr[field] != fr.get(field):
            gaps.append(f"missing/different observed runtime {field}")
    if key[0] == "mobile":
        config, fc = reference.get("viewportConfig") or {}, flutter.get("viewportConfig") or {}
        metrics = flutter.get("viewportMetrics") or {}
        visual = metrics.get("visualViewport") or {}
        w, h, dpr = VIEWS["mobile"]
        if not (config.get("mobile") is True and fc.get("mobile") is True and
                all((c.get("width"), c.get("height"), c.get("dpr")) == (w,h,dpr) for c in (config,fc)) and
                (metrics.get("width"), metrics.get("height"), metrics.get("dpr"), metrics.get("maxTouchPoints")) == (w,h,dpr,1) and
                (visual.get("width"),visual.get("height"),visual.get("scale")) == (w,h,1)):
            gaps.append("unverified common mobile emulation")
    return gaps


def motion_differences(a, b):
    fields = ("contractSha256", "phase", "stateKey", "observedState",
              "sourceFrameSha256", "sourceDimensions", "renderer")
    gaps = [f"peer {field} differs" for field in fields if not same_observation(a[field], b[field])]
    if a["pixelRect"][2:] != b["pixelRect"][2:]:
        gaps.append("peer stage physical extents differ")
    return gaps


def compare_motion(key, reference, flutter, mapping, historical_references=()):
    """Keep every captured nonidle frame, without guessing an alignment."""
    result = dict(matches=[], unmatched=[])
    common = motion_provenance(reference, flutter, key)
    eligible = {"reference": [], "flutter": []}
    def unmatched(side, record, frame, reasons):
        origin = record if side == "reference" else record["source"]
        result["unmatched"].append(dict(side=side, frame=frame["file"],
            sha256=frame.get("sha256"), reportedPhase=frame.get("phase", frame.get("name")),
            attempt=origin.get("manifest" if side == "reference" else "report"),
            attemptSha256=origin.get("manifestSha256" if side == "reference" else "reportSha256"),
            reasons=reasons))
        if frame.get("localPhaseObservation"):
            result["unmatched"][-1]["localPhaseObservation"] = frame["localPhaseObservation"]
    for side, record in (("reference", reference), ("flutter", flutter)):
        for frame in motion_frames(record, side):
            observation, error = motion_bracket(frame, key, mapping, side)
            if not error and not common:
                error = motion_record_custody(frame, record, side, key)
            if common or error:
                unmatched(side, record, frame, common+([error] if error else []))
            else:
                eligible[side].append((frame, observation))
    # A candidate must have precisely one counterpart in each direction.
    # Repeated phase samples are not paired by nearest wall time or ordinal.
    pairs = [(i,j) for i, (_, a) in enumerate(eligible["reference"])
             for j, (_, b) in enumerate(eligible["flutter"]) if not motion_differences(a,b)]
    counts = [Counter(p[k] for p in pairs) for k in (0,1)]
    accepted = [(i,j) for i,j in pairs if counts[0][i] == counts[1][j] == 1]
    for i,j in accepted:
        rf, ra = eligible["reference"][i]
        ff, fa = eligible["flutter"][j]
        result["matches"].append(dict(reference=rf, flutter=ff,
                    referenceBracket=ra, flutterBracket=fa,
                    scope="motion-stage-pixel-scope-candidate"))
    for k, side in enumerate(("reference", "flutter")):
        other = ("flutter", "reference")[k]
        for i, (frame, obs) in enumerate(eligible[side]):
            if any(p[k] == i for p in accepted):
                continue
            differences = sorted({gap for _, peer in eligible[other]
                                  for gap in motion_differences(obs, peer)})
            reasons = (["ambiguous equivalent phase samples; no ordinal/time matching"] if counts[k][i]
                       else differences or ["no peer with complete verified motion evidence"])
            unmatched(side, reference if side == "reference" else flutter, frame, reasons)
    # Retain nonselected attempts, including captures from failed recovery.
    histories = [("reference", r) for r in historical_references]
    if flutter:
        histories += [("flutter", r) for r in flutter.get("attempts", [])
                      if r["source"]["reportSha256"] != flutter["source"]["reportSha256"]]
    for side, record in histories:
        for frame in motion_frames(record, side):
            _, error = motion_bracket(frame, key, mapping, side)
            unmatched(side, record, frame,
                      ["nonselected retained attempt; no replacement of selected evidence"]+
                      ([error] if error else []))
    for side, record in [("reference", reference), ("flutter", flutter), *histories]:
        if not record:
            continue
        frames = motion_frames(record, side)
        for step in (record.get("interaction") or {}).get("steps", []):
            # A reported phase with no corresponding retained step frame is
            # itself an unmatched observation. Do not promote a held PNG or
            # a blocked-frame screenshot to the missing successful step.
            if side == "reference":
                captured = any(Path(f["file"]).name == step.get("capture") for f in frames)
            else:
                step_sha = (step.get("frame") or {}).get("sha256")
                captured = bool(step_sha and any(f.get("sha256") == step_sha for f in frames))
            if not captured:
                result["unmatched"].append(dict(side=side, frame=None,
                    reportedPhase=step.get("label", step.get("phase")),
                    attempt=record.get("manifest") if side == "reference" else record["source"].get("report"),
                    status=step.get("status"),
                    reasons=["reported step has no retained corresponding completed frame",
                             *([str(step["error"])] if step.get("error") else [])]))
    return result


def compare(key, reference, flutter, mapping=None, historical_references=()):
    row = dict(key=list(key), reference=reference, flutter=flutter, gaps=[])
    if mapping:
        row["motionPhases"] = compare_motion(key, reference, flutter, mapping, historical_references)
    gaps = row["gaps"]
    if not reference:
        gaps.append("no accepted reference selection")
    if not flutter:
        gaps.append("no Flutter capture for exact placement/viewport/theme")
    if not reference or not flutter:
        row["scope"] = "unpaired"
        return row
    phase = "idle" if mapping else "page-top"
    refs = [s for s in reference["frames"] if s["phase"] == phase]
    require(len(refs) == 1, f"ambiguous selected reference {key}/{phase}")
    ref, fl = refs[0], flutter["frame"]
    require(ref["dimensions"] == fl["dimensions"], f"viewport dimensions differ {key}")
    if not scoped_pass(flutter):
        gaps.append("Flutter report or scoped step not passed; diagnostic evidence only")
    if not flutter["source"]["mainVerified"]:
        gaps.append("Flutter build unavailable for main digest verification")
    if mapping and not flutter["assetVerified"]:
        gaps.append("Flutter bundled source unavailable for byte verification")
    if flutter["source"]["errors"] or flutter["source"]["blockedExternal"]:
        gaps.append("Flutter run has errors or blocked external requests")
    if not reference["renderer"]["gpuRenderer"] or not flutter["source"]["renderer"]["gpuRenderer"]:
        gaps.append("actual GPU renderer identity missing")
    elif reference["renderer"]["gpuRenderer"] != flutter["source"]["renderer"]["gpuRenderer"]:
        gaps.append("different GPU renderer identities")
    if not reference["renderer"]["browser"] or reference["renderer"]["browser"] != flutter["source"]["renderer"]["browser"]:
        gaps.append("different or unverified browser versions")
    # Historical narrow desktop captures are not mobile emulation. Require
    # explicit CDP configuration and observed touch/visual viewport witnesses.
    if key[0] == "mobile":
        config = reference.get("viewportConfig") or {}
        fc = flutter.get("viewportConfig") or {}
        metrics = flutter.get("viewportMetrics") or {}
        visual = metrics.get("visualViewport") or {}
        w, h, dpr = VIEWS["mobile"]
        ref_metrics = ref.get("before", {}).get("viewport") or {}
        if not (config.get("mobile") is True and fc.get("mobile") is True and
                (config.get("width"), config.get("height"), config.get("dpr")) == (w,h,dpr) and
                (fc.get("width"), fc.get("height"), fc.get("dpr")) == (w,h,dpr) and
                (ref_metrics.get("w"), ref_metrics.get("h"), ref_metrics.get("dpr")) == (w,h,dpr) and
                (metrics.get("width"), metrics.get("height"), metrics.get("dpr"), metrics.get("maxTouchPoints")) == (w,h,dpr,1) and
                (visual.get("width"),visual.get("height"),visual.get("scale")) == (w,h,1)):
            gaps.append("reference mobile emulation vs unverified Flutter mobile configuration")
    row["comparisonFrames"] = dict(reference=ref["file"], flutter=fl["file"],
                                   physicalDimensions=ref["dimensions"])
    if not mapping:
        row["scope"] = "page-composition-review"
        gaps.append("page-top composition only; no stage pixel inference")
        return row
    row["scope"] = "exact-placement-review"
    row["mapping"] = mapping
    row["referenceStageObservation"] = dict(rect=(ref.get("dom") or {}).get("rect"),
                                            visibleFraction=ref.get("stageVisibleFraction"),
                                            engineObservation=ref.get("engineObservation"))
    # Existing reference DOM is one observation, Flutter Preview tab is
    # not a stage. Only explicit bracketed stage evidence qualifies.
    rg = stage_geometry(ref, key, mapping["reference"], mapping["normalizedReferenceSha256"])
    fg = stage_geometry(fl, key, mapping["flutter"], mapping["flutterSha256"])
    if fg:
        row["flutterStageObservation"] = fg
        observed = rect((ref.get("dom") or {}).get("rect"))
        if observed and ref.get("stageVisibleFraction") == 1:
            row["observedStageSizeDeltaCss"] = [fg["rect"][i]-observed[i] for i in (2, 3)]
            row["observedStageSizeLimitation"] = "reference pre-capture DOM versus Flutter bracketed stage; geometry observation, not matched pixels/phase/source"
    if rg and fg:
        row["stageGeometry"] = dict(reference=rg, flutter=fg,
                                    sizeDeltaCss=[fg["rect"][i]-rg["rect"][i] for i in (2, 3)])
        row["stageGridDiagnostic"] = stage_grid_pair(rg, fg, key)
    ra = stage_bracket(ref, key, mapping["reference"], mapping["normalizedReferenceSha256"])
    fa = stage_bracket(fl, key, mapping["flutter"], mapping["flutterSha256"])
    if not ra:
        gaps.append("reference lacks stable full-stage phase/source/renderer bracket")
    if not fa:
        gaps.append("Flutter lacks stable full-stage phase/source/renderer bracket (tab bounds are not stage bounds)")
    if ra and fa:
        row["stagePixelEvidence"] = dict(reference=ra, flutter=fa)
        if ra["pixelRect"][2:] != fa["pixelRect"][2:]:
            gaps.append("stage pixel extents differ; no resampling")
        if ra["stateKey"] != fa["stateKey"]:
            gaps.append("stage state witnesses differ")
        if ra["sourceFrameSha256"] != fa["sourceFrameSha256"]:
            gaps.append("actual optical source frame differs")
        if ra["renderer"] != fa["renderer"]:
            gaps.append("stage renderer identities differ")
        if not gaps:
            row["scope"] = "stage-pixel-scope-candidate"
    gaps.append("interaction phase scope evaluated separately; no name/time-only alignment inferred")
    return row


def build_index(reference_paths, flutter_paths, audit_path, upstream, allow_recovery=False):
    mappings, audit_pages, audit_sha, source_placements, source_digests = inventory(audit_path, upstream)
    refs, manifests, pages, ref_sources = reference_indexes(reference_paths, mappings, audit_pages,
                                                            source_placements, source_digests)
    fl, heroes, fl_sources = flutter_reports(flutter_paths, mappings, pages, allow_recovery)
    routes, placements = [], []
    for mode in MODES:
        for view in VIEWS:
            for theme in THEMES:
                for p in pages:
                    key = (view, theme, p["slug"])
                    route_entry = refs[mode]["routes"].get(key)
                    routes.append(dict(mode=mode, referenceAttempts=(route_entry or {}).get("attempts", []), **compare(
                        key, reference_record(route_entry, manifests, key, True),
                        fl.get(key))))
                    for v in p["variants"]:
                        if mode == "canonical" and not v["publicVisible"]:
                            continue
                        k = (*key, v["id"])
                        placement_entry = refs[mode]["placements"].get(k)
                        historic = [reference_record(dict(selected=a), manifests, k)
                                    for a in (placement_entry or {}).get("attempts", [])
                                    if a != (placement_entry or {}).get("selected")]
                        placements.append(dict(mode=mode, kind=v["kind"], publicVisible=v["publicVisible"],
                                               referenceAttempts=(placement_entry or {}).get("attempts", []),
                                               **compare(k, reference_record(placement_entry, manifests, k),
                                                         fl.get(k), mappings[v["id"]], historic)))
    duplicate = Counter(v["id"] for p in pages for v in p["variants"])
    summary = {}
    for mode in MODES:
        summary[mode] = {}
        for name, rows in (("routes", routes), ("placements", placements)):
            subset = [r for r in rows if r["mode"] == mode]
            summary[mode][name] = dict(expected=len(subset), referencePresent=sum(bool(r["reference"]) for r in subset),
                                       flutterPresent=sum(bool(r["flutter"]) for r in subset),
                                       scopes=dict(Counter(r["scope"] for r in subset)),
                                       motionMatches=sum(len(r.get("motionPhases", {}).get("matches", [])) for r in subset),
                                       motionUnmatched=sum(len(r.get("motionPhases", {}).get("unmatched", [])) for r in subset))
    return dict(pin=PIN, inventory=dict(path=str(audit_path), sha256=audit_sha,
                    upstreamUnique=54, upstreamPlacements=55, canonicalPlacements=36,
                    sharedDemos={d:[p["slug"] for p in pages if any(v["id"] == d for v in p["variants"])]
                                 for d,n in duplicate.items() if n > 1}),
                referenceSources=ref_sources, flutterSources=fl_sources, summary=summary,
                routes=routes, placements=placements, flutterHeroes=heroes,
                flutterOnlyRange=dict(expected=[[v,t,"flutter-range"] for v in VIEWS for t in THEMES],
                    pages=[dict(key=list(k), record=v) for k,v in fl.items() if k[2] == "flutter-range"],
                    heroes=[h for h in heroes if h["key"][2] == "flutter-range"]),
                limitation="Evidence index only. No visual similarity, optical quality, motion, performance or parity ranking. Canonical/expanded are separate; heroes and Flutter-only Range are not extra upstream placements.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference-index", type=Path, action="append", required=True)
    parser.add_argument("--flutter", type=Path, action="append", default=[])
    parser.add_argument("--allow-scoped-recovery", action="store_true", help="Retain overlapping attempts and select first passing exact scope from same build")
    parser.add_argument("--inventory", type=Path, required=True)
    parser.add_argument("--upstream", type=Path, default=ROOT/".research/original")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = build_index([p.resolve() for p in args.reference_index],
                         [p.resolve() for p in args.flutter], args.inventory.resolve(), args.upstream.resolve(), args.allow_scoped_recovery)
    with args.out.open("x", encoding="utf-8") as f:
        json.dump(result, f, indent=2)
        f.write("\n")
    print(json.dumps(result["summary"], indent=2))
