"""Build a local unsigned Android release from a reviewed portable snapshot.

No signing, device installation, online Gradle resolution or publication.
Run only in the exclusive SDK/build slot. Gradle cache copying is explicit;
the shared Gradle home is never selected for execution.
"""
from __future__ import annotations

import argparse
import contextlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import zipfile

from prepare_flutter_docs import ROOT, stage
from prepare_standard_motion_build import (
    checked_path, dependencies, member, require, run_step, sdk_version,
    sha, verify_sdk_files, verify_source, write, now, file_tree,
)

sys.path.insert(0, str(ROOT / 'tool'))
from audit_release_inputs import tracked_objects, checkout_matches_blob, read_payload

ANDROID = 'pkg/liquidglass_ui/example/android'
UNSIGNED_PROPERTY = '-PliquidglassUiUnsignedAcceptance=true'
APK_SIGNING_MAGIC = b'APK Sig Block 42'
SDK_VERSION = '36'
NDK_VERSION = '28.2.13676358'
GRADLE_VERSION = '9.5.0'


def signing_tasks(log):
    # Gradle dry-run rows are ':project:task SKIPPED'. Reject explicit signing
    # or signing validation; harmless metadata task names are not signing.
    tasks = re.findall(r'^(:\S+)\s+SKIPPED\s*$', log, flags=re.MULTILINE)
    require(tasks and any(t.endswith(':assembleRelease') for t in tasks),
            'Missing actual release dry-run task graph')
    return [t for t in tasks if re.match(r'^(?:sign|validateSigning)', t.rsplit(':', 1)[-1], re.I)]


def inspect_unsigned_apk(path):
    with zipfile.ZipFile(path) as apk:
        names = apk.namelist()
        require(len(names) == len(set(names)), 'Duplicate APK member')
        require(not any(re.fullmatch(r'META-INF/(?:[^/]+\.(?:RSA|DSA|EC|SF)|SIG-[^/]+)', n, re.I)
                        for n in names), 'APK contains v1 signing entries')
        require('AndroidManifest.xml' in names and 'classes.dex' in names,
                'Missing Android application members')
        for abi in ('armeabi-v7a', 'arm64-v8a', 'x86_64'):
            require(f'lib/{abi}/libapp.so' in names and f'lib/{abi}/libflutter.so' in names,
                    f'Missing compiled Flutter ABI: {abi}')
        require('assets/flutter_assets/NOTICE.md' in names, 'Missing bundled notice')
        notice = apk.read('assets/flutter_assets/NOTICE.md')
        central = apk.start_dir
    require(central >= len(APK_SIGNING_MAGIC), 'Malformed APK central directory')
    with path.open('rb') as stream:
        stream.seek(central - len(APK_SIGNING_MAGIC))
        require(stream.read(len(APK_SIGNING_MAGIC)) != APK_SIGNING_MAGIC,
                'APK contains v2/v3 signing block')
    import hashlib
    return {'members': len(names), 'sha256': sha(path), 'bytes': path.stat().st_size,
            'noticeSha256': hashlib.sha256(notice).hexdigest(), 'abiCount': 3}


def verify_resolution(before, after):
    for key in ('pin', 'sourceDigest', 'staged', 'packageConfigSha256',
                'pubspecSha256', 'lockSha256', 'packageConfigVersion'):
        require(before[key] == after[key], f'Android build changed resolution: {key}')
    old = {p['name']: p for p in before['packages']}
    new = {p['name']: p for p in after['packages']}
    require(old.keys() == new.keys(), 'Android build changed resolved packages')
    changes = []
    for name, value in old.items():
        other = new[name]
        if name not in ('liquidglass_ui', 'liquidglass_ui_example'):
            require(value == other, f'External Dart dependency changed: {name}')
            continue
        for key in ('rootPath', 'packageUri', 'languageVersion'):
            require(value[key] == other[key], f'Local package identity changed: {name}')
        a = {r['relativePath']: r for r in value['files']}
        b = {r['relativePath']: r for r in other['files']}
        changes.extend({'package': name, 'path': p, 'before': a.get(p), 'after': b.get(p)}
                       for p in sorted(a.keys() | b.keys()) if a.get(p) != b.get(p))
    return changes


def reviewed_android(identity, head):
    require(identity.get('reviewedSourceMembership') is True, 'Reviewed base snapshot required')
    require(re.fullmatch(r'[0-9a-f]{40}', head), 'Exact Android Git commit required')
    whole = tracked_objects(ROOT, head, 'pkg/liquidglass_ui')
    base = identity['reviewedGitBlobs']
    selected_dirs = ('lib/', 'shaders/', 'test/', 'example/lib/', 'example/assets/',
                     'example/shaders/', 'example/web/', 'example/tool/', 'example/test/',
                     'example/integration_test/', 'example/windows/runner/')
    selected = {name: oid for name, oid in whole.items()
                if name in base or name.startswith(selected_dirs)}
    require(selected == base,
            'Android commit differs from the base snapshot authored membership')
    android = tracked_objects(ROOT, head, ANDROID)
    payload = {}
    for name, oid in android.items():
        data = read_payload(ROOT / ANDROID, name)
        require(checkout_matches_blob(name, data, oid), f'Android source differs from Git: {name}')
        payload[name] = data
    require(b'liquidglassUiUnsignedAcceptance' in payload['app/build.gradle.kts'],
            'Explicit unsigned release configuration missing')
    return android, payload


def validate(args):
    require(os.name == 'nt', 'Windows local Android acceptance only')
    identity_path, out, sdk, android_sdk, java, gradle, cache = map(checked_path, (
        args.source_identity, args.out, args.sdk, args.android_sdk, args.java_home,
        args.gradle, args.gradle_cache))
    require(out.drive.upper() == 'D:' and not out.exists(), 'Use fresh isolated D: output')
    require(not out.is_relative_to(identity_path.parent) and not out.is_relative_to(ROOT),
            'Output overlaps source or repository')
    identity, _ = verify_source(identity_path)
    verify_sdk_files(sdk)
    flutter = member(sdk, 'bin/flutter.bat')
    require(gradle.is_file() and gradle.name == 'gradle.bat'
            and gradle.parent.parent.name == f'gradle-{GRADLE_VERSION}', 'Wrong Gradle distribution')
    require((java / 'bin/java.exe').is_file(), 'Missing selected Java launcher')
    require((android_sdk / f'platforms/android-{SDK_VERSION}/android.jar').is_file()
            and (android_sdk / f'ndk/{NDK_VERSION}/source.properties').is_file(), 'Pinned Android SDK/NDK missing')
    require(cache.name == 'modules-2' and (cache / 'files-2.1').is_dir(), 'Expected cached Gradle modules-2')
    require(not out.is_relative_to(cache) and not cache.is_relative_to(out), 'Output overlaps Gradle cache')
    android, payload = reviewed_android(identity, args.android_head)
    out.mkdir()
    report = {'status': 'partial', 'startedUtc': now(), 'sourceIdentity': str(identity_path),
              'sourceDigest': identity['sourceDigest'], 'sourceIdentitySha256': sha(identity_path),
              'androidHead': args.android_head, 'androidGitBlobs': android,
              'sdk': str(sdk), 'gradle': str(gradle), 'java': str(java), 'androidSdk': str(android_sdk),
              'gradleCacheSource': str(cache), 'signingAllowed': False, 'distributionApproved': False}
    report_path = out / 'validation.json'
    write(report_path, report)
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            stage(out / 'stage', True, identity_path)
        copied = out / 'stage/source-identity.json'
        package = out / 'stage/liquidglass_ui'
        example = package / 'example'
        android_root = example / 'android'
        import hashlib
        for name, data in payload.items():
            dest = android_root / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(data)
        authored = {name: hashlib.sha256(data).hexdigest() for name, data in payload.items()}
        report['androidAuthoredSha256'] = authored
        temp = out / 'temp'; temp.mkdir()
        home = out / 'gradle-home'; home.mkdir()
        # Only dependency cache bytes, not user init scripts, properties,
        # daemons or credentials. Copy without lock/gc files, never link.
        cache_files = file_tree(cache)
        excluded = lambda name: name.endswith('.lock') or name.endswith('/gc.properties') or name == 'gc.properties'
        cache_bytes = sum(row['bytes'] for name, row in cache_files.items() if not excluded(name))
        require(shutil.disk_usage(out).free > cache_bytes + 10 * 1024**3, 'Insufficient free D: for cache and build')
        for name, record in cache_files.items():
            if excluded(name):
                continue
            dest = home / 'caches/modules-2' / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(cache / name, dest)
            require(sha(dest) == record['sha256'], f'Gradle cache copy drift: {name}')
        write(out / 'gradle-cache-inputs.json', {name: row for name, row in cache_files.items() if not excluded(name)})
        env = dict(os.environ, TEMP=str(temp), TMP=str(temp), CI='true', FLUTTER_SUPPRESS_ANALYTICS='true',
                   FLUTTER_ROOT=str(sdk), JAVA_HOME=str(java), ANDROID_HOME=str(android_sdk),
                   ANDROID_SDK_ROOT=str(android_sdk), GRADLE_USER_HOME=str(home))
        for key in ('GRADLE_OPTS', 'JAVA_OPTS', 'JAVA_TOOL_OPTIONS', '_JAVA_OPTIONS', 'JDK_JAVA_OPTIONS'):
            env.pop(key, None)
        for key in list(env):
            if key.startswith('ORG_GRADLE_PROJECT_'):
                env.pop(key)
        env['PATH'] = os.pathsep.join((str(sdk / 'bin'), str(java / 'bin'), env['PATH']))
        def step(key, argv, cwd, timeout):
            report.setdefault('commands', {})[key] = [str(x) for x in argv]
            run_step(argv, cwd, out / (key + '.log'), report, key, timeout, env)
            verify_sdk_files(sdk)
        step('flutter-version', [str(flutter), '--version', '--machine'], example, 120)
        sdk_version(json.loads((out / 'flutter-version.log').read_text(encoding='utf-8-sig')), sdk)
        step('package-pub', [str(flutter), 'pub', 'get', '--offline', '--enforce-lockfile'], package, 300)
        step('example-pub', [str(flutter), 'pub', 'get', '--offline', '--enforce-lockfile'], example, 300)
        verify_source(copied)
        (android_root / 'local.properties').write_text(
            f'flutter.sdk={sdk.as_posix()}\nsdk.dir={android_sdk.as_posix()}\nflutter.versionName=0.0.1\nflutter.versionCode=1\n',
            encoding='utf-8')
        before = dependencies(copied, example)
        write(out / 'dependency-before.json', before)
        common = [str(gradle), '--offline', '--no-daemon', '--max-workers=1',
                  '--project-cache-dir', str(out / 'gradle-project-cache'),
                  '-Dorg.gradle.jvmargs=-Xmx2048m -XX:MaxMetaspaceSize=768m',
                  '-Pkotlin.compiler.execution.strategy=in-process', UNSIGNED_PROPERTY,
                  '-Ptarget=lib/main.dart', '-Ptarget-platform=android-arm,android-arm64,android-x64',
                  '-Pbase-application-name=android.app.Application', '--console=plain']
        step('gradle-version', [str(gradle), '--version'], android_root, 120)
        require(re.search(r'^Gradle 9\.5\.0\s*$', (out / 'gradle-version.log').read_text(encoding='utf-8-sig'), re.M),
                'Actual Gradle version mismatch')
        step('dry-run', [*common, ':app:assembleRelease', '--dry-run'], android_root, 600)
        require(not signing_tasks((out / 'dry-run.log').read_text(encoding='utf-8-sig')),
                'Release task graph includes signing tasks; not executing')
        step('release-runtime-dependencies', [*common, ':app:dependencies', '--configuration', 'releaseRuntimeClasspath'], android_root, 600)
        step('assemble-unsigned', [*common, ':app:assembleRelease'], android_root, 2400)
        apks = list((example / 'build/app/outputs/apk/release').glob('*.apk'))
        require(len(apks) == 1, 'Expected one actual unsigned release APK')
        require(not list((example / 'build/app/outputs').rglob('*.idsig')), 'APK contains a v4 signature sidecar')
        result = inspect_unsigned_apk(apks[0])
        require(result['noticeSha256'] == identity['files']['example/NOTICE.md'], 'Bundled notice differs')
        report['apk'] = {'path': str(apks[0]), **result}
        verify_source(copied)
        require(sha(identity_path) == report['sourceIdentitySha256'], 'Original identity changed')
        for name, digest in authored.items():
            require(sha(member(android_root, name)) == digest, f'Android authored bytes changed: {name}')
        after = dependencies(copied, example)
        write(out / 'dependency-after.json', after)
        write(out / 'local-generated-delta.json', verify_resolution(before, after))
        report['status'] = 'compiled-unsigned'
        report['limitation'] = ('Local unsigned APK and Dart dependency custody only; cached Gradle inputs and '
                                'releaseRuntimeClasspath listing retained, not an exhaustive Maven/NDK provenance '
                                'attestation. No installation, device execution or distribution approval.')
    except BaseException as exc:
        report['failure'] = str(exc)
        raise
    finally:
        report['finishedUtc'] = now()
        report['evidence'] = {p.name: sha(p) for p in out.iterdir() if p.is_file() and p != report_path}
        write(report_path, report, 'w')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ('source-identity', 'out', 'sdk', 'android-sdk', 'java-home', 'gradle', 'gradle-cache'):
        parser.add_argument('--' + option, type=Path, required=True)
    parser.add_argument('--android-head', required=True)
    validate(parser.parse_args())
