"""Verify retained screenshot custody and inventory, not visual parity.

Run after capture exits: python verify_docs_capture.py <manifest.json> --out <new.json>.
No image dependencies or mutation of the original evidence directory.
"""
import argparse
import hashlib
import json
import struct
from collections import Counter
from pathlib import Path

PIN = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86'


def verify(path):
    raw = path.read_bytes()
    m = json.loads(raw)
    errors = []
    def require(ok, message):
        if not ok:
            errors.append(message)

    require(m['pin'] == PIN, 'wrong upstream pin')
    pages = {p['slug']: p for p in m['pages']}
    require(len(pages) == 25, 'not 25 pinned pages')
    placements = [v for p in pages.values() for v in p['variants']]
    require(len(placements) == 55 and len({v['id'] for v in placements}) == 54,
            'not 55 placements / 54 unique demos')
    require(sum(v['publicVisible'] for v in placements) == 36, 'public inventory changed')
    viewports = {v['name']: v for v in m['viewports']}
    expected_routes = {(v, t, p) for v in viewports for t in m['themes'] for p in m['selected']}
    actual_routes = Counter((r['viewport'], r['theme'], r['page']) for r in m['routes'])
    require(set(actual_routes) <= expected_routes, 'unexpected route')
    require(all(n == 1 for n in actual_routes.values()), 'duplicate route')
    files = {}
    traces = {}
    for trace in m.get('transientTraces', []):
        name = trace['file']
        try:
            require(Path(name).name == name and name.endswith('-transient-trace.json'), f'unsafe trace filename {name}')
            if Path(name).name != name:
                continue
            raw_trace = (path.parent / name).read_bytes()
            require(hashlib.sha256(raw_trace).hexdigest() == trace['sha256'], f'trace hash {name}')
            traces[name] = (trace, json.loads(raw_trace))
        except (OSError, KeyError, ValueError) as e:
            errors.append(f'{name}: {e}')
    for s in m['captures']:
        name = s['file']
        require(name not in files, f'duplicate screenshot {name}')
        files[name] = s
        require(Path(name).name == name and name.endswith('.png'), f'unsafe filename {name}')
        if Path(name).name != name or not name.endswith('.png'):
            continue
        try:
            data = (path.parent / name).read_bytes()
            require(len(data) == s['bytes'], f'byte count {name}')
            require(hashlib.sha256(data).hexdigest() == s['sha256'], f'hash mismatch {name}')
            require(data[:8] == b'\x89PNG\r\n\x1a\n' and data[12:16] == b'IHDR', f'PNG header {name}')
            w, h = struct.unpack('>II', data[16:24])
            v = viewports[s['viewport']]
            require((w,h) == (s['pixelWidth'],s['pixelHeight']) == (v['width']*v['dpr'],v['height']*v['dpr']), f'dimensions {name}')
            require(s['before']['t'] <= s['after']['t'], f'capture timestamp order {name}')
            require(s['before']['viewport']['dpr'] == v['dpr'], f'DPR {name}')
            require(s['before']['theme'] == s['theme'], f'theme {name}')
            if 'screencast' in s:
                cast = s['screencast']
                epoch = cast['metadata']['timestamp'] * 1000
                before, after = s['before'], s['after']
                label = cast['label']
                require(epoch == cast['epoch'] and before['epoch'] <= epoch < after['epoch']
                        and after['epoch'] - before['epoch'] <= 250, f'cast timestamp bracket {name}')
                require(before['states'][label] is True and after['states'][label] is True
                        and before['url'] == after['url'] and before['scrollY'] == after['scrollY']
                        and before['theme'] == after['theme'], f'cast state bracket {name}')
                meta, trace = traces[cast['trace']['file']]
                require(meta['sha256'] == cast['trace']['sha256'], f'cast trace identity {name}')
                require(all(meta[k] == s[k] for k in ('viewport','theme','page','demo')), f'cast trace scope {name}')
                samples = trace['trace']['samples']
                require(not trace['trace']['overflow'] and bool(samples) and samples[0]['states'][label] is False,
                        f'cast initial state {name}')
                i = next((i for i, sample in enumerate(samples) if sample['epoch'] > epoch), 0)
                require(i > 0 and samples[i-1] == before and samples[i] == after, f'cast adjacent observations {name}')
                require(trace['queries'][label] == cast['query'], f'cast query {name}')
                require(any(f['metadata'] == cast['metadata'] and f['sessionId'] == cast['sessionId']
                            and f['sha256'] == s['sha256'] and (f['width'],f['height']) == (w,h)
                            for f in trace['frames']), f'cast original frame hash {name}')
                require(cast['stateStart'] in samples and cast['stateStart']['dom'] == s['dom'],
                        f'cast actual observed DOM {name}')
        except (OSError, KeyError, ValueError, struct.error) as e:
            errors.append(f'{name}: {e}')
    require(sum(s['bytes'] for s in m['captures']) == m['bytes'], 'manifest total bytes mismatch')
    missing = []
    incomplete = []
    interactions = Counter()
    captured = 0
    planned = 0
    captured_keys = Counter()
    # Filtered --demo captures have only selected placements; infer their
    # scope from actual entries, never promote them to a full matrix.
    for r in m['routes']:
        context = (r['viewport'],r['theme'],r['page'])
        expected = {v['id']:v for v in pages[r['page']]['variants'] if m['expanded'] or v['publicVisible']}
        require(r.get('liveIds') == list(expected) or r['status'] != 'captured', f'live inventory {context}')
        if r['status'] == 'captured':
            require(any(s['phase']=='page-top' and (s['viewport'],s['theme'],s['page'])==context for s in files.values()), f'missing page top {context}')
        for v in r['variants']:
            ident = v['id']
            require(ident in expected, f'unexpected variant {context}/{ident}')
            if ident not in expected:
                continue
            planned += 1
            if v['status'] != 'captured':
                incomplete.append([*context,ident,v['status']])
                continue
            captured += 1
            captured_keys[(*context,ident)] += 1
            require(v['observedCodeSha256'] == expected[ident]['sourceSha256'], f'code hash {context}/{ident}')
            require(any(s.get('demo')==ident and (s['viewport'],s['theme'],s['page'])==context and s['phase'].startswith('idle') for s in files.values()), f'missing idle screenshot {context}/{ident}')
            interaction = v.get('interaction', {})
            interactions[interaction.get('status','missing')] += 1
            for step in interaction.get('steps', []):
                if step.get('capture'):
                    require(step['capture'] in files, f'missing interaction PNG {step["capture"]}')
        if r['status'] != 'captured':
            incomplete.append([*context,r['status']])
        for s in r.get('guideSections', []):
            require(s['file'] in files, f'missing guide PNG {s["file"]}')
    for context in sorted(expected_routes-set(actual_routes)):
        missing.append(list(context))
    full_expected = len(expected_routes) == 25*len(viewports)*len(m['themes'])
    full_keys = {(*context,v['id']) for context in expected_routes
                 for v in pages[context[2]]['variants'] if m['expanded'] or v['publicVisible']}
    require(all(n == 1 for n in captured_keys.values()), 'duplicate captured placement')
    full_coverage = full_expected and set(captured_keys) == full_keys and captured == len(full_keys) and not missing and not incomplete
    return dict(manifest=str(path), manifestSha256=hashlib.sha256(raw).hexdigest(),
                status=m['status'], pin=m['pin'], expanded=m['expanded'],
                screenshots=len(files), screenshotBytes=m['bytes'],
                routeVisits=len(actual_routes), expectedRouteVisits=len(expected_routes),
                capturedPlacements=captured, observedPlacements=planned,
                fullMatrixCoverage=full_coverage, interactionStatuses=dict(interactions),
                missingRoutes=missing, incomplete=incomplete, captureErrors=m['errors'],
                custodyErrors=errors, custodyVerified=not errors,
                captureAccepted=not errors and full_coverage and m['status']=='capture-complete' and not m['errors'] and not interactions['partial'] and not interactions['missing'],
                limitation='Custody and coverage only; no matched rendering, optical, motion or performance parity claim.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifest', type=Path)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    report = verify(args.manifest.resolve())
    with args.out.open('x', encoding='utf-8') as f:
        json.dump(report, f, indent=2)
        f.write('\n')
    print(json.dumps(report, indent=2))
    raise SystemExit(0 if report['custodyVerified'] else 1)
