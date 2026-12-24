"""Sustained native B13 arms from an already retained diagnostic Profile build.

Run serially with run_b13_matrix.ps1 (web). No build, dependency resolution,
ranking, GPU-time estimate, or fabricated presentation metric is performed.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import sys
import re
from datetime import datetime, timezone
from PIL import __version__ as pillow_version

from compare_fixture_phases import PIN, FRAGMENT, PHASES, distance, read_image


def require(value, message):
    if not value:
        raise ValueError(message)


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def now():
    return datetime.now(timezone.utc).isoformat()


def plain(path):
    path = path.absolute()
    for part in (path, *path.parents):
        if part.exists() or part.is_symlink():
            require(not part.is_symlink() and not getattr(part.lstat(), 'st_file_attributes', 0) & 1024,
                    f'Reparse point: {part}')
    return path.resolve()


def inventory(root):
    root = plain(root)
    require(root.is_dir(), f'Missing inventory root: {root}')
    return {p.relative_to(root).as_posix(): {'bytes': p.stat().st_size, 'sha256': sha(p)}
            for p in sorted(root.rglob('*')) if plain(p).is_file()}


def relative_member(name):
    name = name.replace('\\', '/')
    require(all(p not in ('', '.', '..') for p in name.split('/'))
            and ':' not in name and not PurePosixPath(name).is_absolute(),
            'Invalid retained manifest member')
    return name


def member(root, name):
    root = plain(root)
    path = plain(root/relative_member(name))
    require(path.is_relative_to(root), f'Escaping manifest member: {name}')
    return path


def file_record(path):
    path = plain(path)
    require(path.is_file(), f'Missing evidence file: {path}')
    return {'bytes': path.stat().st_size, 'sha256': sha(path)}


def recorded(rows):
    result = {}
    seen = set()
    for row in rows:
        name = relative_member(row['Path'])
        require(name.casefold() not in seen and type(row['Bytes']) is int
                and row['Bytes'] >= 0 and re.fullmatch('[0-9a-f]{64}', row['SHA256']),
                'Invalid or duplicate retained manifest member')
        seen.add(name.casefold())
        result[name] = {'bytes': row['Bytes'], 'sha256': row['SHA256']}
    return result


def verify_tree(root, rows):
    require(inventory(root) == recorded(rows), f'Retained tree changed: {root}')


def verify_source(identity):
    files = identity['files']
    require(identity['includesValidation'] is True
            and re.fullmatch('[0-9a-f]{40}', identity['mainHead'])
            and len(files) == identity['sourceCount'] == len({x.casefold() for x in files})
            and hashlib.sha256(json.dumps(files, sort_keys=True,
                separators=(',', ':')).encode()).hexdigest() == identity['sourceDigest'],
            'Bad validation source identity')
    require(identity['originalExampleLock'] == files['example/pubspec.lock'],
            'Wrong source lock identity')
    root = plain(Path(identity['staged']))
    for name, digest in files.items():
        require(name == relative_member(name) and re.fullmatch('[0-9a-f]{64}', digest)
                and sha(member(root, name)) == digest, f'Changed authored source: {name}')
    for folder in ('lib','shaders','test','example/lib','example/assets','example/shaders',
                   'example/web','example/test','example/integration_test','example/windows/runner','example/tool'):
        for p in (root/folder).rglob('*'):
            plain(p)
            if p.is_file():
                require(p.relative_to(root).as_posix() in files, f'Unexpected authored source: {p}')
    return root


def verify_external(batch, config, *, current=False):
    # These are B01's actual historical manifests. Never substitute current
    # PATH executables or a newly resolved package set for the build inputs.
    roots = read(batch/'resolved-package-roots.json')
    packages = {r['Name']: r['Root'] for r in roots}
    require(len(packages) == len(roots) and packages.get('liquidglass_ui') == '<local-package>'
            and packages.get('liquidglass_ui_example') == '<local-example>', 'Invalid resolved package roots')
    grouped = {}
    for row in read(batch/'resolved-dependency-hashes.json'):
        name = row['Package']
        require(name in packages and packages[name] == row['Root']
                and Path(row['Root']).is_absolute(), 'Invalid resolved dependency root')
        grouped.setdefault(name, []).append(row)
    require(set(grouped) == set(packages)-{'liquidglass_ui','liquidglass_ui_example'},
            'Incomplete resolved external package inventory')
    tools = read(batch/'external-tool-hashes.json')
    seen = set()
    for row in tools:
        p = Path(row['Path'])
        require(p.is_absolute() and str(p).casefold() not in seen
                and type(row['Bytes']) is int and row['Bytes'] > 0
                and re.fullmatch('[0-9a-f]{64}', row['SHA256']), 'Invalid retained tool row')
        seen.add(str(p).casefold())
    sdk = Path(config['flutterRoot'])
    required = [sdk/'bin/flutter.bat', sdk/'bin/cache/dart-sdk/bin/dart.exe',
                sdk/'bin/cache/flutter_tools.snapshot',
                sdk/'bin/cache/artifacts/engine/windows-x64-profile/gen_snapshot.exe',
                sdk/'bin/cache/artifacts/engine/windows-x64-profile/flutter_windows.dll',
                sdk/'bin/cache/artifacts/engine/windows-x64/impellerc.exe']
    require(all(str(p).casefold() in seen for p in required), 'Incomplete retained SDK tool custody')
    configured = read(batch/'configured-native-tools.json')
    require(len(configured)==4 and all(str(Path(p)).casefold() in seen for p in configured),
            'Configured native build tools not bound to retained tool hashes')
    require(Path(packages['flutter']) == sdk/'packages/flutter'
            and Path(packages['sky_engine']) == sdk/'bin/cache/pkg/sky_engine',
            'Wrong retained SDK package roots')
    for name, rows in grouped.items():
        expected = recorded(rows)
        if current:
            require(inventory(Path(packages[name])) == expected,
                    f'Current external dependency differs from retained build: {name}')
    if current:
        for row in tools:
            require(file_record(Path(row['Path'])) ==
                    {'bytes':row['Bytes'],'sha256':row['SHA256']},
                    f'Current external tool differs: {row["Path"]}')
    return {'scope': 'actual current external byte recheck' if current else
            'historical retained B01 external inventories only; current external bytes not asserted',
            'packages':len(grouped),'tools':len(tools)}


def verify_build(batch, identity_path, *, current_external=False, expected_evidence=None):
    batch, identity_path = plain(batch), plain(identity_path)
    if expected_evidence is not None:
        require(sha(batch/'evidence-hashes.json') == expected_evidence,
                'B01 evidence manifest replaced')
    retained = recorded(read(batch/'evidence-hashes.json'))
    for name in ('run-config.json', 'batch-status.json', 'profile-bundle-hashes.json',
                 'expected-source-identity.json', 'staged-source-identity.json',
                 'build.log', 'input-hashes.json', 'resolved-dependency-hashes.json',
                 'flutter-version.json', 'external-tool-hashes.json',
                 'resolved-package-roots.json','staged-generated-input-hashes.json',
                 'reference-resolution-input-hashes.json','configured-native-tools.json',
                 'staged-CMakeCache.txt','staged-CMakeCXXCompiler.cmake','offline-pub.log'):
        require(retained[name] == file_record(member(batch,name)),
                f'Build evidence changed: {name}')
    config = read(batch/'run-config.json')
    sdk = read(batch/'flutter-version.json')
    require(sdk['frameworkVersion']=='3.50.4' and sdk['dartSdkVersion']=='3.14.4'
            and sdk['frameworkRevision']=='fd84ba6db81a704a5cc59ea539c3ecc244c930b3'
            and sdk['engineRevision']=='9cd60c2018612c4602571f959abc20236181c996'
            and Path(sdk['flutterRoot']) == Path(config['flutterRoot']),
            'Retained build SDK differs from pinned SDK')
    require(config['isolatedD'] and config['buildMode'] == 'profile' and config['diagnosticsEnabled']
            and config['motion'] == 'static' and not config['screenOnly']
            and config['buildTarget'] == 'lib/competitive_fixture_benchmark.dart',
            'Require the retained diagnostic B01 Profile build')
    identity = read(identity_path)
    original = read(batch/'expected-source-identity.json')
    copied = read(batch/'staged-source-identity.json')
    require(sha(identity_path) == sha(batch/'expected-source-identity.json'), 'Requested source identity differs')
    require(identity['pin'] == original['pin'] == copied['pin'] == PIN and
            identity['sourceDigest'] == original['sourceDigest'] == copied['sourceDigest'] and
            identity['files'] == copied['files'] and identity['mainHead'] == copied['mainHead']
            and copied['copiedFromIdentitySha256'] == sha(identity_path),
            'Build/source identity mismatch')
    original_root = verify_source(identity)
    copied_root = verify_source(copied)
    require(original_root == identity_path.parent/'liquidglass_ui'
            and copied_root == plain(Path(config['stagedSourceDirectory']))/'liquidglass_ui'
            and plain(Path(copied['source'])) == original_root
            and plain(Path(config['buildExample'])) == copied_root/'example'
            and plain(Path(config['resolutionExample'])) == original_root/'example',
            'Source/stage path mismatch')
    status = read(batch/'batch-status.json')
    require(status['fixture'] == config['fixture'] and status['motion'] == 'static'
            and status['status'] in ('completedPixelGates','pixelGateFailed','failed'),
            'Missing finalized B01 status')
    build_bytes = (batch/'build.log').read_bytes()
    build_text = build_bytes.decode('utf-16' if build_bytes.startswith((b'\xff\xfe',b'\xfe\xff'))
                                    else 'utf-8-sig',errors='replace')
    require(re.search(r'Built\s+[^\r\n]*runner[\\/]Profile[\\/]liquidglass_ui_example\.exe',build_text,re.I),
            'Missing actual successful Profile build log witness')
    for folder, manifest_name, original_dir in (
            ('input-snapshot','input-hashes.json',None),
            ('staged-generated-inputs','staged-generated-input-hashes.json',copied_root/'example'),
            ('reference-resolution-inputs','reference-resolution-input-hashes.json',original_root/'example')):
        rows = read(batch/manifest_name)
        verify_tree(batch/folder,rows)
        require({name[len(folder)+1:]:value for name,value in retained.items()
                 if name.startswith(folder+'/')} == recorded(rows),
                f'Conflicting retained tree manifests: {folder}')
        if original_dir is not None:
            for name, expected_row in recorded(rows).items():
                require(file_record(member(original_dir,name)) == expected_row,
                        f'Original generated input changed: {name}')
    verify_external(batch,config,current=current_external)
    bundle = plain(batch/'profile-bundle')
    expected = recorded(read(batch/'profile-bundle-hashes.json'))
    require(inventory(bundle) == expected, 'Profile bundle differs from retained build')
    require({name[len('profile-bundle/'):]:value for name,value in retained.items()
             if name.startswith('profile-bundle/')} == expected,
            'Conflicting retained profile bundle manifests')
    for name in ('liquidglass_ui_example.exe','flutter_windows.dll','data/app.so','data/icudtl.dat'):
        require(expected[name]['bytes'] > 0, f'Incomplete Profile bundle: {name}')
    manifest_path = plain(batch/'input-snapshot/reference/captures/manifest.json')
    manifest_member = 'input-snapshot/reference/captures/manifest.json'
    require(retained[manifest_member] == file_record(manifest_path), 'Changed retained fixture manifest')
    manifest = read(manifest_path)
    require(manifest['upstream']['commit'] == PIN and manifest['upstream']['fragmentSha256'] == FRAGMENT
            and manifest['upstream']['sourceSha256']=='039cdf773335016243c7db7e60faf7038e555878bd8b6f34295e9a280acbd680'
            and manifest['upstream']['vertexSha256']=='655c244ab7ccf501775f354df686e623d04b0ac274b3386472de7c127afe5227',
            'Wrong fixture pin')
    return identity, bundle, expected, manifest_path, manifest


def wrap_source(base, w, h, dpr, shift):
    stride, cut = w*4, shift*dpr*4
    return b''.join(base[y*stride+cut:(y+1)*stride]+base[y*stride:y*stride+cut] for y in range(h))


def validate_fixture(entry, fixture):
    dpr = 1 if fixture == 'edge-isolated-1x' else 2
    require(entry['id'] == fixture and type(entry['dpr']) is int and entry['dpr'] == dpr
            and entry['phase'] == 0 and entry['width'] == 320*dpr
            and entry['height'] == 224*dpr and len(entry['layers']) == 1,
            'Wrong phase-zero fixture dimensions')
    v = entry['layers'][0]['values']
    require(math.isfinite(v['uUnit']) and v['uUnit'] > 0
            and len(v['uCenter']) == len(v['uHalf']) == 2 and len(v['uCorners']) == 4
            and all(math.isfinite(x) for k in ('uCenter','uHalf','uCorners') for x in v[k])
            and min(v['uHalf']) > 0 and min(v['uCorners']) >= 0,
            'Invalid fixture geometry')
    unit = v['uUnit']/dpr
    require((v['uCenter'][0]-v['uHalf'][0])*unit >= 16
            and (v['uCenter'][0]+v['uHalf'][0])*unit <= 304
            and (v['uCenter'][1]-v['uHalf'][1])*unit >= 0
            and (v['uCenter'][1]+v['uHalf'][1])*unit <= 224,
            'Fixture motion leaves viewport')


def premultiplied(channel, alpha):
    # PNG encodes straight RGBA; this is a reconstruction, not the original
    # Flutter rawRgba bytes. Only opaque samples are exactly comparable.
    return (channel*alpha+127)//255


def png_witnesses(root, entry, base, report):
    w,h,dpr = entry['width'],entry['height'],entry['dpr']
    optical = report['crossArm'] == 'optical'
    rows=[]
    def phase_values(phase):
        v=dict(entry['layers'][0]['values'])
        v['uCenter']=list(v['uCenter'])
        v['uCenter'][0]+=16*math.sin(phase*math.pi/60)*dpr/v['uUnit']
        return v
    for pre in report['preflightPhases']:
        p=pre['phase']; v=phase_values(p)
        source, layer, comp=(read_image(root/f'phase-{p}-{kind}.png',(w,h)) for kind in ('source','layer','composite'))
        shift=(p*2)%320 if report['freshness']=='scroll' else 0
        require(source==wrap_source(base,w,h,dpr,shift),'Actual PNG source pixels differ')
        require(all(a==255 for a in source[3::4]) and all(a==255 for a in comp[3::4]), 'Source/composite must be opaque')
        changed=outside=outside_alpha=interior=0; inside_alpha=255
        for y in range(h):
            for x in range(w):
                d=distance((x+.5)/dpr,(y+.5)/dpr,v,dpr); i=(y*w+x)*4
                if d < -2/dpr:
                    interior+=1; inside_alpha=min(inside_alpha,layer[i+3])
                    changed+=sum(abs(source[i+c]-comp[i+c])>12 for c in range(3))
                elif d > 2/dpr:
                    outside_alpha=max(outside_alpha,layer[i+3])
                    outside=max(outside,*(abs(source[i+c]-comp[i+c]) for c in range(3)))
        require(interior>0 and outside<=1 and outside_alpha<=1 and
                (changed>100 and inside_alpha>=254 if optical else changed>0), 'Native PNG optical/alpha/exterior gate failed')
        actual=dict(changedInteriorChannels=changed,outsideMax=outside,outsideLayerAlphaMax=outside_alpha,
                    interiorLayerAlphaMin=inside_alpha)
        require(all(pre[k]==v for k,v in actual.items()),'Native app/PNG witness mismatch')
        rows.append(dict(phase=p,sourceExact=True,**actual))
    v=phase_values(17); a=read_image(root/'counterfactual-refraction.png',(w,h)); b=read_image(root/'counterfactual-zero-refraction.png',(w,h))
    maximum=changed=raw_max=raw_changed=0
    opaque=True; samples=0
    for y in range(h):
        for x in range(w):
            if distance((x+.5)/dpr,(y+.5)/dpr,v,dpr)>=-2/dpr: continue
            i=(y*w+x)*4
            samples+=1
            opaque=opaque and a[i+3]==b[i+3]==255
            for c in range(3):
                d=abs(a[i+c]-b[i+c]); maximum=max(maximum,d); changed+=d>3
                raw=abs(premultiplied(a[i+c],a[i+3])-premultiplied(b[i+c],b[i+3]))
                raw_max=max(raw_max,raw); raw_changed+=raw>3
    require(samples>0,'Empty native counterfactual interior')
    require(changed>100 and maximum>10 if optical else maximum<=1,'Native PNG counterfactual mismatch')
    cf=report['counterfactual']
    if opaque:
        require(changed==cf['interiorChangedChannelsOver3'] and maximum==cf['maximumInteriorDelta'],
                'Opaque app/PNG counterfactual differs')
    return {'phases':rows,'counterfactualStraightPng':{'changedInteriorChannelsOver3':changed,'maximumInteriorDelta':maximum},
            'counterfactualPremultipliedReconstruction':{'changedInteriorChannelsOver3':raw_changed,'maximumInteriorDelta':raw_max,
                'exactComparisonToApp':opaque,'appRawMetrics':cf,
                'scope':'Opaque samples exact; translucent reconstruction is not original rawRgba.'}}


def verify_stats(actual, values, label):
    values=sorted(values)
    require(bool(values), f'Missing timing samples: {label}')
    expected={'count':len(values),'mean':sum(values)/len(values),'max':values[-1]}
    for name,q in (('p50',.5),('p95',.95),('p99',.99)):
        expected[name]=values[math.ceil(len(values)*q)-1]
    require(set(actual)==set(expected) and all(
        math.isclose(actual[k],v,rel_tol=1e-12,abs_tol=1e-9) if k=='mean'
        else type(actual[k]) is int and actual[k]==v for k,v in expected.items()),
        f'Incorrect reconstructed timing summary: {label}')


def validate_report(r, entry, upstream, pid, exe, arm, freshness, seconds, warmup):
    require(r['schema']==1 and r['status']=='completed' and r['profile'] is True and r['web'] is False
            and r['release'] is False and r['rankingAllowed'] is False and r['diagnosticsEnabled'] is True
            and r['pid']==pid and Path(r['executable']).resolve()==exe,'Wrong native process/build mode')
    require(r['fixture']==entry['id'] and r['fixtureEntry']==entry and r['upstream']==upstream and
            r['crossArm']==arm and r['freshness']==freshness and r['motion']=='animated' and r['quality']=='reference',
            'Wrong native fixture or arm')
    require(r['measurementSeconds']==seconds and r['warmupSeconds']==warmup and r['elapsedUs']>=seconds*1e6,
            'Wrong actual measurement duration')
    require(all(r[k]==entry[k] for k in ('dpr','width','height'))
            and len(r['windowPhysical'])==2 and all(math.isfinite(a) and a>=b
            for a,b in zip(r['windowPhysical'],(entry['width'],entry['height']))), 'Wrong actual native viewport')
    require(re.match(r'^3\.14\.4\s+\(',r['sdk']), 'Wrong actual native Dart runtime')
    require(r['sourcePolicy']==('CPU wrapped row copy + new immutable ui.Image decode per phase' if freshness=='scroll' else 'one immutable ui.Image'), 'Wrong source policy')
    require([x['phase'] for x in r['preflightPhases']]==PHASES,'Missing phase inventory')
    for pre in r['preflightPhases']:
        p=pre['phase']; v=entry['layers'][0]['values']; unit=v['uUnit']/entry['dpr']
        x=v['uCenter'][0]*unit+16*math.sin(p*math.pi/60); y=v['uCenter'][1]*unit
        expected=[x-v['uHalf'][0]*unit,y-v['uHalf'][1]*unit,x+v['uHalf'][0]*unit,y+v['uHalf'][1]*unit]
        require(pre['arm']==arm and pre['passed'] is True and pre['sourcePixelsExact'] is True and
                pre['wrapLogical']==((p*2)%320 if freshness=='scroll' else 0) and
                len(pre['boundsLogical'])==4 and all(abs(a-b)<=1e-6 for a,b in zip(pre['boundsLogical'],expected)), 'Wrong phase geometry or preflight')
    cf=r['counterfactual']; pre=r['preflightDiagnostics']; timed=r['measurementDiagnostics']
    require(cf['passed'] is True and cf['phase']==17 and pre['enabled'] is True and timed['enabled'] is True and r['crossArmPaintWitness'] is True,'Missing native counterfactual/paint witness')
    paints=[cf['explicitPaints'],pre['counts']['explicitPaint'],timed['counts']['explicitPaint']]
    require(all(type(x) is int for x in paints) and
            (all(x>0 for x in paints) and cf['maximumInteriorDelta']>10 and cf['interiorChangedChannelsOver3']>100
             if arm=='optical' else paints==[0,0,0] and cf['maximumInteriorDelta']<=1),
            'Wrong native optical/fallback witness')
    require(all(isinstance(r[k],int) and r[k]>0 for k in ('processRssStartBytes','processRssEndBytes')),'Missing native process RSS')
    cycles=r['cycles']; require(bool(cycles),'Missing actual cycles')
    for i,row in enumerate(cycles):
        require(row['phase']==i and row['wrapLogical']==((i*2)%320 if freshness=='scroll' else 0),'Wrong timed sequence')
        require(all(isinstance(row[k],int) and row[k]>=0 for k in ('sourceCopyUs','sourceDecodeUs','sourceStageUs','setStateSubmitUs','waitToEndOfFrameUs','committedCycleUs')),'Invalid cycle timing')
        require(row['sourceStageUs']>=row['sourceCopyUs']+row['sourceDecodeUs'] and row['committedCycleUs']==row['sourceStageUs']+row['setStateSubmitUs']+row['waitToEndOfFrameUs'],'Wrong cycle partition')
        require(freshness!='retained' or row['sourceCopyUs']==row['sourceDecodeUs']==0,'Retained source unexpectedly decoded')
    require(sum(x['committedCycleUs'] for x in cycles)<=r['elapsedUs'],'Cycle time exceeds wall time')
    window=r['frameTimingWindow']; frames=r['frameTimingCallbackRows']; selected=r['frameTimingWindowRows']
    require(type(window['afterUs']) is int and type(window['throughUs']) is int and
            window['throughUs']>=window['afterUs'] and all(
                type(x[k]) is int and x[k]>=0 for x in frames
                for k in ('vsyncUs','buildUs','rasterUs','totalUs')), 'Invalid raw frame timing evidence')
    require(bool(selected) and selected==[x for x in frames if window['afterUs']<x['vsyncUs']<=window['throughUs']] and r['frameTimingAvailable'] is True,'Wrong or unavailable native engine timing attribution')
    require(math.isclose(r['committedPhasesPerSecond'],len(cycles)*1e6/r['elapsedUs'],rel_tol=1e-9), 'Incorrect committed phase rate')
    for key,raw in (('cycleWallUs','committedCycleUs'),('sourceStageUs','sourceStageUs'),
                    ('sourceCopyUs','sourceCopyUs'),('sourceDecodeUs','sourceDecodeUs'),
                    ('frameworkWaitUs','waitToEndOfFrameUs')):
        verify_stats(r['summary'][key], [x[raw] for x in cycles], key)
    for key in ('buildUs','rasterUs','totalUs'):
        verify_stats(r['summary']['frameTiming_'+key], [x[key] for x in selected], key)
    return {'explicitPaints':paints,'cycles':len(cycles),'engineTimingRows':len(selected),'elapsedUs':r['elapsedUs']}


def plan():
    for i in range(1,4):
        for freshness in (('retained','scroll') if i%2 else ('scroll','retained')):
            for arm in (('optical','fallback') if i%2 else ('fallback','optical')):
                yield i,freshness,arm


def owned_trial(args, cwd, env, log, row, save, timeout):
    # Kill through the owned Popen handle, not by process name or a PID that
    # may have been recycled. This native fixture has no declared subprocess
    # transport; descendant-process containment is not claimed.
    proc = None
    with log.open('xb') as f:
        try:
            proc = subprocess.Popen(args,cwd=cwd,env=env,stdout=f,stderr=subprocess.STDOUT)
            row['pid'] = proc.pid
            save()
            row['exitCode'] = proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            row['status'] = 'timeout'
            raise
        except BaseException:
            row['status'] = 'interrupted-or-launch-failed'
            raise
        finally:
            if proc is not None:
                try:
                    if proc.poll() is None:
                        row['forcedCleanup'] = True
                        proc.kill()
                    proc.wait(timeout=10)
                    row['exitCode'] = proc.returncode
                    row['ownedProcessExited'] = True
                except BaseException as exc:
                    row['ownedProcessExited'] = proc.poll() is not None
                    row['cleanupError'] = repr(exc)
                    raise


def host_snapshot():
    power = subprocess.run(['powercfg.exe','/getactivescheme'],capture_output=True,
                           text=True,errors='replace',timeout=15)
    require(power.returncode==0, 'Cannot record active power scheme')
    display = subprocess.run(['powershell.exe','-NoProfile','-NonInteractive','-Command',
        'Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion,CurrentHorizontalResolution,CurrentVerticalResolution,CurrentRefreshRate | ConvertTo-Json -Compress'],
        capture_output=True,text=True,errors='replace',timeout=30)
    require(display.returncode==0 and display.stdout.strip(), 'Cannot record reported display adapters')
    return {'powerScheme':power.stdout.strip(),'reportedVideoControllers':json.loads(display.stdout),
            'scope':'OS-reported adapters/display modes, not actual renderer, GPU time or presentation'}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--b01',required=True,type=Path);p.add_argument('--source-identity',required=True,type=Path)
    p.add_argument('--out',required=True,type=Path);p.add_argument('--fixture',default='edge-isolated-1x',choices=('edge-isolated-1x','edge-isolated-2x'))
    p.add_argument('--seconds',default=30,type=int);p.add_argument('--warmup',default=5,type=int)
    p.add_argument('--verify-current-external',action='store_true',
                   help='Also rehash the actual original external package trees/tools before and after the matrix')
    a=p.parse_args(); out=plain(a.out)
    require(os.name=='nt' and out.drive.upper()=='D:' and not out.exists() and shutil.disk_usage(out.parent).free>=10*1024**3,'Require fresh isolated D: output with 10 GiB free')
    require(30<=a.seconds<=120 and 5<=a.warmup<=30,'Require sustained duration/warmup')
    batch=plain(a.b01); identity_path=plain(a.source_identity)
    evidence_hash=sha(batch/'evidence-hashes.json')
    identity_hash=sha(identity_path)
    identity,bundle,expected,manifest_path,manifest=verify_build(batch,identity_path,
        current_external=a.verify_current_external,expected_evidence=evidence_hash)
    config=read(batch/'run-config.json')
    require(config['fixture']==a.fixture, 'Requested fixture differs from retained B01 fixture')
    entries=[x for x in manifest['captures'] if x['id']==a.fixture];require(len(entries)==1,'Unknown fixture')
    e=entries[0]; validate_fixture(e,a.fixture)
    source=member(manifest_path.parent,e['source']['file'])
    require(file_record(source)=={'bytes':e['source']['bytes'],'sha256':e['source']['sha256']},
            'Source PNG size/hash differs from fixture')
    require(recorded(read(batch/'input-hashes.json'))[source.relative_to(batch/'input-snapshot').as_posix()]
            ==file_record(source),'Source PNG not bound to retained input manifest')
    base=read_image(source,(e['width'],e['height']),e['source']['sha256'])
    require(not out.is_relative_to(bundle) and not out.is_relative_to(plain(a.b01))
            and not out.is_relative_to(plain(Path(identity['staged'])).parent)
            and not out.is_relative_to(plain(Path(config['stagedSourceDirectory'])))
            and not out.is_relative_to(plain(Path(config['flutterRoot'])))
            and not out.is_relative_to(plain(Path(__file__).parents[2])), 'Output overlaps evidence')
    exe=plain(bundle/'liquidglass_ui_example.exe');out.mkdir();(out/'temp').mkdir(); env=dict(os.environ,TEMP=str(out/'temp'),TMP=str(out/'temp'))
    runner=plain(Path(__file__))
    comparator=plain(runner.with_name('compare_fixture_phases.py'))
    python=plain(Path(sys.executable))
    retained_tools={str(p):file_record(p) for p in (runner,comparator,python)}
    for path in (runner,comparator):
        shutil.copy2(path,out/path.name)
        require(file_record(out/path.name)==retained_tools[str(path)],'Copied runner changed')
    result={'status':'running','sourceDigest':identity['sourceDigest'],'sourceIdentitySha256':identity_hash,
            'b01EvidenceSha256':evidence_hash,'bundleManifestSha256':sha(batch/'profile-bundle-hashes.json'),
            'fixtureManifestSha256':sha(manifest_path),'b01Status':read(batch/'batch-status.json'),
            'fixture':a.fixture,'dpr':e['dpr'],'seconds':a.seconds,'warmup':a.warmup,
            'runnerFiles':retained_tools,'pythonVersion':sys.version,'pillowVersion':pillow_version,
            'externalCustody':verify_external(batch,config,current=False),
            'currentExternalRecheckRequested':a.verify_current_external,
            'rankingAllowed':False,'scope':'Native Profile B13 descriptive arms; fallback is intentionally non-equivalent; no GPU or presentation time.','startedUtc':now(),'runs':[]}
    def verify_inputs(*, final=False):
        require(sha(identity_path)==identity_hash and sha(batch/'evidence-hashes.json')==evidence_hash,
                'Requested source or retained evidence identity changed')
        require(all(file_record(Path(p))==v for p,v in retained_tools.items())
                and all(file_record(out/p.name)==retained_tools[str(p)] for p in (runner,comparator)),
                'Runner/comparator/Python custody changed')
        verify_build(batch,identity_path,current_external=final and a.verify_current_external,
                     expected_evidence=evidence_hash)
        require(sha(manifest_path)==result['fixtureManifestSha256'] and sha(source)==e['source']['sha256'],
                'Fixture input changed')
    def save():
        p=out/'matrix.tmp';p.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8');p.replace(out/'matrix.json')
    save()
    try:
        result['hostBefore']=host_snapshot();save()
        for i,freshness,arm in plan():
            verify_inputs()
            tag=f'round{i}-{freshness}-{arm}'; run=out/tag;log=out/f'{tag}.log'
            args=[str(exe),f'--fixture-manifest={manifest_path}',f'--fixture-output={run}',f'--fixture-fixture={a.fixture}',f'--fixture-freshness={freshness}',f'--fixture-cross-arm={arm}','--fixture-quality=reference','--fixture-motion=animated',f'--fixture-seconds={a.seconds}',f'--fixture-warmup={a.warmup}']
            row={'round':i,'freshness':freshness,'arm':arm,'startedUtc':now(),'status':'launching',
                 'argv':args,'cwd':str(bundle),'fixture':a.fixture,'seconds':a.seconds,'warmup':a.warmup}
            result['runs'].append(row);save()
            try:
                owned_trial(args,bundle,env,log,row,save,a.seconds+a.warmup+150)
                require(row.get('ownedProcessExited') is True,'Owned native process exit unconfirmed')
                verify_inputs()
                try:
                    require(row['exitCode']==0,'Native trial failed')
                    r=read(run/'report.json')
                    row['appValidation']=validate_report(r,e,manifest['upstream'],row['pid'],exe,arm,freshness,a.seconds,a.warmup)
                    row['actualViewport']={k:r[k] for k in ('windowPhysical','dpr','refreshHz','sdk','os')}
                    row['pngValidation']=png_witnesses(run,e,base,r);row['status']='completed-descriptive'
                except (ValueError,KeyError,TypeError,OSError) as ex: row.update(status='failed-trial',error=str(ex))
            except BaseException as ex:
                if row['status']=='launching': row['status']='failed-invariant'
                row['error']=repr(ex)
                raise
            finally:
                row['completedUtc']=now()
                row['logSha256']=sha(log) if log.is_file() else None
                row['artifacts']=inventory(run) if run.is_dir() else {}
                save()
            print(tag,row['status'],flush=True)
        verify_inputs(final=True)
        result['hostAfter']=host_snapshot()
        require(result['hostBefore']==result['hostAfter'],'Reported display/power state changed')
        if a.verify_current_external:
            result['externalCustody']['scope']='Actual external package/tool bytes rechecked before and after matrix'
        result['status']='completed-descriptive' if all(x['status']=='completed-descriptive' for x in result['runs']) else 'partial'
    except BaseException as ex:
        result.update(status='failed',error=str(ex));raise
    finally:
        result['completedUtc']=now();save()
    return 0 if result['status']=='completed-descriptive' else 1


if __name__=='__main__':
    raise SystemExit(main())
