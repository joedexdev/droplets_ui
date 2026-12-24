"""Recover only missing/partial placements from verified capture manifests.

Run in the exclusive browser/build slot. Every job has its own immutable
directory and deadline. No successful existing preview is re-captured unless
its interaction/route evidence is incomplete. Prior attempts are never edited.
"""
import argparse
import json
import subprocess
from collections import defaultdict
from pathlib import Path

from merge_docs_captures import merge
from verify_docs_capture import verify

HERE=Path(__file__).resolve().parent


def plan(index, manifest):
    pages={p['slug']:p for p in manifest['pages']}
    missing=defaultdict(set)
    for viewport,theme,page,demo in index['missingPlacements']:
        missing[(viewport,theme,page)].add(demo)
    for viewport,theme,page in index['missingRoutes']:
        missing.setdefault((viewport,theme,page),set())
    grouped=defaultdict(set)
    for (viewport,theme,page), demos in sorted(missing.items()):
        all_demos={v['id'] for v in pages[page]['variants'] if manifest['expanded'] or v['publicVisible']}
        # Entire page is missing or every placement needs recovery. Otherwise
        # use the exact demo filter to preserve successful placements.
        if not all_demos or demos==all_demos:
            grouped[(theme,page,None)].add(viewport)
        else:
            if not demos:
                # Page-top/route evidence only: choose one actual demo,
                # never claim a route was visited merely from a source file.
                demos={sorted(all_demos)[0]}
            for demo in sorted(demos):
                grouped[(theme,page,demo)].add(viewport)
    jobs=[]
    for (theme,page,demo), views in sorted(grouped.items(),key=lambda kv:(kv[0][0],kv[0][1],kv[0][2] or '')):
        viewport='all' if views=={'desktop','mobile'} else next(iter(views))
        jobs.append(dict(theme=theme,page=page,demo=demo,viewport=viewport))
    return jobs


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('manifests',nargs='+',type=Path)
    parser.add_argument('--site',required=True,type=Path)
    parser.add_argument('--out',required=True,type=Path)
    parser.add_argument('--theme',choices=['light','dark','all'],default='all')
    parser.add_argument('--viewport',choices=['desktop','mobile','all'],default='all')
    parser.add_argument('--timeout-seconds',type=int,default=900)
    parser.add_argument('--max-jobs',type=int)
    parser.add_argument('--hardware',action='store_true',help='Require actual hardware Chrome for recovery; renderer provenance remains per run.')
    parser.add_argument('--plan-only',action='store_true')
    args=parser.parse_args()
    paths=[p.resolve() for p in args.manifests]
    if len(paths)!=len(set(paths)):
        raise ValueError('Duplicate manifest argument')
    themes=['light','dark'] if args.theme=='all' else [args.theme]
    views=['desktop','mobile'] if args.viewport=='all' else [args.viewport]
    prior=merge(paths,themes,views)
    manifest=json.loads(paths[0].read_bytes())
    if args.site.resolve()!=Path(manifest['site']).resolve():
        raise ValueError('Recovery must use the exact prior static build directory')
    jobs=plan(prior,manifest)
    if args.max_jobs is not None:
        if args.max_jobs<1: raise ValueError('max-jobs must be positive')
        jobs=jobs[:args.max_jobs]
    if args.plan_only:
        print(json.dumps(dict(identity=prior['identity'],jobs=jobs),indent=2))
        return
    out=args.out.resolve()
    out.mkdir(parents=True,exist_ok=False)
    report=dict(identity=prior['identity'],priorManifests=[str(p) for p in paths],jobs=jobs,results=[])
    def checkpoint():
        (out/'recovery-progress.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
    checkpoint()
    new_paths=[]
    for i,job in enumerate(jobs):
        target=out/(f'{i:02d}-'+job['viewport']+'-'+job['theme']+'-'+job['page']+'-'+(job['demo'] or 'all'))
        cmd=['node','--experimental-strip-types',str(HERE/'reference_docs_capture.mjs'),
             '--site',str(args.site.resolve()),'--out',str(target),'--page',job['page'],
             '--viewport',job['viewport'],'--theme',job['theme'],'--assets',manifest['assetMode'],
             '--timeout-seconds',str(args.timeout_seconds),'--max-mib','128']
        if manifest['expanded']:cmd.append('--expanded')
        if args.hardware:cmd.append('--hardware')
        if job['demo']:cmd.extend(['--demo',job['demo']])
        record=dict(job=job,command=cmd,status='running')
        report['results'].append(record)
        checkpoint()
        print(f'[{i+1}/{len(jobs)}] {job}',flush=True)
        with (out/(target.name+'.log')).open('xb') as log:
            result=subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,check=False)
        record['exitCode']=result.returncode
        p=target/'manifest.json'
        if not p.is_file():
            record['status']='manifest-missing';checkpoint();break
        m=json.loads(p.read_bytes())
        if m.get('build')!=manifest['build'] or m.get('pin')!=manifest['pin']:
            record['status']='identity-mismatch';checkpoint();break
        custody=verify(p)
        record['custody']=custody
        record['status']=m['status']
        checkpoint()
        if not custody['custodyVerified'] or m.get('profileCleanup'):
            # Don't start another browser when prior cleanup is unconfirmed.
            break
        new_paths.append(p)
    combined=merge(paths+new_paths,themes,views)
    (out/'coverage-index.json').write_text(json.dumps(combined,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:v for k,v in combined.items() if k not in ('routes','placements','runs')},indent=2))
    raise SystemExit(0 if combined['coverageComplete'] else 1)


if __name__=='__main__':main()
