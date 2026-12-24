#!/usr/bin/env python3
"""Run the actual, immutable docs release through all four catalog cohorts.

One owned browser runner at a time. Retain failed attempts and actual exit
codes; never combine screenshots from different builds or infer optical pass.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[2]
PIN = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86'
SDK = {'frameworkRevision': 'fd84ba6db81a704a5cc59ea539c3ecc244c930b3',
       'engineRevision': '9cd60c2018612c4602571f959abc20236181c996',
       'dartSdkVersion': '3.14.4'}
COHORTS = [('desktop', 'light'), ('mobile', 'dark'),
           ('desktop', 'dark'), ('mobile', 'light')]
COHORT_NAMES = [f'{v}-{t}' for v, t in COHORTS]
MAX_COHORT_SECONDS = 3600
# The runner owns normal browser cleanup and final report publication. This
# outer watchdog is not a replacement for its functional deadline.
CLEANUP_GRACE_SECONDS = 120
INTERACTION_STATUSES = {'state-witnessed', 'static-not-interactive',
                        'input-not-applicable', 'input-recorded',
                        'motion-recorded', 'reduced-motion-witnessed'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read(path):
    return json.loads(Path(path).read_text(encoding='utf-8-sig'))


def sha(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def now():
    return datetime.now(timezone.utc).isoformat()


def duration_plan(default, overrides, selected):
    require(5 <= default <= MAX_COHORT_SECONDS, 'Invalid cohort deadline')
    require(len(selected) == len(set(selected)), 'Duplicate selected cohort')
    plan = {name: default for name in COHORT_NAMES if name in selected}
    require(plan and set(plan) == set(selected), 'Invalid selected cohorts')
    seen = set()
    for raw in overrides:
        name, sep, value = raw.partition('=')
        require(sep and name in plan and name not in seen and value.isascii()
                and value.isdecimal(), f'Invalid or duplicate cohort timeout: {raw}')
        seconds = int(value)
        require(5 <= seconds <= MAX_COHORT_SECONDS, f'Invalid cohort timeout: {raw}')
        plan[name] = seconds
        seen.add(name)
    return plan


def check_runner_deadline(runner, durations):
    # Never patch or bypass a frozen runner's own cap. Recognize its explicit
    # guard before allowing a longer cohort, otherwise fail closed.
    source = runner.read_text(encoding='utf-8-sig')
    caps = re.findall(r"scope\s*===\s*['\"]catalog['\"]\s*\?\s*(\d+)\s*:\s*180\b", source)
    require(len(caps) == 1 and max(durations.values()) <= int(caps[0]),
            'Frozen runner does not support requested cohort deadline')


def terminate_owned_runner(process):
    # Only target the live root that this supervisor spawned, never a PID
    # taken from a report or a process-name search. Windows tree termination
    # is best effort; a watchdog hit is fatal even if the root exits.
    cleanup = {'rootPid': process.pid, 'treeExitCode': None,
               'rootExitCode': process.poll(), 'descendantExitVerified': False}
    if process.poll() is None:
        try:
            if os.name == 'nt':
                killed = subprocess.run(['taskkill.exe', '/PID', str(process.pid), '/T', '/F'],
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                        timeout=15, check=False)
                cleanup['treeExitCode'] = killed.returncode
        except (OSError, subprocess.TimeoutExpired) as exc:
            cleanup['treeCleanupError'] = str(exc)
        if process.poll() is None:
            try:
                process.kill()
            except OSError as exc:
                cleanup['rootKillError'] = str(exc)
        try:
            process.wait(timeout=15)
        except subprocess.TimeoutExpired:
            cleanup['rootWaitTimedOut'] = True
    cleanup['rootExitCode'] = process.poll()
    return cleanup


def run_owned(argv, *, cwd, env, log, seconds, row, checkpoint=None):
    process = subprocess.Popen(argv, cwd=cwd, env=env, stdout=log,
                               stderr=subprocess.STDOUT)
    row['ownedRunnerPid'] = process.pid
    try:
        if checkpoint is not None:
            checkpoint()
        return process.wait(timeout=seconds + CLEANUP_GRACE_SECONDS)
    except BaseException as exc:
        row['watchdogExpired'] = isinstance(exc, subprocess.TimeoutExpired)
        row['supervisorCleanup'] = terminate_owned_runner(process)
        row['exitCode'] = process.poll()
        raise


def check_member(root, relative, expected):
    path = root / relative
    require(path.is_file() and path.resolve().is_relative_to(root),
            f'Missing or escaped member: {path}')
    require(sha(path) == expected, f'Member changed: {path}')


def verify_inputs(snapshot, validation):
    snapshot, validation = snapshot.resolve(), validation.resolve()
    identity_path = snapshot / 'source-identity.json'
    identity, report = read(identity_path), read(validation)
    package = (snapshot / 'liquidglass_ui').resolve()
    files = identity['files']
    require(identity['pin'] == report['pin'] == PIN and
            identity['sourceDigest'] == report['sourceDigest'] and
            Path(identity['staged']).resolve() == package and
            Path(report['snapshot']).resolve() == snapshot and
            identity['includesValidation'] is True,
            'Source identity/validation scope mismatch')
    require(len(files) == identity['sourceCount'] and
            hashlib.sha256(json.dumps(files, sort_keys=True,
                                      separators=(',', ':')).encode()).hexdigest()
            == identity['sourceDigest'], 'Source manifest digest mismatch')
    for name, digest in files.items():
        check_member(package, name, digest)
    require(all(report['sdk'].get(k) == v for k, v in SDK.items()),
            'Validation SDK is not pinned')
    require(report.get('finishedUtc') and report.get('status') != 'running',
            'Validation is not finished')
    # The docs gate can be independent of an unrelated test failure. It
    # still needs a successful actual release build and dependency custody.
    steps = {s['name']: s for s in report['steps']}
    require(len(steps) == len(report['steps']), 'Duplicate validation steps')
    for name in ('docs-release', 'dependency-after-build'):
        step = steps[name]
        require(step['exitCode'] == 0 and sha(step['log']) == step['sha256'],
                f'Unverified prerequisite: {name}')
    custody = report['dependencyCustody']
    require(isinstance(custody, dict), 'No verified dependency custody')
    before_name = 'dependency-before-native.json' if (
        validation.parent / 'dependency-before-native.json').is_file() else 'dependency-before-build.json'
    for name, field in ((before_name, 'beforeSha256'),
                        ('dependency-after-build.json', 'afterSha256'),
                        ('dependency-after-build-transition.json', 'transitionSha256')):
        require(sha(validation.parent / name).lower() == custody[field].lower(),
                f'Dependency custody changed: {name}')
    tree_path = validation.parent / 'docs-build-tree.json'
    tree = read(tree_path)
    build = package / 'example/build/docs-web'
    require(Path(tree['build']).resolve() == build.resolve() and
            tree['sourceDigest'] == identity['sourceDigest'], 'Build identity mismatch')
    names = {p.relative_to(build).as_posix() for p in build.rglob('*') if p.is_file()}
    require(names == set(tree['files']), 'Release membership changed')
    for name, member in tree['files'].items():
        check_member(build, name, member['sha256'])
        require((build / name).stat().st_size == member['bytes'], 'Release size changed')
    return identity, identity_path, build, tree_path


def verify_cohort(report, view, theme, identity, build, identity_path, tree_path, inventory):
    require(report['scope'] == 'catalog' and report['viewport'] == view and
            report['catalogTheme'] == theme and Path(report['build']).resolve() == build.resolve(),
            'Actual cohort does not match planned identity')
    require(report['sourceIdentity']['sourceDigest'] == identity['sourceDigest'] and
            report['sourceIdentity']['sha256'] == sha(identity_path) and
            report['buildTree']['sha256'] == sha(tree_path), 'Cohort custody mismatch')
    manifest = report['catalogManifest']
    expected_pages = {p['slug']:p['hero'] for p in inventory['pages']}
    expected_pages['flutter-range'] = None
    expected = set(expected_pages)
    require({p['slug'] for p in manifest['pages']} == expected and
            len(manifest['pages']) == 26 and
            sum(len(p['variants']) for p in manifest['pages']) == 55,
            'Incomplete planned route/placement scope')
    expected_mapping = {Path(v['reference']).stem:(v['flutter'],v['flutterSha256'])
                        for v in inventory['variants']}
    actual_mapping = {}
    placements = set()
    for p in manifest['pages']:
        require(p['hero'] == expected_pages[p['slug']] and
                p['guide'] == (p['hero'] is None and p['slug'] != 'flutter-range'),
                'Unexpected hero/guide identity')
        if not p['guide']:
            require(identity['files'].get('example/'+p['heroAsset']) == p['heroSha256'],
                    'Hero source identity mismatch')
        for v in p['variants']:
            placement = (p['slug'],v['demo'])
            binding = (v['asset'],v['sha256'])
            require(placement not in placements and expected_mapping.get(v['demo']) == binding and
                    identity['files'].get('example/'+v['asset']) == v['sha256'],
                    'Unexpected or duplicate variant placement/source')
            placements.add(placement)
            actual_mapping[v['demo']] = binding
    require(len(expected_mapping) == 54 and actual_mapping == expected_mapping and len(placements) == 55,
            'Incomplete exact variant inventory')
    shots = report['screenshots']
    expected_routes = [f'{view}-page-{p["slug"]}' for p in manifest['pages']]
    expected_variants = [f'{view}-variant-{p["slug"]}-{v["demo"]}'
                         for p in manifest['pages'] for v in p['variants']]
    expected_heroes = [f'{view}-hero-{p["slug"]}' for p in manifest['pages'] if not p['guide']]
    result = dict(routesCaptured=sum(k in shots for k in expected_routes), routesExpected=26,
                  placementsCaptured=sum(k in shots for k in expected_variants), placementsExpected=55,
                  heroesCaptured=sum(k in shots for k in expected_heroes), heroesExpected=22,
                  passingSteps=sum(s['status'] == 'passed' for s in report['steps']),
                  failures=report.get('catalogFailures', []), status=report['status'])
    interaction_rows = [i for i in report.get('catalogInteractions', []) if i.get('viewport') == view]
    interaction_prefixes = {i['prefix'] for i in interaction_rows
                            if i.get('status') in INTERACTION_STATUSES}
    expected_interactions = {k.removeprefix(view+'-') for k in expected_variants+expected_heroes}
    result['interactionPlacementsObserved'] = len(interaction_prefixes & expected_interactions)
    result['interactionPlacementsExpected'] = 77
    code_rows = [c for c in report.get('catalogCodeCopies', []) if c.get('viewport') == view]
    code_names = {c['name'] for c in code_rows}
    expected_code = {f'code-{p["slug"]}-{v["demo"]}' for p in manifest['pages'] for v in p['variants']}
    result['codeCopiesObserved'] = len(code_names & expected_code)
    result['codeCopiesExpected'] = 55
    guide_rows = [g for g in report.get('catalogGuides', []) if g.get('viewport') == view]
    expected_guides = {p['slug'] for p in manifest['pages'] if p['guide']}
    guides = {g['page'] for g in guide_rows}
    result['guidesObserved'] = len(guides & expected_guides)
    return_rows = [r for r in report.get('catalogReturns', []) if r.get('viewport') == view]
    returned = {(r['page'],r['demo']) for r in return_rows}
    result['variantReturnsObserved'] = len(returned & placements)
    result['variantReturnsExpected'] = 55
    expected_steps = {f'Catalog page {p["slug"]}' for p in manifest['pages']}
    expected_steps |= {f'Catalog return {p["slug"]}' for p in manifest['pages']}
    expected_steps |= {f'Catalog variant {p["slug"]}/{v["demo"]}'
                       for p in manifest['pages'] for v in p['variants']}
    passed_steps = {s.get('name') for s in report['steps'] if s['status'] == 'passed'}
    result['requiredNavigationStepsObserved'] = len(passed_steps & expected_steps)
    result['requiredNavigationStepsExpected'] = len(expected_steps)
    result['completeCapture'] = all(result[a] == result[b] for a, b in (
        ('routesCaptured', 'routesExpected'), ('placementsCaptured', 'placementsExpected'),
        ('heroesCaptured', 'heroesExpected')))
    if report['status'] == 'passed':
        require(report.get('completedUtc') and result['completeCapture'] and not report['errors'] and
                not report['blockedExternal'] and not result['failures'] and
                not report.get('cleanupFailure') and
                all(s['status'] == 'passed' for s in report['steps']) and
                expected_steps <= passed_steps and len(expected_steps) == 107 and
                len(expected_interactions) == len(interaction_rows) == 77 and
                interaction_prefixes == expected_interactions and
                len(expected_code) == len(code_rows) == 55 and code_names == expected_code and
                len(return_rows) == 55 and returned == placements and
                len(expected_guides) == len(guide_rows) == 4 and guides == expected_guides,
                'Passing cohort lacks complete actual evidence')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--snapshot', type=Path, required=True)
    parser.add_argument('--validation', type=Path, required=True)
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--chrome', type=Path, required=True)
    parser.add_argument('--cohort', choices=[f'{v}-{t}' for v,t in COHORTS], action='append')
    parser.add_argument('--timeout-seconds', type=int, default=1800)
    parser.add_argument('--cohort-timeout', metavar='COHORT=SECONDS', action='append', default=[],
                        help='Override only the selected cohort global deadline (5–3600; frozen runner must support it)')
    parser.add_argument('--catalog-scroll-diagnostics', action='store_true',
                        help='Forward the frozen runner read-only scroll diagnostics switch')
    args = parser.parse_args()
    out = args.out.resolve()
    require(os.name == 'nt' and out.drive.upper() == 'D:' and
            args.snapshot.resolve().drive.upper() == 'D:' and not out.exists(),
            'Use a new isolated D: evidence directory')
    require(not out.is_relative_to(args.snapshot.resolve()), 'Evidence inside snapshot')
    durations = duration_plan(args.timeout_seconds, args.cohort_timeout, args.cohort or COHORT_NAMES)
    require(args.chrome.is_file(), 'Chrome executable missing')
    node = shutil.which('node.exe')
    require(node, 'Node is unavailable')
    identity, identity_path, build, tree_path = verify_inputs(args.snapshot,args.validation)
    runner = build.parents[1] / 'tool/browser_release_smoke.mjs'
    require(runner.is_file(), 'Frozen browser runner missing')
    check_runner_deadline(runner, durations)
    if args.catalog_scroll_diagnostics:
        require("'--catalog-scroll-diagnostics'" in runner.read_text(encoding='utf-8-sig'),
                'Frozen runner does not support scroll diagnostics')
    out.mkdir(parents=True, exist_ok=False)
    temp = out / 'temp'
    temp.mkdir()
    env = dict(os.environ, TEMP=str(temp), TMP=str(temp))
    inventory_path = out / 'inventory.json'
    subprocess.run([sys.executable, '-B', str(ROOT/'tool/audit_catalog_inventory.py'),
                    '--source-identity', str(identity_path), '--out', str(inventory_path)],
                   cwd=ROOT, env=env, check=True)
    inventory = read(inventory_path)
    cohorts = [(v,t) for v,t in COHORTS if f'{v}-{t}' in durations]
    index = dict(status='running', startedUtc=now(), sourceDigest=identity['sourceDigest'],
                 sourceIdentitySha256=sha(identity_path), validationSha256=sha(args.validation),
                 buildTreeSha256=sha(tree_path), inventorySha256=sha(inventory_path),
                 nodeSha256=sha(node), chromeSha256=sha(args.chrome), runnerSha256=sha(runner),
                 plan=[f'{v}-{t}' for v,t in cohorts], cohorts=[], rankingAllowed=False,
                 fullMatrixRequested=len(cohorts)==len(COHORTS), cohortTimeoutSeconds=durations,
                 supervisorCleanupGraceSeconds=CLEANUP_GRACE_SECONDS,
                 catalogScrollDiagnostics=args.catalog_scroll_diagnostics,
                 limitation='Actual scoped browser interactions and capture coverage only; no matched optical or motion acceptance.')
    def checkpoint():
        (out/'matrix.json').write_text(json.dumps(index,indent=2)+'\n',encoding='utf-8')
    checkpoint()
    try:
        for view, theme in cohorts:
            name = f'{view}-{theme}'
            seconds = durations[name]
            result_path = out/name
            argv = [node,str(runner),'--build',str(build),'--source-root',str(build.parents[1]),
                    '--source-identity',str(identity_path),'--build-tree',str(tree_path),
                    '--out',str(result_path),'--chrome',str(args.chrome.resolve()),
                    '--viewport',view,'--scope','catalog','--catalog-theme',theme,
                    '--catalog-manifest',str(inventory_path),'--catalog-continue','--catalog-code','--catalog-interactions',
                    '--timeout-seconds',str(seconds),'--hardware']
            if args.catalog_scroll_diagnostics:
                argv.append('--catalog-scroll-diagnostics')
            row = dict(name=name,argv=argv,startedUtc=now(),exitCode=None,
                       timeoutSeconds=seconds,supervisorTimeoutSeconds=seconds+CLEANUP_GRACE_SECONDS)
            index['cohorts'].append(row)
            checkpoint()
            print('[catalog matrix]', name, flush=True)
            try:
                with (out/f'{name}.log').open('xb') as log:
                    row['exitCode'] = run_owned(argv,cwd=ROOT,env=env,log=log,seconds=seconds,
                                                row=row,checkpoint=checkpoint)
            except BaseException:
                row['status'] = 'supervisor-aborted'
                raise
            finally:
                row['finishedUtc'] = now()
                if (out/f'{name}.log').is_file():
                    row['logSha256'] = sha(out/f'{name}.log')
                retained_report = result_path/'report.json'
                if retained_report.is_file():
                    row.update(report=str(retained_report),reportSha256=sha(retained_report))
                checkpoint()
            report_path = result_path/'report.json'
            if report_path.is_file():
                report = read(report_path)
                row.update(report=str(report_path),reportSha256=sha(report_path))
                try:
                    row.update(verify_cohort(report,view,theme,identity,build,identity_path,tree_path,inventory))
                except (KeyError,ValueError) as exc:
                    row.update(status='invalid-or-incomplete',verificationError=str(exc))
                checkpoint()
                require(report.get('completedUtc') and not report.get('cleanupFailure'),
                        'Owned browser cleanup not finalized or failed; stop matrix')
                require(report.get('timeoutSeconds') == seconds and report.get('runnerSha256') == index['runnerSha256'],
                        'Runner deadline or identity mismatch; stop matrix')
                require(report['status'] in {'passed','partial','failed'} and
                        (row['exitCode'] == 0) == (report['status'] == 'passed'), 'Runner exit/status mismatch')
            else:
                row['status']='missing-report'
                checkpoint()
                raise ValueError('Runner produced no report; cannot verify browser cleanup')
            print(name, row['status'], row.get('routesCaptured'),row.get('placementsCaptured'),flush=True)
        verify_inputs(args.snapshot,args.validation)
        require(sha(args.validation)==index['validationSha256'] and sha(tree_path)==index['buildTreeSha256']
                and sha(identity_path)==index['sourceIdentitySha256'] and sha(inventory_path)==index['inventorySha256']
                and sha(node)==index['nodeSha256'] and sha(args.chrome)==index['chromeSha256'], 'Matrix inputs changed')
        passed = len(index['cohorts']) == len(cohorts) and all(r['status']=='passed' and r['exitCode']==0
                         for r in index['cohorts'])
        index['status'] = ('passed-functional-matrix' if index['fullMatrixRequested'] else
                           'passed-functional-cohort-scope') if passed else 'partial-functional-matrix'
    except BaseException as exc:
        index.update(status='failed',error=str(exc))
        raise
    finally:
        index['finishedUtc']=now()
        checkpoint()
    return 0 if index['status'] in {'passed-functional-matrix','passed-functional-cohort-scope'} else 1


if __name__ == '__main__':
    sys.exit(main())
