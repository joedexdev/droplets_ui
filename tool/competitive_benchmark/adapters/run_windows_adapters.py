"""Serial Windows adapter builds and native trials, on D: only.

No browser launches. Two explicit stages retain independent immutable bundles.
All trials are descriptive; this tool cannot authorize equivalent-quality ranking.
"""
import argparse
import ctypes
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from urllib.parse import urlparse
from urllib.request import url2pathname
import zipfile
from PIL import Image, _imaging

from compare_composite_preflight import (
    PIN, FRAGMENT, PHASES, PINS, compare, read_json, read_image,
    reference_image, regions, rgb_metric, wrap_source, measure,
    freshness as compare_freshness,
)

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PINNED = ROOT / 'reference/captures/manifest.json'
PROJECTS = ('baseline', 'g1455', 'widgets', 'easy')
SPEC = {
    'g1455': ('g1455', PINS['g1455'], ('pubspec.yaml', 'lib', 'LICENSE')),
    'widgets': ('liquid_glass_widgets', PINS['liquid_glass_widgets'],
                ('pubspec.yaml', 'lib', 'shaders', 'ios', 'LICENSE', 'THIRD_PARTY_NOTICES')),
    'easy': ('liquid_glass_easy', PINS['liquid_glass_easy'], ('pubspec.yaml', 'lib', 'LICENSE')),
}
ARMS = {
    'baseline': ('stock-no-glass', 'stock-blur'),
    'g1455': ('g1455',),
    'widgets': ('liquid_glass_widgets',),
    'easy': ('liquid_glass_easy',),
}
UNSUPPORTED = {
    'liquid_glass_renderer': 'Real Impeller + Flutter GPU route unavailable on Windows; pinned scaffold is not runnable here.',
    'liquidum': 'Pinned Android/iOS Impeller route; Skia frost is not equivalent refraction.',
}


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def utc():
    return datetime.now(timezone.utc).isoformat()


def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def write(path, data):
    with path.open('x', encoding='utf-8') as f:
        json.dump(data, f, indent=2, allow_nan=False)
        f.write('\n')


def tree(path, allow_empty=False):
    require(path.is_dir(), f'Missing tree: {path}')
    result = {}
    for p in sorted(path.rglob('*')):
        require(not p.is_symlink() and not p.is_junction(), f'Reparse point in measured tree: {p}')
        if p.is_file():
            result[p.relative_to(path).as_posix()] = {'bytes': p.stat().st_size, 'sha256': sha(p)}
    require(result or allow_empty, f'Empty tree: {path}')
    return result


def file_map(paths):
    return {str(p.resolve()): sha(p) for p in sorted(set(paths))}


def check_files(files):
    for path, digest in files.items():
        require(sha(Path(path)) == digest, f'Input changed: {path}')


def assert_d(path, fresh=False):
    require(os.name == 'nt', 'Windows only')
    path = path.absolute()
    require(path.drive.upper() == 'D:' and path != Path(path.anchor),
            'Use a dedicated directory on D:')
    for p in (path, *path.parents):
        require(not p.is_symlink() and not p.is_junction(), f'Reparse point: {p}')
    path = path.resolve()
    require(path.drive.upper() == 'D:', 'D: path resolves outside D:')
    root_name = ctypes.c_wchar_p(path.anchor)
    require(ctypes.windll.kernel32.GetDriveTypeW(root_name) == 3, 'D: must be fixed')
    fs = ctypes.create_unicode_buffer(32)
    require(ctypes.windll.kernel32.GetVolumeInformationW(
        root_name, None, 0, None, None, None, fs, len(fs)) and fs.value == 'NTFS',
        'D: must be NTFS')
    require(shutil.disk_usage(path.anchor).free >= 10 * 1024**3, 'Require 10 GiB free on D:')
    if fresh:
        require(not path.exists(), f'Use a new output path: {path}')
        require(not path.is_relative_to(ROOT), 'Output must be outside live source tree')
    return path


def command_path(name):
    path = shutil.which(name)
    require(path, f'Missing tool on PATH: {name}')
    return Path(path).resolve()


def run_owned(argv, cwd, env, log, timeout, visible=False):
    """Retain owned PID, logs and bounded exit; no global name-based kills."""
    argv = [str(x) for x in argv]
    record = dict(argv=argv, cwd=str(cwd), startedUtc=utc(), timeoutSeconds=timeout,
                  pid=None, exitCode=None, status='launching', cleanup=None)
    p = None
    try:
        with log.with_suffix('.stdout.log').open('xb') as stdout, \
                log.with_suffix('.stderr.log').open('xb') as stderr:
            p = subprocess.Popen(argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                                 stdout=stdout, stderr=stderr,
                                 creationflags=0 if visible else subprocess.CREATE_NO_WINDOW)
            record['pid'] = p.pid
            record['exitCode'] = p.wait(timeout=timeout)
            record['status'] = 'exited' if p.returncode == 0 else 'nonzeroExit'
    except BaseException as e:
        record['status'] = 'timeout' if isinstance(e, subprocess.TimeoutExpired) else 'failed'
        record['error'] = str(e)
        # A timed-out root might have exited while descendants remained.
        # Abort the whole batch after cleanup instead of launching another
        # measured process under uncertain workload conditions.
        if isinstance(e, subprocess.TimeoutExpired):
            raise UncertainProcessState(f'Owned timeout: {log}; inspect cleanup before any retry') from e
        raise
    finally:
        if p is not None and p.poll() is None:
            # Kill only the still-owned root and its descendants. Preserve log.
            try:
                killed = subprocess.run(
                    [str(command_path('taskkill.exe')), '/PID', str(p.pid), '/T', '/F'],
                    capture_output=True, timeout=10, check=False)
                record['cleanup'] = dict(exitCode=killed.returncode,
                    stdout=killed.stdout.decode(errors='replace'),
                    stderr=killed.stderr.decode(errors='replace'))
            except Exception as e:
                record['cleanup'] = {'error': str(e)}
            if p.poll() is None:
                try:
                    p.kill()
                except OSError as e:
                    record['cleanup']['rootKillError'] = str(e)
            try:
                p.wait(timeout=5)
            except subprocess.TimeoutExpired:
                record['cleanup']['rootStillRunning'] = True
        if p is not None:
            record['exitCode'] = p.poll()
        record['completedUtc'] = utc()
        write(log.with_suffix('.process.json'), record)
    return record


class UncertainProcessState(RuntimeError):
    """Stop serial execution if an owned process did not finish normally."""


def checked(argv, cwd, env, log, timeout):
    p = run_owned(argv, cwd, env, log, timeout)
    require(p['status'] == 'exited', f'Command failed; inspect {log}.stderr.log and stdout.log')
    return p


def capture(argv, env, cwd=ROOT):
    return subprocess.check_output([str(x) for x in argv], cwd=cwd, env=env, timeout=30)


SDK_PIN = {'frameworkVersion':'3.50.4',
           'frameworkRevision':'fd84ba6db81a704a5cc59ea539c3ecc244c930b3',
           'engineRevision':'9cd60c2018612c4602571f959abc20236181c996',
           'dartSdkVersion':'3.14.4'}


def check_sdk(sdk, env):
    sdk = assert_d(sdk)
    require(capture([command_path('git.exe'),'-C',sdk,'rev-parse','HEAD'],env).decode().strip()
            == SDK_PIN['frameworkRevision'],'Pinned Flutter framework changed')
    for rel, expected in (
        ('bin/internal/engine.version',SDK_PIN['engineRevision']),
        ('bin/cache/engine.stamp',SDK_PIN['engineRevision']),
        ('bin/cache/engine-dart-sdk.stamp',SDK_PIN['engineRevision']),
        ('bin/cache/dart-sdk/version',SDK_PIN['dartSdkVersion']),
    ):
        require((sdk/rel).read_text(encoding='utf-8').strip()==expected,
                f'Pinned SDK stamp differs: {rel}')
    return sdk


def check_machine_version(version, sdk):
    require(all(version.get(k)==v for k,v in SDK_PIN.items()),'Flutter machine version differs from pin')
    require(Path(version['flutterRoot']).resolve()==sdk,'Flutter machine root differs from explicit root')


def sdk_version(flutter, sdk, env, log):
    check_sdk(sdk,env)
    checked([flutter,'--version','--machine'],ROOT,env,log,120)
    version=read_json(log.with_suffix('.stdout.log'))
    check_machine_version(version,sdk)
    check_sdk(sdk,env)
    return version


def toolchain(env, flutter_root):
    sdk = check_sdk(flutter_root,env)
    flutter = sdk/'bin/flutter.bat'
    require(flutter.is_file(),'Explicit Flutter launcher missing')
    env['FLUTTER_ROOT']=str(sdk)
    env['PATH']=str(sdk/'bin')+os.pathsep+env['PATH']
    cache = Path(env.get('PUB_CACHE') or (Path(env['LOCALAPPDATA'])/'Pub/Cache')).resolve()
    require(cache.is_dir(), 'Existing Pub cache missing')
    vswhere = Path(os.environ['ProgramFiles(x86)'])/'Microsoft Visual Studio/Installer/vswhere.exe'
    vs = None
    for workload in ('Microsoft.VisualStudio.Workload.NativeDesktop','Microsoft.VisualStudio.Workload.VCTools'):
        result = capture([vswhere,'-latest','-products','*','-version','16','-requires',workload,
            'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
            'Microsoft.VisualStudio.Component.VC.CMake.Project','-property','installationPath'],env)
        if result.strip():
            vs = Path(result.decode().strip())
            break
    require(vs is not None, 'Visual Studio C++ workload missing')
    versions = sorted((vs/'VC/Tools/MSVC').iterdir(),
                      key=lambda p: tuple(map(int,p.name.split('.'))))
    require(versions, 'MSVC missing')
    msvc = versions[-1]/'bin/Hostx64/x64'
    paths = [
        Path(sys.executable), Path(Image.__file__), Path(_imaging.__file__),
        flutter, command_path('git.exe'), command_path('powershell.exe'),
        command_path('cmd.exe'), command_path('taskkill.exe'), command_path('powercfg.exe'),
        sdk/'bin/cache/flutter.version.json',sdk/'bin/cache/flutter_tools.snapshot',
        sdk/'bin/internal/engine.version',sdk/'bin/cache/engine.stamp',sdk/'bin/cache/engine-dart-sdk.stamp',sdk/'bin/cache/dart-sdk/version',
        sdk/'bin/cache/dart-sdk/bin/dart.exe',
        sdk/'bin/cache/artifacts/engine/windows-x64-profile/gen_snapshot.exe',
        sdk/'bin/cache/artifacts/engine/windows-x64-profile/flutter_windows.dll',
        sdk/'bin/cache/artifacts/engine/windows-x64/impellerc.exe',
        vswhere, vs/'Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe',
        vs/'MSBuild/Current/Bin/MSBuild.exe', msvc/'cl.exe', msvc/'link.exe', msvc/'lib.exe',
    ]
    return flutter, sdk, cache, file_map(paths)


def make_env(temp):
    temp.mkdir()
    env = dict(os.environ)
    env.update(TEMP=str(temp), TMP=str(temp), GIT_NO_LAZY_FETCH='1',
               GIT_TERMINAL_PROMPT='0', PYTHONDONTWRITEBYTECODE='1',
               FLUTTER_SUPPRESS_ANALYTICS='true', CI='true')
    # Git archive can transform line endings on Windows. Override just this
    # process tree, then independently validate every archived Git blob.
    n = int(env.get('GIT_CONFIG_COUNT','0'))
    env.update({f'GIT_CONFIG_KEY_{n}':'core.autocrlf',
                f'GIT_CONFIG_VALUE_{n}':'false','GIT_CONFIG_COUNT':str(n+1)})
    return env


def git_blob(data):
    return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()


def verify_archive(project, prepared, env):
    package, pin, paths = SPEC[project]
    clone = ROOT/'.research'/project
    git = command_path('git.exe')
    require(capture([git,'-C',clone,'rev-parse','HEAD'],env).decode().strip() == pin,
            f'Wrong local pin: {project}')
    entries = capture([git,'-C',clone,'ls-tree','-r','-z',pin,'--',*paths],env)
    expected = {}
    for row in entries.split(b'\0'):
        if row:
            meta, name = row.split(b'\t',1)
            mode, kind, oid = meta.decode().split()
            require(kind == 'blob' and mode in ('100644','100755'),
                    f'Unsupported archive member: {name!r}')
            expected[name.decode('utf8')] = oid
    evidence = read_json(prepared/'dependency-evidence.json')
    archive = prepared/'dependency-source.zip'
    require(evidence['package'] == package and evidence['commit'] == pin
            and evidence['archiveSha256'].lower() == sha(archive), 'Archive evidence mismatch')
    extracted = tree(prepared/'dependency')
    require(set(extracted) == set(expected), 'Extracted package membership differs from pin')
    with zipfile.ZipFile(archive) as z:
        names = [i.filename for i in z.infolist() if not i.is_dir()]
        require(len(names) == len(set(names)) and set(names) == set(expected), 'Archive membership mismatch')
        for name, oid in expected.items():
            data = z.read(name)
            require(git_blob(data) == oid and hashlib.sha256(data).hexdigest() == extracted[name]['sha256'],
                    f'Archive or extracted Git blob mismatch: {name}')
    return {'package':package,'commit':pin,'archiveSha256':sha(archive),
            'gitBlobs':expected,'extractedFiles':extracted}


def parse_lock(path):
    """Strict subset of standard pub-generated lock YAML; no extra YAML dependency."""
    text = path.read_text(encoding='utf-8-sig')
    packages = {}
    active = False
    name = None
    for line in text.splitlines():
        if line == 'packages:':
            active = True
            continue
        if not active:
            continue
        if line.startswith('sdks:'):
            break
        m = re.fullmatch(r'  ([a-zA-Z_][a-zA-Z_0-9]*):',line)
        if m:
            name = m[1]
            require(name not in packages, 'Duplicate lock package')
            packages[name] = {}
            continue
        m = re.fullmatch(r'    (source|version|description):(?: (.*))?',line)
        if not m:
            m = re.fullmatch(r'      (name|sha256|url|path|relative): (.*)',line)
        if m and name:
            value = m[2]
            if value is not None:
                require(m[1] not in packages[name], f'Duplicate lock property {name}/{m[1]}')
                packages[name][m[1]] = value.strip('"').strip("'")
    require(packages and all({'source','version'} <= p.keys() for p in packages.values()),
            'Malformed or unsupported pub lock')
    return packages


def uri_root(config, value):
    uri = urlparse(value)
    if uri.scheme:
        require(uri.scheme == 'file' and not uri.netloc, f'Nonlocal package URI: {value}')
        return Path(url2pathname(uri.path)).resolve()
    return (config.parent / url2pathname(value)).resolve()


def resolved_packages(app, project, sdk, cache):
    lock = parse_lock(app/'pubspec.lock')
    cfg_path = app/'.dart_tool/package_config.json'
    cfg = read_json(cfg_path)
    require(cfg['configVersion'] == 2, 'Unexpected package config version')
    require(uri_root(cfg_path,cfg['flutterRoot']) == sdk and uri_root(cfg_path,cfg['pubCache']) == cache,
            'Resolved SDK/cache differ from selected toolchain')
    rows = {}
    pinned_package = SPEC[project][0] if project != 'baseline' else None
    for row in cfg['packages']:
        name = row['name']
        require(name not in rows, 'Duplicate resolved package')
        actual = uri_root(cfg_path,row['rootUri'])
        if name == 'competitive_adapter':
            require(actual == app, 'Application root mismatch')
            info = {'source':'app'}
        else:
            info = lock[name]
            source = info['source']
            if name == pinned_package:
                require(source == 'path' and info.get('path') == '../dependency'
                        and info.get('relative') == 'true' and actual == app.parent/'dependency',
                        'Competitor resolved outside pinned archive')
            elif source == 'sdk':
                require(actual in (sdk/'packages'/name,sdk/'bin/cache/pkg'/name),
                        f'SDK dependency path mismatch: {name}')
            elif source == 'hosted':
                require(info.get('name') == name and info.get('url') == 'https://pub.dev'
                        and re.fullmatch(r'[0-9a-f]{64}',info.get('sha256',''))
                        and actual == cache/'hosted/pub.dev'/f"{name}-{info['version']}",
                        f'Hosted dependency identity mismatch: {name}')
                digest = cache/'hosted-hashes/pub.dev'/f"{name}-{info['version']}.sha256"
                require(digest.is_file() and digest.read_text().strip() == info['sha256'],
                        f'Cached hosted archive digest missing/mismatched: {name}')
            else:
                raise ValueError(f'Unexpected dependency source: {name}/{source}')
        require(actual.is_dir(), f'Missing resolved package directory: {name}')
        rows[name] = dict(root=str(actual),packageUri=row['packageUri'],
                          languageVersion=row['languageVersion'],lock=info)
    require(set(rows) == set(lock)|{'competitive_adapter'}, 'Lock/config membership mismatch')
    if pinned_package:
        require(pinned_package in rows, 'Pinned competitor missing from configuration')
    return rows


def dependencies(rows):
    return {name: tree(Path(row['root'])) for name,row in rows.items()
            if row['lock']['source'] not in ('app','path')}


def authored_files(app):
    # Generated Windows files are collected separately after build.
    paths = [app/'pubspec.yaml', app/'lib/main.dart', app/'lib/fixture.dart',
             app/'windows/CMakeLists.txt',app/'windows/flutter/CMakeLists.txt']
    paths += [p for p in (app/'windows/runner').rglob('*') if p.is_file()]
    if (app/'pubspec_overrides.yaml').exists():
        paths.append(app/'pubspec_overrides.yaml')
    return file_map(paths)


def configured_tools(app, tools):
    base = app/'build/windows/x64'
    cache = base/'CMakeCache.txt'
    compiler = list((base/'CMakeFiles').rglob('CMakeCXXCompiler.cmake'))
    require(len(compiler)==1, 'Expected one native compiler configuration')
    results = []
    for path, patterns in ((cache,(r'^CMAKE_COMMAND:INTERNAL=(.+)$',r'^CMAKE_LINKER:FILEPATH=(.+)$')),
        (compiler[0],(r'^set\(CMAKE_CXX_COMPILER "([^"]+)"\)',r'^set\(CMAKE_AR "([^"]+)"\)'))):
        for pattern in patterns:
            m = re.search(pattern,path.read_text(encoding='utf8'),re.M)
            require(m, f'Configured tool missing: {pattern}')
            resolved = str(Path(m[1].strip()).resolve())
            require(Path(resolved) in {Path(p) for p in tools},
                    f'Configured tool differs from pre-build identity: {resolved}')
            results.append(resolved)
    return {'tools':results,'configurationHashes':file_map([cache,compiler[0]])}


def adapter_inputs(projects):
    paths = [HERE/'prepare_windows_d.ps1',HERE/'common/fixture.dart',Path(__file__),
             HERE/'compare_composite_preflight.py', HERE.parent/'compare_fixture_phases.py',
             HERE.parent/'capture_fixture_phases.mjs',ROOT/'tool/reference_capture/driver.js',
             ROOT/'tool/reference_capture/fixtures.json',PINNED]
    for project in projects:
        paths += [HERE/project/'main.dart',HERE/project/'pubspec.yaml']
    return file_map(paths)


def required_shader_assets(project, prepared):
    if project=='baseline':
        return []
    package = SPEC[project][0]
    lines = (prepared/'dependency/pubspec.yaml').read_text(encoding='utf8').splitlines()
    header = next((i for i,line in enumerate(lines)
                   if re.match(r'^  shaders:\s*(?:#.*)?$',line)),None)
    require(header is not None, f'Missing pinned shader declarations: {project}')
    shaders = []
    for line in lines[header+1:]:
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        if not line.startswith('    '):
            break
        match = re.match(r'^    - ([^#\s][^#]*?)\s*(?:#.*)?$',line)
        require(match,'Unexpected shader declaration')
        name = match[1].strip()
        require(name.endswith('.frag'),'Unexpected shader declaration')
        key = name if name.startswith('packages/') else f'packages/{package}/{name}'
        shaders.append(f'data/flutter_assets/{key}')
    require(shaders, f'Missing pinned shader declarations: {project}')
    return shaders


def build(args):
    out = assert_d(args.out, fresh=True)
    projects = tuple(args.projects)
    require(len(set(projects)) == len(projects), 'Duplicate project')
    out.mkdir(parents=True)
    env = make_env(out/'temp')
    index = {'status':'running','projects':list(projects),'arms':{},'failures':{},
             'unsupported':UNSUPPORTED,'rankingAllowed':False,'startedUtc':utc()}
    try:
        flutter,sdk,cache,tools = toolchain(env,args.flutter_root)
        env['PUB_CACHE'] = str(cache)
        index.update(tools=tools, inputs=adapter_inputs(projects),sdk=str(sdk),cache=str(cache),
                     sdkVersion=sdk_version(flutter,sdk,env,out/'sdk-before'))
        check_files(tools)
        snapshot=out/'input-snapshot'
        snapshot.mkdir()
        for name,digest in index['inputs'].items():
            source_path=Path(name)
            dest=snapshot/source_path.relative_to(ROOT)
            dest.parent.mkdir(parents=True,exist_ok=True)
            shutil.copyfile(source_path,dest)
            require(sha(dest)==digest and sha(source_path)==digest,'Input snapshot mismatch')
        index['inputSnapshot']=tree(snapshot)
        (out/'git-head.txt').write_bytes(capture([command_path('git.exe'),'-C',ROOT,'rev-parse','HEAD'],env))
        (out/'git-status.txt').write_bytes(capture([command_path('git.exe'),'-C',ROOT,'status','--short'],env))
        (out/'projects').mkdir()
        (out/'bundles').mkdir()
        (out/'evidence').mkdir()
        for project in projects:
            print(f'Preparing/building {project}',flush=True)
            prepared = out/'projects'/project
            evidence = out/'evidence'/project
            evidence.mkdir()
            try:
                check_files(index['inputs'])
                check_files(tools)
                checked([command_path('powershell.exe'),'-NoProfile','-NonInteractive','-File',
                    HERE/'prepare_windows_d.ps1','-Adapter',project,
                    '-OutputDirectory',prepared,'-FlutterRoot',sdk],ROOT,env,evidence/'prepare',180)
                app = prepared/'app'
                for staged, original in ((app/'pubspec.yaml',HERE/project/'pubspec.yaml'),
                    (app/'lib/main.dart',HERE/project/'main.dart'),
                    (app/'lib/fixture.dart',HERE/'common/fixture.dart')):
                    require(sha(staged)==sha(original),f'Copied adapter differs: {staged}')
                main_cpp = (app/'windows/runner/main.cpp').read_text(encoding='utf8')
                require('GetCommandLineArguments' in main_cpp and 'set_dart_entrypoint_arguments' in main_cpp,
                        'Generated Windows runner lacks native argument forwarding')
                archive = verify_archive(project,prepared,env) if project in SPEC else None
                if archive:
                    write(evidence/'archive-custody.json',archive)
                    require((app/'pubspec_overrides.yaml').read_text().splitlines() ==
                        ['dependency_overrides:',f"  {archive['package']}:","    path: ../dependency"],
                        'Unexpected local override')
                else:
                    require(not (app/'pubspec_overrides.yaml').exists(), 'Unexpected baseline override')
                source = authored_files(app)
                lock = app/'pubspec.lock'
                require(not lock.exists(),'Unexpected lock in fresh --no-pub project')
                if args.locks:
                    approved = args.locks/project/'pubspec.lock'
                    shutil.copyfile(approved,lock)
                    require(sha(approved)==sha(lock),'Supplied lock copy mismatch')
                    mode = 'providedLock'
                else:
                    # A new project has no lock to enforce. Resolve offline,
                    # retain first result, then require it on a second invocation.
                    checked([flutter,'pub','get','--offline'],app,env,evidence/'pub-first',180)
                    mode = 'firstOfflineResolution'
                initial_lock = sha(lock)
                shutil.copyfile(lock,evidence/'pubspec.lock')
                checked([flutter,'pub','get','--offline','--enforce-lockfile'],
                        app,env,evidence/'pub-enforced',180)
                require(sha(lock)==initial_lock,'Lock changed during enforcement')
                rows = resolved_packages(app,project,sdk,cache)
                dep_hashes = dependencies(rows)
                write(evidence/'resolution.json',dict(mode=mode,lockSha256=initial_lock,
                    packages=rows,dependencyFiles=dep_hashes))
                resolution_hash = sha(evidence/'resolution.json')
                write(evidence/'authored-hashes.json',source)
                shutil.copyfile(app/'pubspec.yaml',evidence/'pubspec.yaml')
                if (app/'pubspec_overrides.yaml').exists():
                    shutil.copyfile(app/'pubspec_overrides.yaml',evidence/'pubspec_overrides.yaml')
                config = app/'.dart_tool/package_config.json'
                shutil.copyfile(config,evidence/'package_config.json')
                config_hash = sha(config)
                for arm in ARMS[project]:
                    require(authored_files(app)==source,'Authored build source changed')
                    check_files(tools)
                    cmd = [flutter,'build','windows','--profile','--no-pub']
                    if project == 'baseline':
                        cmd.append('--dart-define=COMPETITIVE_BLUR='+('true' if arm=='stock-blur' else 'false'))
                    checked(cmd,app,env,evidence/f'build-{arm}',1200)
                    require(authored_files(app)==source,'Authored build source changed')
                    check_files(tools)
                    check_files(index['inputs'])
                    require(sha(lock)==initial_lock and sha(config)==config_hash
                            and resolved_packages(app,project,sdk,cache)==rows,
                            'Resolution changed during build')
                    require(dependencies(rows)==dep_hashes,'Resolved dependency bytes changed')
                    if archive:
                        require(verify_archive(project,prepared,env)==archive,'Pinned archive changed')
                    native = configured_tools(app,tools)
                    write(evidence/f'native-{arm}.json',native)
                    generated = [app/'windows/flutter'/n for n in
                        ('generated_plugins.cmake','generated_plugin_registrant.cc','generated_plugin_registrant.h',
                         'ephemeral/generated_config.cmake')]
                    if (app/'.flutter-plugins-dependencies').is_file():
                        generated.append(app/'.flutter-plugins-dependencies')
                    write(evidence/f'generated-{arm}.json',file_map(generated))
                    for n,p in enumerate(generated):
                        shutil.copyfile(p,evidence/f'{arm}-generated-{n}-{p.name}')
                    profile = app/'build/windows/x64/runner/Profile'
                    before = tree(profile)
                    for n in ('competitive_adapter.exe','flutter_windows.dll','data/app.so','data/icudtl.dat'):
                        require(n in before and before[n]['bytes']>0,f'Missing profile asset: {n}')
                    require(any(k.startswith('data/flutter_assets/') for k in before),'Missing Flutter assets')
                    for asset in required_shader_assets(project,prepared):
                        require(asset in before and before[asset]['bytes']>0,
                                f'Missing pinned compiled shader asset: {asset}')
                    bundle = out/'bundles'/arm
                    shutil.copytree(profile,bundle)
                    require(tree(bundle)==before and tree(profile)==before,'Bundle copy mismatch')
                    index['arms'][arm] = dict(project=project,bundle=str(bundle),files=before,
                        resolution=str(evidence/'resolution.json'),resolutionSha256=resolution_hash,
                        app=str(app),source=source,lockSha256=initial_lock,
                        configSha256=config_hash,archive=archive)
                    write(evidence/f'bundle-{arm}.json',before)
            except UncertainProcessState:
                raise
            except Exception as e:
                index['failures'][project] = str(e)
                print(f'{project} blocked: {e}',file=sys.stderr,flush=True)
        index['status'] = 'completed' if not index['failures'] else 'partialBuild'
        check_files(index['inputs'])
        check_files(tools)
        index['sdkVersionAfter']=sdk_version(flutter,sdk,env,out/'sdk-after')
        check_files(tools)
        require(tree(snapshot)==index['inputSnapshot'],'Input snapshot changed')
    except BaseException as e:
        index['status']='failed'
        index['error']=str(e)
        raise
    finally:
        index['completedUtc']=utc()
        if (out/'evidence').is_dir():
            index['evidenceFiles']=tree(out/'evidence',allow_empty=True)
        write(out/'build-index.json',index)
    return 0 if index['status']=='completed' else 1


IDLE_MODES = ('static', 'idle-retained')
MOTIONS = ('animated', 'static', 'idle-retained', 'static-submission')


def workload_name(motion):
    if motion in IDLE_MODES:
        return 'retainedTimerOnlyNoDriverSubmission'
    if motion == 'static-submission':
        return 'stationaryExplicitFrameSubmission'
    return 'animatedExplicitFrameSubmission'


def trial_plan(arms, motion='animated'):
    """Three fresh repetitions in each cohort; alternate orders and rotation."""
    require(arms and len(arms)==len(set(arms)),'Invalid trial arms')
    require(motion in MOTIONS,'Invalid motion mode')
    for rep in range(3):
        rotated = arms[rep%len(arms):]+arms[:rep%len(arms)]
        cohorts = (('retained',) if motion!='animated' else
                   ('retained','scroll') if rep%2==0 else ('scroll','retained'))
        for cohort in cohorts:
            order = rotated if (rep+(cohort=='scroll'))%2==0 else rotated[::-1]
            for position,arm in enumerate(order,1):
                yield dict(repetition=rep+1,freshness=cohort,position=position,arm=arm,motion=motion)


def static_observation(r, warmup):
    """Validate an actual no-driver-submission window, not assumed GPU idle."""
    observation=r['staticObservation']
    require(type(observation['warmupElapsedUs']) is int and
            observation['warmupElapsedUs']>=warmup*1000000,
            'Static warmup duration mismatch')
    counters=('driverSteps','forcedFrames','stageBuilds','stagePaints',
              'sourcePaints','frameworkVsyncUs')
    states=[observation[k] for k in ('warmupStart','warmupEnd','measurementStart','measurementEnd')]
    for state in states:
        require(all(type(state[k]) is int and state[k]>=0 for k in counters),
                'Invalid static observation counters')
        require(all(type(state[k]) is int and state[k]==0 for k in
                    ('sourcePhase','lensPhase','shift','sourceScroll')),
                'Static retained geometry/source changed')
    for before,after in zip(states,states[1:]):
        require(all(before[k]<=after[k] for k in counters),'Static observation counter regressed')
    require(all(states[0][k]==states[-1][k] for k in ('driverSteps','forcedFrames')),
            'Static fixture submitted or requested a frame')
    require(states[2]['frameworkVsyncUs']==r['windowAfterUs'] and
            states[3]['frameworkVsyncUs']==r['windowThroughUs'], 'Static vsync boundaries disagree')
    require(r['cycles']==[] and r['committedPhasesPerSecond']==0,
            'Static window contains timed driver submissions')
    require(observation['sourceExactBefore'] is True and observation['sourceExactAfter'] is True
            and type(observation['compositeBytesEqual']) is bool,'Missing static endpoint evidence')
    require(all(type(r[k]) is int and r[k]>0 for k in ('rssStart','rssEnd')),
            'Missing actual static process memory samples')
    delivery_quiet=True
    if r['motion']=='idle-retained' or 'idleTimingObservation' in r:
        idle_timing_observation(r,states,warmup)
        t=r['idleTimingObservation']
        # A late warmup batch cannot prove new measured work, but neither
        # can it prove silence. Keep the rows and classify conservatively.
        delivery_quiet=not any(b['rowCount'] and b['arrivalUs']>=t['measurementStartUs']
                               for b in t['callbackBatches'])
    return (all(states[2][k]==states[3][k] for k in counters) and
            not r['frameTimingWindow'] and delivery_quiet)


def idle_timing_observation(r, states, warmup):
    """Validate actual timer span, callback delivery and resource observations."""
    require(r.get('workload')==workload_name(r['motion']), 'Wrong idle workload identity')
    t=r['idleTimingObservation']
    require(t['clock']=='fixtureMonotonicStopwatchUs', 'Wrong idle observation clock')
    times=[t[k] for k in ('warmupStartUs','warmupEndUs','measurementStartUs',
                          'measurementEndUs','drainEndUs')]
    require(all(type(v) is int and v>=0 for v in times) and
            all(a<=b for a,b in zip(times,times[1:])), 'Idle observation clock regressed')
    require(times[1]-times[0]>=warmup*1000000 and
            times[1]-times[0]==r['staticObservation']['warmupElapsedUs'] and
            times[3]-times[2]==r['elapsedUs'] and r['elapsedUs']>=r['measurementSeconds']*1000000 and
            times[4]-times[3]>=1500000, 'Idle timer span/drain mismatch')
    require(all(type(s.get('readbacks')) is int and s['readbacks']>=0 for s in states) and
            len({s['readbacks'] for s in states})==1, 'Idle fixture performed a readback')
    offset=0
    previous=0
    for batch in t['callbackBatches']:
        arrival=batch['arrivalUs']
        count=batch['rowCount']
        require(type(arrival) is int and previous<=arrival<=times[-1] and
                type(count) is int and count>=0 and
                type(batch['firstRow']) is int and batch['firstRow']==offset,
                'Invalid idle timing callback delivery record')
        offset+=count
        previous=arrival
    require(offset==len(r['frameTimingRaw']), 'Idle timing callback rows missing or fabricated')
    for frame in r['frameTimingRaw']:
        require(all(type(frame[k]) is int and frame[k]>=0 for k in
                    ('vsyncUs','buildUs','rasterUs','totalUs')), 'Invalid raw idle frame timing')
    resource=r['idleResourceReadings']
    for key,rss in (('start','rssStart'),('end','rssEnd')):
        reading=resource[key]
        require(type(reading['rssBytes']) is int and reading['rssBytes']==r[rss] and
                type(reading['peakRssBytes']) is int and reading['peakRssBytes']>=reading['rssBytes'],
                'Invalid idle process resource observation')
    require(resource['end']['peakRssBytes']>=resource['start']['peakRssBytes'] and
            resource['cpuTimeUs'] is None and resource['gpuTimeUs'] is None,
            'Unobserved or inconsistent resource evidence')
    activity=r['staticObservation']['startCompositeInteriorRgbMae']
    require(type(activity) in (int,float) and math.isfinite(activity) and activity>=0 and
            r['staticObservation']['startConfirmedOptics'] is not False,
            'Missing retained endpoint optical activity evidence')


def validate_report(r, row, proc, exe, entry, seconds, warmup, upstream):
    motion = row.get('motion','animated')
    require(motion in MOTIONS and
            (motion=='animated' or row['freshness']=='retained'), 'Unsupported static cohort')
    if motion in ('idle-retained','static-submission') or 'workload' in r:
        require(r.get('workload')==workload_name(motion), 'Wrong native workload identity')
    require(r['status']=='completed' and r['profile'] is True and r['rankingAllowed'] is False,
            'Incomplete/non-profile/unexpected ranking report')
    require(r['pid']==proc['pid'] and Path(r['exe']).resolve()==exe.resolve(),
            'Native report is not the owned frozen executable')
    require(r['adapter']==row['arm'] and r['freshness']==row['freshness']
            and r['motion']==motion and r['fixture']==entry['id']
            and r['fixtureEntry']==entry and r['upstream']==upstream,
            'Native fixture/adapter identity mismatch')
    if row['arm'] in PINS:
        require(r['configuration']['commit']==PINS[row['arm']],'Wrong competitor commit')
    else:
        require(r['configuration']['blurSigma']==(8 if row['arm']=='stock-blur' else 0),
                'Wrong stock variant')
    require(r['measurementSeconds']==seconds and r['warmupSeconds']==warmup
            and r['elapsedUs']>=seconds*1000000,'Duration mismatch')
    require(r['windowPhysical'][0]>=entry['width'] and r['windowPhysical'][1]>=entry['height'],
            'Native window smaller than fixture')
    require(type(r['refreshHz']) in (int,float) and math.isfinite(r['refreshHz']) and r['refreshHz']>0,
            'Missing actual display refresh evidence')
    require([p['phase'] for p in r['preflight']]==PHASES
            and all(p['sourceExact'] is True for p in r['preflight']),
            'Missing/failed native preflight')
    cycles = r['cycles']
    if motion in IDLE_MODES:
        static_observation(r,warmup)
    else:
        require(cycles,'No committed cycles')
    previous_stamp=r['windowAfterUs']
    for i,c in enumerate(cycles):
        require(c['sourcePhase']==i and c['lensPhase']==(i if motion=='animated' else 0) and c['shift']==
                ((i*2)%320 if row['freshness']=='scroll' else 0)
                and c['cycleUs']>=c['submitUs']>=0,
                'Wrong timed phase/shift/cycle')
        require(previous_stamp<=c['vsyncUs']<=r['windowThroughUs'],'Invalid cycle timestamp sequence')
        previous_stamp=c['vsyncUs']
    require((r['windowThroughUs']>r['windowAfterUs'] and bool(r['frameTimingWindow']) or
             motion in IDLE_MODES and r['windowThroughUs']==r['windowAfterUs'] and not r['frameTimingWindow'])
            and r['frameTimingWindow']==[t for t in r['frameTimingRaw']
            if r['windowAfterUs']<t['vsyncUs']<=r['windowThroughUs']],
            'Raw frame timing window mismatch')
    for t in r['frameTimingWindow']:
        require(all(type(t[k]) is int and t[k]>=0 for k in ('buildUs','rasterUs','totalUs')),
                'Invalid frame timing')
    return (r['windowPhysical'],r['refreshHz'],r['sdk'],r['os'],r['shaderFilterSupported'])


def audit_arm(record, build_index, env, full=False):
    bundle = Path(record['bundle'])
    app = Path(record['app'])
    require(tree(bundle)==record['files'],'Frozen bundle changed')
    require(authored_files(app)==record['source'],'Prepared authored source changed')
    require(sha(app/'pubspec.lock')==record['lockSha256']
            and sha(app/'.dart_tool/package_config.json')==record['configSha256'],
            'Prepared resolution changed')
    p = Path(record['resolution'])
    require(sha(p)==record['resolutionSha256'],'Resolution evidence changed')
    resolution = read_json(p)
    if record['archive']:
        require(verify_archive(record['project'],app.parent,env)==record['archive'],
                'Pinned source archive custody failed')
    if full:
        rows = resolved_packages(app,record['project'],Path(build_index['sdk']),Path(build_index['cache']))
        require(rows==resolution['packages'] and dependencies(rows)==resolution['dependencyFiles'],
                'External resolved dependency tree changed')


def preflight_class(r, comparison, path, entry, reference):
    require(comparison['rankingAllowed'] is False and comparison['existingOpticalGatePassed'] is False,
            'Unexpected comparator ranking/optical gate')
    require(all(p['sourcePixelsExact'] and p['reportedSourceExact'] for p in comparison['phases']),
            'Actual source PNG differs from pinned phase')
    arm = r['adapter']
    control = arm.startswith('stock-')
    size = (entry['width'],entry['height'])
    idle = r['motion'] in IDLE_MODES
    static = r['motion']!='animated'
    caps = ([entry]*len(PHASES) if static else read_json(reference/'manifest.json')['captures'])
    for phase,cap,pre in zip(PHASES,caps,r['preflight']):
        source = read_image(path/f'phase-{phase}-source.png',size)
        comp = read_image(path/f'phase-{phase}-composite.png',size)
        mask = regions(size,cap['layers'][0]['values'],entry['dpr'])[3]
        activity = rgb_metric(source,comp,mask)['mae']
        require(abs(activity-pre['interiorRgbMaeFromSource']) <= 1e-6,
                'Actual optical activity differs from native report')
        if control:
            require((source==comp)==(arm=='stock-no-glass'),'Stock control actual pixels inconsistent')
            require(activity>=.01 if arm=='stock-blur' else activity==0,
                    'Stock control interior activity mismatch')
        else:
            require(activity>=.01 and pre.get('confirmedOptics') is not False,
                    'Native effect absent or explicitly unconfirmed')
    if control:
        optics = 'stockControl'
    elif arm=='g1455':
        start,end = r['diagnosticsStart'],r['diagnosticsEnd']
        counts = [end.get(k) for k in ('opticalPaints','cheapPaints','opaquePaints')]+[
            start.get(k) for k in ('opticalPaints','cheapPaints','opaquePaints')]
        positive = all(type(c) is int and c>=0 for c in counts)
        no_fallback = positive and counts[0]>counts[3] and counts[1]==counts[4] and counts[2]==counts[5]
        optics = ('reportedOpticalPaintsWithoutTimedFallback' if
                  no_fallback and comparison['reportedRealOpticalPathConfirmed']
                  else 'preflightOpticsConfirmedNoNewTimedPaints' if
                  idle and positive and counts[:3]==counts[3:] and
                  comparison['reportedRealOpticalPathConfirmed']
                  else 'nonfallbackUnprovenOrFallbackObserved')
    else:
        optics = 'nonfallbackUnproven'
    f = comparison['freshnessEvidence']
    freshness = ('notApplicableToStockControl' if control else
                 'unchangedRetainedSourceNoChangingContentRequirement' if static else
                 'knownSourceOnlyInvalidationDefect' if
                 arm=='liquid_glass_widgets' and r['freshness']=='scroll'
                 else 'controlledAtlasReportedNotPerTimedDraw' if
                 f['reportedControlledAtlasEvidence'] and f['compositeStepConsistent']
                 else 'sampledTextureFreshnessUnproven')
    idle_observed=(static_observation(r,r['warmupSeconds']) and
          comparison['staticWindowArtifacts']['compositeBytesEqual'] and
          r['diagnosticsStart']==r['diagnosticsEnd']) if idle else None
    return dict(opticalPath=optics, freshness=freshness,
                sourceAndCompositeGatePassed=comparison['sourceAndCompositeGatePassed'],
                timingInterpretation='descriptiveRawOnly',equivalentQuality=False,
                idleMeasured=idle, idleObservedInProbes=idle_observed,
                workload=workload_name(r['motion']),
                rankingAllowed=False, exclusions=comparison['equivalentQualityRankingExcludedReasons'])


def static_oracle(pinned, base, entry):
    """Verify the real phase-zero artifact; never synthesize moving references."""
    require(base['upstream']['commit']==PIN and base['upstream']['fragmentSha256']==FRAGMENT,
            'Wrong pinned manifest')
    for key, path in (('driverSha256',ROOT/'tool/reference_capture/driver.js'),
                      ('fixtureFileSha256',ROOT/'tool/reference_capture/fixtures.json')):
        require(base[key]==sha(path), f'Pinned {key} mismatch')
    dpr=entry['dpr']
    size=(entry['width'],entry['height'])
    require(dpr in (1,2) and size==(320*dpr,224*dpr)
            and entry['id']==f'edge-isolated-{dpr}x' and entry['phase']==0
            and len(entry['layers'])==1, 'Wrong static phase-zero fixture')
    v=entry['layers'][0]['values']
    require(v['uUnit']==dpr and v['uCenter']==[160,112] and
            v['uHalf']==[110,60] and v['uCorners']==[59.5]*4,
            'Unexpected pinned phase-zero geometry')
    return (reference_image(pinned.parent,entry['source'],size),
            reference_image(pinned.parent,entry['composite'],size))


def compare_static(path, pinned):
    """Same pixel thresholds/masks and source-step probe as animated compare.

    Each static retained preflight uses the actual phase-zero oracle; the
    filenames are sample indices, not distinct reference geometries.
    """
    r=read_json(path/'report.json')
    base=read_json(pinned)
    entries=[e for e in base['captures'] if e['id']==r['fixture']]
    require(len(entries)==1 and r['fixtureEntry']==entries[0] and
            r['upstream']==base['upstream'] and r['status']=='completed' and
            r['profile'] is True and r['rankingAllowed'] is False and
            r['motion'] in (*IDLE_MODES,'static-submission') and r['freshness']=='retained', 'Static oracle identity mismatch')
    entry=entries[0]
    src,ref=static_oracle(pinned,base,entry)
    size=(entry['width'],entry['height'])
    masks=regions(size,entry['layers'][0]['values'],entry['dpr'])
    require([p['phase'] for p in r['preflight']]==PHASES,'Wrong static preflight samples')
    rows=[]
    for pre in r['preflight']:
        phase=pre['phase']
        paths={k:path/f'phase-{phase}-{k}.png' for k in ('source','composite')}
        actual_source,actual=(read_image(paths[k],size) for k in ('source','composite'))
        same=actual_source==src
        m=measure(src,ref,actual,size,masks)
        rows.append(dict(phase=phase,referenceMotionPhase=0,sourceShiftLogical=0,
            sourcePixelsExact=same,reportedSourceExact=pre['sourceExact'],
            reportedConfirmedOptics=pre.get('confirmedOptics'),
            adapterPngSha256={k:sha(p) for k,p in paths.items()},
            referencePngSha256={k:entry[k]['sha256'] for k in paths},**m,
            passedCompositeGate=same and pre['sourceExact'] is True and m['passedCompositeMetrics']))
    idle=r['motion'] in IDLE_MODES
    if idle:
        static_observation(r,r['warmupSeconds'])
    endpoint_composites=[]
    endpoints=[]
    for name in (('start','end') if idle else ()):
        paths={k:path/f'static-{name}-{k}.png' for k in ('source','composite')}
        actual_source,actual=(read_image(paths[k],size) for k in ('source','composite'))
        require(actual_source==src,'Actual static endpoint source differs from phase zero')
        endpoint_composites.append(actual)
        m=measure(src,ref,actual,size,masks)
        if name=='start' and 'idleTimingObservation' in r:
            activity=rgb_metric(actual_source,actual,masks[3])['mae']
            require(abs(activity-r['staticObservation']['startCompositeInteriorRgbMae'])<=1e-6,
                    'Retained phase-zero preflight activity disagrees with endpoint PNG')
            require(activity==0 and actual==actual_source if r['adapter']=='stock-no-glass' else activity>=.01,
                    'Retained phase-zero optical preflight missing actual expected effect')
        endpoints.append(dict(endpoint=name,sourcePixelsExact=True,
            pngSha256={k:sha(p) for k,p in paths.items()},**m))
    equal=endpoint_composites[0]==endpoint_composites[1] if idle else None
    if idle:
        require(equal==r['staticObservation']['compositeBytesEqual'],'Static endpoint pixel equality report disagrees')
    fresh=compare_freshness(path,r,src,ref,size,entry['dpr'],masks)
    passed=all(p['passedCompositeGate'] for p in rows) and all(p['passedCompositeMetrics'] for p in endpoints)
    confirmed=r['adapter']=='g1455' and all(
        p.get('confirmedOptics') is True and (p.get('diagnostics',{}).get('opticalPaints') or 0)>0
        and p['diagnostics'].get('hasProxy') is True and p['diagnostics'].get('cheapPaints')==0
        and p['diagnostics'].get('opaquePaints')==0 for p in r['preflight'])
    reasons=['Actual transparent optical layer absent; silhouette and layer alpha unmeasured.',
             'Static timed source is held; post-probe timed texture custody is unverified.',
             ('Timer-only idle observation is limited to engine timings and passive probes; independently retained layer/GPU work and presentation are unmeasured.' if idle else
              'Stationary driver submissions are not an idle observation; no idle endpoints are asserted.')]
    if idle and not equal: reasons.append('Static before/after composite bytes differ.')
    if not passed: reasons.append('At least one static phase-zero composite/source gate failed.')
    if r['adapter'].startswith('stock-'): reasons.append('Stock control is not a glass renderer.')
    if not confirmed: reasons.append('Real optical path unconfirmed by public per-phase diagnostics.')
    if not fresh['compositeStepConsistent']: reasons.append('Untimed composite source-step evidence inconclusive or failed.')
    if not fresh['reportedControlledAtlasEvidence']: reasons.append('Sampled-texture freshness unproven.')
    return dict(status='completed',adapter=r['adapter'],configuration=r['configuration'],
        fixture=r['fixture'],freshness='retained',motion=r['motion'],dpr=entry['dpr'],
        workload=workload_name(r['motion']),
        sourceAndCompositeGatePassed=passed,phases=rows,freshnessEvidence=fresh,
        staticWindowArtifacts=dict(endpoints=endpoints,compositeBytesEqual=equal),
        reportedRealOpticalPathConfirmed=confirmed,existingOpticalGatePassed=False,
        layerGateStatus='unmeasured',rankingAllowed=False,
        equivalentQualityRankingExcludedReasons=reasons,
        manifestSha256={'adapter':sha(path/'report.json'),'pinned':sha(pinned)},
        scope=('Untimed fixed phase-zero composite samples and endpoints, separate source-step probe and timer-only static observation; no GPU/presentation or ranking claim.' if idle else
               'Untimed fixed phase-zero composite samples and source-step probe; stationary explicit frame submission; no idle/GPU/presentation or ranking claim.'))


def validate_reference(directory, cohort, base, entry):
    """Reject mismatched or corrupt references before any native trial."""
    r = read_json(directory/'manifest.json')
    require(r['status']=='completed' and r['fixture']==entry['id'] and r['freshness']==cohort
            and r['upstream']==base['upstream'] and r['phases']==PHASES,
            f'Incompatible {cohort} reference')
    for key, path in (
        ('driverSha256', ROOT/'tool/reference_capture/driver.js'),
        ('fixtureFileSha256', ROOT/'tool/reference_capture/fixtures.json'),
        ('launcherSha256', HERE.parent/'capture_fixture_phases.mjs'),
    ):
        require(r[key]==sha(path), f'Reference {key} mismatch')
    for key in ('driverSha256','fixtureFileSha256'):
        require(r[key]==base[key], f'Reference pinned {key} mismatch')
    require([c['motionPhase'] for c in r['captures']]==PHASES,'Missing reference phases')
    size = (entry['width'],entry['height'])
    dpr = entry['dpr']
    source = reference_image(PINNED.parent,entry['source'],size)
    composite = reference_image(PINNED.parent,entry['composite'],size)
    v0 = entry['layers'][0]['values']
    for phase,cap in zip(PHASES,r['captures']):
        shift=(phase*2)%320 if cohort=='scroll' else 0
        require(cap['id']==f'phase-{phase}' and cap['phase']==cap['sourceShiftLogical']==shift
                and cap['dpr']==dpr and (cap['width'],cap['height'])==size
                and len(cap['layers'])==1,'Reference capture identity mismatch')
        v=cap['layers'][0]['values']
        require({k:x for k,x in v.items() if k!='uCenter'}==
                {k:x for k,x in v0.items() if k!='uCenter'},'Reference uniform mismatch')
        center=(160+16*math.sin(phase*math.pi/60),112)
        require(len(v['uCenter'])==2 and all(abs(a*v['uUnit']/dpr-b)<=1e-6
                    for a,b in zip(v['uCenter'],center)),'Reference moving center mismatch')
        require(reference_image(directory,cap['source'],size)==wrap_source(source,size,shift,dpr),
                'Reference wrapped source mismatch')
        pixels=reference_image(directory,cap['composite'],size)
        if phase==0:
            require(pixels==composite,'Reference phase-zero composite differs from pin')


def trials(args):
    build_root=assert_d(args.build)
    out=assert_d(args.out,fresh=True)
    require(not out.is_relative_to(build_root) and not build_root.is_relative_to(out),
            'Build and trial roots must be separate')
    b=read_json(build_root/'build-index.json')
    require(b['status'] in ('completed','partialBuild'),'Invalid build batch')
    expected=[arm for project in b['projects'] for arm in ARMS[project]]
    arms=[a for a in expected if a in b['arms']]
    require(arms,'No built arms')
    require(set(b['arms'])==set(arms),'Unknown build arm')
    if b['status']=='completed':
        require(arms==expected,'Completed build index missing expected arm')
    if b['status']=='partialBuild':
        require(args.allow_partial_build,'Partial build; explicitly opt in to incomplete descriptive trials')
    base=read_json(PINNED)
    require(base['upstream']['commit']==PIN and base['upstream']['fragmentSha256']==FRAGMENT,'Wrong pinned manifest')
    entry=next(e for e in base['captures'] if e['id']==args.fixture)
    motion=args.motion
    if motion!='animated':
        require(args.reference_retained is None and args.reference_scroll is None,
                'Static retained cohort uses only the exact pinned phase-zero oracle; omit moving reference arguments')
        static_oracle(PINNED,base,entry)
        original_refs={}
    else:
        require(args.reference_retained is not None and args.reference_scroll is not None,
                'Animated cohorts require both moving reference directories')
        original_refs={'retained':args.reference_retained.resolve(),'scroll':args.reference_scroll.resolve()}
    ref_hashes={}
    for cohort,dir in original_refs.items():
        validate_reference(dir,cohort,base,entry)
        ref_hashes[cohort]=tree(dir)
    out.mkdir(parents=True)
    env=make_env(out/'temp')
    env['PUB_CACHE']=b['cache']
    rows=[]
    plan=list(trial_plan(arms,motion))
    status=dict(status='running',rankingAllowed=False,unsupported=UNSUPPORTED,
                unavailableArms=[a for a in expected if a not in arms], buildFailures=b['failures'],
                buildIndexSha256=sha(build_root/'build-index.json'),fixture=args.fixture,
                selectedProjects=b['projects'],referenceOriginalPaths={k:str(v) for k,v in original_refs.items()},
                referenceHashes=ref_hashes,motion=motion,idleCohortRequested=motion in IDLE_MODES,
                idleMeasured=False,idleTrialsMeasured=0,
                workload=workload_name(motion),
                seconds=args.seconds,warmup=args.warmup,plan=plan,rows=rows,startedUtc=utc())
    try:
        sdk=check_sdk(Path(b['sdk']),env)
        check_machine_version(b['sdkVersion'],sdk)
        check_machine_version(b['sdkVersionAfter'],sdk)
        # Retain the actual reference inputs, not just pointers to another run.
        refs={}
        (out/'reference').mkdir()
        for cohort,directory in original_refs.items():
            refs[cohort]=out/'reference'/cohort
            shutil.copytree(directory,refs[cohort])
            require(tree(refs[cohort])==ref_hashes[cohort] and tree(directory)==ref_hashes[cohort],
                    'Copied moving reference changed')
        pinned_dir=out/'reference'/'pinned'
        pinned_dir.mkdir()
        pinned=pinned_dir/'manifest.json'
        shutil.copyfile(PINNED,pinned)
        for kind in ('source','composite'):
            name=entry[kind]['file']
            require(Path(name).name==name,'Unexpected pinned PNG path')
            shutil.copyfile(PINNED.parent/name,pinned_dir/name)
        require(read_json(pinned)==base,'Pinned manifest copy mismatch')
        for kind in ('source','composite'):
            reference_image(pinned_dir,entry[kind],(entry['width'],entry['height']))
        pinned_hashes=tree(pinned_dir)
        status['pinnedReferenceHashes']=pinned_hashes
        if motion!='animated':
            static_oracle(pinned,base,entry)
        check_files(b['inputs'])
        check_files(b['tools'])
        check_sdk(sdk,env)
        require(tree(build_root/'input-snapshot')==b['inputSnapshot'] and
                tree(build_root/'evidence',allow_empty=True)==b['evidenceFiles'],
                'Build evidence changed')
        for a in arms:
            audit_arm(b['arms'][a],b,env,full=True)
        (out/'runs').mkdir()
        (out/'comparisons').mkdir()
        (out/'logs').mkdir()
        power=capture([command_path('powercfg.exe'),'/getactivescheme'],env)
        (out/'power-before.txt').write_bytes(power)
        identity=None
        for i,row in enumerate(plan,1):
            arm=row['arm']
            name=f"{i:02d}-{row['freshness']}-{row['repetition']}-{arm}"
            print(f'{i}/{len(plan)} {name}',flush=True)
            result=dict(row,name=name,status='running')
            rows.append(result)
            record=b['arms'][arm]
            require(sha(build_root/'build-index.json')==status['buildIndexSha256'],'Build index changed')
            check_files(b['inputs'])
            check_files(b['tools'])
            audit_arm(record,b,env)
            if motion=='animated':
                require(tree(refs[row['freshness']])==ref_hashes[row['freshness']],'Reference changed')
            require(tree(pinned_dir)==pinned_hashes,'Pinned reference snapshot changed')
            bundle=Path(record['bundle'])
            exe=bundle/'competitive_adapter.exe'
            path=out/'runs'/name
            try:
                proc=run_owned([exe,f'--manifest={pinned}',f'--output={path}',
                    f'--fixture={args.fixture}',f"--freshness={row['freshness']}",
                    f"--motion={row['motion']}",f'--seconds={args.seconds}',f'--warmup={args.warmup}'],
                    bundle,env,out/'logs'/name,args.seconds+args.warmup+150,visible=True)
                require(proc['status']=='exited','Native process failed')
                r=read_json(path/'report.json')
                current=validate_report(r,row,proc,exe,entry,args.seconds,args.warmup,base['upstream'])
                require(identity is None or current==identity,'Native display/SDK/backend identity changed')
                identity=current
                reference=refs[row['freshness']] if motion=='animated' else pinned_dir
                comparison=(compare(path,reference,pinned) if motion=='animated' else compare_static(path,pinned))
                write(out/'comparisons'/f'{name}.json',comparison)
                result.update(preflight_class(r,comparison,path,entry,reference))
                result['status']='completedDescriptive'
                result['reportSha256']=sha(path/'report.json')
                result['comparisonSha256']=sha(out/'comparisons'/f'{name}.json')
            except UncertainProcessState as e:
                result.update(status='failed',error=str(e),rankingAllowed=False)
                raise
            except Exception as e:
                result.update(status='failed',error=str(e),rankingAllowed=False)
                print(f'{name}: {e}',file=sys.stderr,flush=True)
            finally:
                if path.exists():
                    result['rawFiles']=tree(path,allow_empty=True)
                write(out/'logs'/f'{name}-result.json',result)
            # A pixel mismatch is not a process failure; preserve all planned
            # raw trials, including excluded ones, without retuning quality.
            audit_arm(record,b,env)
        check_files(b['inputs'])
        check_files(b['tools'])
        check_sdk(sdk,env)
        require(tree(build_root/'input-snapshot')==b['inputSnapshot'] and
                tree(build_root/'evidence',allow_empty=True)==b['evidenceFiles'],
                'Build evidence changed')
        require(sha(build_root/'build-index.json')==status['buildIndexSha256'],'Build index changed')
        for a in arms:
            audit_arm(b['arms'][a],b,env,full=True)
        for cohort in refs:
            require(tree(refs[cohort])==ref_hashes[cohort] and
                    tree(original_refs[cohort])==ref_hashes[cohort],'Reference changed')
        require(tree(pinned_dir)==pinned_hashes,'Pinned reference snapshot changed')
        after=capture([command_path('powercfg.exe'),'/getactivescheme'],env)
        (out/'power-after.txt').write_bytes(after)
        require(after==power,'Power scheme changed')
        for result in rows:
            path=out/'runs'/result['name']
            if 'rawFiles' in result:
                require(tree(path,allow_empty=True)==result['rawFiles'],'Raw trial artifacts changed')
            if 'comparisonSha256' in result:
                require(sha(out/'comparisons'/f"{result['name']}.json")==result['comparisonSha256'],
                        'Comparison changed')
        status['status']='completedDescriptive' if (len(rows)==len(plan)
            and all(r['status']=='completedDescriptive' for r in rows)
            and not status['unavailableArms']) else 'partialDescriptive'
    except BaseException as e:
        status.update(status='failed',error=str(e))
        raise
    finally:
        status['idleTrialsMeasured']=sum(r.get('status')=='completedDescriptive' and
                                        r.get('idleMeasured') is True for r in rows)
        status['idleMeasured']=status['idleTrialsMeasured']>0
        status['completedUtc']=utc()
        write(out/'trial-index.json',status)
        # Temp is deliberately excluded; preserve every raw result/log.
        evidence={p:tree(out/p,allow_empty=True) for p in
                  ('runs','comparisons','logs','reference') if (out/p).is_dir()}
        evidence['topLevel']=file_map([p for p in out.iterdir() if p.is_file()])
        write(out/'evidence-hashes.json',evidence)
    return 0 if status['status']=='completedDescriptive' else 1


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest='action',required=True)
    b=sub.add_parser('build')
    b.add_argument('--out',required=True,type=Path)
    b.add_argument('--flutter-root',required=True,type=Path,help='Explicit pinned Flutter 3.50.4 SDK on D:')
    b.add_argument('--projects',nargs='+',choices=PROJECTS,default=list(PROJECTS))
    b.add_argument('--locks',type=Path,help='Optional approved <project>/pubspec.lock directory')
    t=sub.add_parser('trials')
    t.add_argument('--build',required=True,type=Path)
    t.add_argument('--out',required=True,type=Path)
    t.add_argument('--fixture',choices=('edge-isolated-1x','edge-isolated-2x'),default='edge-isolated-1x')
    t.add_argument('--motion',choices=MOTIONS,default='animated',
                   help='idle-retained observes timer-only retained phase zero; static is its legacy spelling; static-submission explicitly submits stationary frames')
    t.add_argument('--reference-retained',type=Path)
    t.add_argument('--reference-scroll',type=Path)
    t.add_argument('--seconds',type=int,choices=range(30,121),default=30)
    t.add_argument('--warmup',type=int,choices=range(5,31),default=5)
    t.add_argument('--allow-partial-build',action='store_true')
    args=parser.parse_args()
    try:
        return build(args) if args.action=='build' else trials(args)
    except (OSError,ValueError,KeyError,TypeError,subprocess.SubprocessError,UncertainProcessState) as error:
        print(f'Blocked: {error}',file=sys.stderr)
        return 1


if __name__=='__main__':
    raise SystemExit(main())
