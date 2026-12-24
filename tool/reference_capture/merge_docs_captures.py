"""Index verified reference captures without replacing earlier evidence.

Pass manifests in chronological order, all from the SAME site build and
visibility mode. Recover missing/partial placements by recording a later
successful attempt, not by editing the original manifest. Coverage is not
optical fidelity, nor does it prove every frame is a nonfallback frame.
"""
import argparse
import json
from collections import defaultdict
from pathlib import Path

from verify_docs_capture import verify


def merge(paths, themes, viewports):
    identity = None
    attempts = defaultdict(list)
    route_attempts = defaultdict(list)
    runs = []
    pages = None
    expanded = False
    for path in paths:
        custody = verify(path)
        if not custody['custodyVerified']:
            raise ValueError(f'Unverified custody: {path}: {custody["custodyErrors"]}')
        m = json.loads(path.read_bytes())
        current = {k: m[k] for k in ('pin', 'contentSha256', 'docPageSha256', 'expanded', 'assetMode', 'build')}
        # A build digest, not an attested dev server, is mandatory here.
        if not current['build'].get('sha256'):
            raise ValueError('Missing static build identity')
        if identity is None:
            identity = current
            expanded = m['expanded']
            pages = {p['slug']: p for p in m['pages']}
        elif identity != current:
            raise ValueError(f'Incompatible site/visibility/asset identity: {path}')
        run = dict(manifest=str(path), sha256=custody['manifestSha256'], status=m['status'],
                   errors=m['errors'], profileCleanup=m.get('profileCleanup'), screenshots=custody['screenshots'],
                   browserMode=m.get('browserMode', 'legacy capture; inspect manifest'),
                   gpuRenderer=(m.get('gpu') or {}).get('auxAttributes', {}).get('glRenderer'))
        runs.append(run)
        captures = {s['file']: s for s in m['captures']}
        for r in m['routes']:
            key = (r['viewport'], r['theme'], r['page'])
            root = [s for s in captures.values() if (s['viewport'],s['theme'],s['page']) == key]
            # Missing guide bodies are never replaced with one page-top shot.
            sections = r.get('guideSections', [])
            guide_complete = pages[r['page']]['group'] != 'start' or (
                'guideHeadingCount' in r and len(sections) == min(16, r['guideHeadingCount']) and
                all(s['file'] in captures for s in sections))
            route_attempts[key].append(dict(manifest=run['manifest'],status=r['status'],
                valid=r['status']=='captured' and guide_complete and any(s['phase']=='page-top' for s in root)))
            for v in r['variants']:
                k = (*key, v['id'])
                interaction = v.get('interaction', {})
                steps = interaction.get('steps', [])
                idle = [s for s in root if s.get('demo')==v['id'] and s['phase']=='idle']
                relevant_errors = [e for e in m['errors'] if
                    (e.get('viewport'),e.get('theme'),e.get('page')) == key and
                    (e.get('demo') in (None,v['id']))]
                # A recorded interaction needs all step PNGs and no blocked
                # step, not just a success string in the enclosing manifest.
                recorded = interaction.get('status')=='recorded' and bool(steps) and all(
                    s.get('status') in ('witness-observed','input-and-frame-recorded') and
                    s.get('capture') in captures for s in steps)
                # The original compact success witness was stale text. The
                # newer state-based recipe exposes both actual state/value.
                if v['id'].startswith('glass-slide-to-confirm-'):
                    label = 'Stopped' if v['id'].endswith('mirror') else 'Sent'
                    success = [s for s in steps if s.get('label')=='success' and s.get('witness') is True]
                    def success_frame(s):
                        dom=captures[s['capture']].get('dom',{})
                        # Historical mirror already recorded live success/100
                        # and scoped Stopped text; don't redo a valid capture
                        # just because newer metadata also records valuetext.
                        return any(c.get('state')=='success' and str(c.get('value'))=='100' and
                            (c.get('valueText')==label or ('valueText' not in c and label in dom.get('text','')))
                            for c in dom.get('controls',[]))
                    recorded = recorded and any(success_frame(s) for s in success if s.get('capture') in captures)
                # Only explicit source-audited static classification may
                # omit input; older generic no-recipe/--static-only cannot.
                static = interaction.get('status')=='not-attempted' and interaction.get('classification')=='static' and bool(interaction.get('reason'))
                attempts[k].append(dict(manifest=run['manifest'],status=v['status'],
                    interaction=interaction.get('status','missing'),errors=relevant_errors,
                    idle=[s['file'] for s in idle],valid=v['status']=='captured' and len(idle)==1 and not relevant_errors and (recorded or static)))
    required_routes = {(v,t,p) for v in viewports for t in themes for p in pages}
    required_placements = {(*k,d['id']) for k in required_routes for d in pages[k[2]]['variants'] if expanded or d['publicVisible']}
    def resolve(keys, evidence):
        result=[]
        for key in sorted(keys):
            seen=evidence[key]
            accepted=[a for a in seen if a['valid']]
            result.append(dict(key=list(key),selected=accepted[-1] if accepted else None,attempts=seen))
        return result
    routes=resolve(required_routes,route_attempts)
    placements=resolve(required_placements,attempts)
    missing_routes=[r['key'] for r in routes if not r['selected']]
    missing_placements=[r['key'] for r in placements if not r['selected']]
    return dict(identity=identity,runs=runs,requiredRoutes=len(routes),coveredRoutes=len(routes)-len(missing_routes),
                requiredPlacements=len(placements),coveredPlacements=len(placements)-len(missing_placements),
                missingRoutes=missing_routes,missingPlacements=missing_placements,routes=routes,placements=placements,
                coverageComplete=not missing_routes and not missing_placements,
                renderingModes=sorted({r['browserMode'] for r in runs}),
                limitation='Verified retained reference custody/coverage only. Preserve renderer provenance per run; mixed rendering modes are not equivalent optical evidence. Not matched Flutter geometry, nonfallback, timing, or optical parity.')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifests',nargs='+',type=Path)
    parser.add_argument('--out',required=True,type=Path)
    parser.add_argument('--theme',choices=['light','dark','all'],default='all')
    parser.add_argument('--viewport',choices=['desktop','mobile','all'],default='all')
    args=parser.parse_args()
    paths=[p.resolve() for p in args.manifests]
    if len(paths)!=len(set(paths)):
        raise ValueError('Duplicate manifest argument')
    report=merge(paths, ['light','dark'] if args.theme=='all' else [args.theme],
                 ['desktop','mobile'] if args.viewport=='all' else [args.viewport])
    with args.out.open('x',encoding='utf-8') as f:
        json.dump(report,f,indent=2)
        f.write('\n')
    print(json.dumps({k:v for k,v in report.items() if k not in ('routes','placements','runs')},indent=2))
