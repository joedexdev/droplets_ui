"""Synthetic contract tests; no browser or runtime acceptance implied."""
import copy
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from run_catalog_matrix import (sha, verify_cohort, duration_plan, check_runner_deadline,
                                run_owned, COHORT_NAMES)


class CohortContract(unittest.TestCase):
    def test_requires_actual_report_scope_and_every_witness(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            identity_path = root/'identity.json'
            tree = root/'tree.json'
            identity_path.write_text('identity')
            tree.write_text('tree')
            identity = {'sourceDigest': 'a'*64,'files':{}}
            pages = [dict(slug=f'p{i}',guide=i<4,hero=None if i<4 else f'd{i}',variants=[]) for i in range(25)]
            pages.append(dict(slug='flutter-range',guide=False,hero=None,variants=[]))
            for p in pages:
                if not p['guide']:
                    p.update(heroAsset='lib/'+p['slug']+'.dart',heroSha256='b'*64)
                    identity['files']['example/'+p['heroAsset']]=p['heroSha256']
            for i in range(55):
                demo=f'd{i%54}'
                asset=f'lib/{demo}.dart'
                pages[4+i%21]['variants'].append(dict(demo=demo,asset=asset,sha256='c'*64))
                identity['files']['example/'+asset]='c'*64
            prefixes = [f'hero-{p["slug"]}' for p in pages if not p['guide']]
            prefixes += [f'variant-{p["slug"]}-{v["demo"]}' for p in pages for v in p['variants']]
            report = dict(scope='catalog',viewport='desktop',catalogTheme='light',build=str(root),
                          sourceIdentity=dict(sourceDigest=identity['sourceDigest'],sha256=sha(identity_path)),
                          buildTree=dict(sha256=sha(tree)),catalogManifest={'pages':pages},
                          screenshots={f'desktop-{k}':{} for k in prefixes+[f'page-{p["slug"]}' for p in pages]},
                          steps=[{'name':f'Catalog {kind} {p["slug"]}','status':'passed'}
                                 for p in pages for kind in ('page','return')]+[
                                 {'name':f'Catalog variant {p["slug"]}/{v["demo"]}','status':'passed'}
                                 for p in pages for v in p['variants']],
                          errors=[],blockedExternal=[],status='passed',completedUtc='synthetic',
                          catalogInteractions=[dict(prefix=k,viewport='desktop',status='state-witnessed') for k in prefixes],
                          catalogCodeCopies=[dict(viewport='desktop',name=f'code-{p["slug"]}-{v["demo"]}')
                                             for p in pages for v in p['variants']],
                          catalogGuides=[dict(viewport='desktop',page=p['slug']) for p in pages if p['guide']],
                          catalogReturns=[dict(viewport='desktop',page=p['slug'],demo=v['demo'])
                                          for p in pages for v in p['variants']])
            inventory={'pages':pages[:-1], 'variants':[dict(reference=f'src/d{i}.tsx',
                       flutter=f'lib/d{i}.dart',flutterSha256='c'*64) for i in range(54)]}
            def check(r):
                return verify_cohort(r,'desktop','light',identity,root,identity_path,tree,inventory)
            self.assertTrue(check(report)['completeCapture'])
            self.assertEqual(check(report)['interactionPlacementsObserved'],77)
            for mutation in (
                lambda r:r.update(catalogTheme='dark'),
                lambda r:r['sourceIdentity'].update(sha256='bad'),
                lambda r:r['screenshots'].pop('desktop-page-p0'),
                lambda r:r['catalogInteractions'].pop(),
                lambda r:r['catalogInteractions'][0].update(status='partial'),
                lambda r:r['catalogInteractions'][0].update(status='running'),
                lambda r:r['catalogInteractions'].append(r['catalogInteractions'][0]),
                lambda r:r['catalogCodeCopies'].pop(),
                lambda r:r['catalogReturns'].pop(),
                lambda r:r['catalogManifest']['pages'][4]['variants'][0].update(asset='unexpected.dart'),
                lambda r:r['catalogGuides'].pop(),
                lambda r:r['catalogGuides'][0].update(page='unplanned'),
                lambda r:r['steps'].pop(),
                lambda r:r['steps'][0].update(status='failed'),
                lambda r:r.pop('completedUtc'),
                lambda r:r.update(cleanupFailure='owned process'),
            ):
                bad=copy.deepcopy(report)
                mutation(bad)
                with self.assertRaises(ValueError):
                    check(bad)
            partial=copy.deepcopy(report)
            partial.update(status='partial')
            partial['screenshots'].pop('desktop-page-p0')
            self.assertFalse(check(partial)['completeCapture'])


class SupervisorContract(unittest.TestCase):
    def test_bounded_explicit_duration_overrides(self):
        plan = duration_plan(1800, ['mobile-dark=3600', 'mobile-light=3000'], COHORT_NAMES)
        self.assertEqual(plan, dict(zip(COHORT_NAMES, [1800, 3600, 1800, 3000])))
        for override in ('mobile-dark=3601', 'mobile-dark=0', 'mobile-dark=1.5',
                         'mobile-dark=abc', 'desktop-light=1200'):
            with self.assertRaises(ValueError):
                duration_plan(1800, [override], ['mobile-dark'])
        with self.assertRaises(ValueError):
            duration_plan(1800, ['mobile-dark=2400', 'mobile-dark=3000'], ['mobile-dark'])
        with self.assertRaises(ValueError):
            duration_plan(1800, [], ['mobile-dark', 'mobile-dark'])

    def test_never_bypass_frozen_runner_cap(self):
        with tempfile.TemporaryDirectory() as tmp:
            runner = Path(tmp)/'runner.mjs'
            runner.write_text("if (seconds > (scope === 'catalog' ? 1800 : 180)) throw Error();")
            check_runner_deadline(runner, {'mobile-dark':1800})
            with self.assertRaises(ValueError):
                check_runner_deadline(runner, {'mobile-dark':3600})
            runner.write_text("if (seconds > (scope === 'catalog' ? 3600 : 180)) throw Error();")
            check_runner_deadline(runner, {'mobile-dark':3600})
            runner.write_text('unknown guard')
            with self.assertRaises(ValueError):
                check_runner_deadline(runner, {'mobile-dark':1800})

    def test_owned_normal_exit_and_watchdog_stop(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            row = {}
            with (root/'normal.log').open('wb') as log:
                code = run_owned([sys.executable, '-c', 'raise SystemExit(7)'],
                                 cwd=root, env=None, log=log, seconds=5, row=row)
            self.assertEqual(code, 7)
            self.assertGreater(row['ownedRunnerPid'], 0)
            row = {}
            # Short watchdog for synthetic owned Python process only.
            with patch('run_catalog_matrix.CLEANUP_GRACE_SECONDS', 0):
                with (root/'timeout.log').open('wb') as log:
                    with self.assertRaises(subprocess.TimeoutExpired):
                        run_owned([sys.executable, '-c', 'import time; time.sleep(30)'],
                                  cwd=root, env=None, log=log, seconds=.2, row=row)
            self.assertTrue(row['watchdogExpired'])
            self.assertIsNotNone(row['exitCode'])
            self.assertFalse(row['supervisorCleanup']['descendantExitVerified'])


if __name__ == '__main__':
    unittest.main()
