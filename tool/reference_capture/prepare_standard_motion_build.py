#!/usr/bin/env python3
"""Prepare or reverify an isolated, pinned diagnostic web build (no browser)."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'competitive_benchmark'))
from create_dependency_manifest import (  # noqa: E402
    PIN, build_manifest, checked_path, is_reparse, verify_build_transition,
)
from run_catalog_matrix import SDK, require, sha, read, now, terminate_owned_runner

TARGET = 'lib/docs_motion_observation_main.dart'
BUILD = 'build/docs-standard-motion-web'
ARGS = ['build', 'web', '--release', '--no-web-resources-cdn', '--no-pub',
        '--target', TARGET, '--output', BUILD]
REQUIRED = ('example/' + TARGET, 'example/lib/docs_main.dart',
            'example/tool/catalog_standard_motion_capture.mjs',
            'example/pubspec.yaml', 'example/pubspec.lock')


def tool_hashes():
    here = Path(__file__).resolve().parent
    return {name: sha(here / name) for name in ('prepare_standard_motion_build.py', 'run_catalog_matrix.py',
                                               '../competitive_benchmark/create_dependency_manifest.py')}


def write(path, value, mode='x'):
    with path.open(mode, encoding='utf-8') as stream:
        json.dump(value, stream, indent=2)
        stream.write('\n')


def member(root, name):
    require(isinstance(name, str) and not any(c in name for c in '\\:\0')
            and all(s not in ('', '.', '..') for s in name.split('/')),
            f'Unsafe member: {name}')
    p = checked_path(root / name)
    require(p.is_file() and p.is_relative_to(root), f'Missing member: {p}')
    return p


def file_tree(root):
    root = checked_path(root)
    require(root.is_dir(), f'Missing tree: {root}')
    files = {}
    for directory, dirs, names in os.walk(root, followlinks=False):
        for name in dirs + names:
            require(not is_reparse(Path(directory) / name), 'Reparse tree member')
        for name in names:
            p = Path(directory) / name
            require(p.is_file(), f'Non-file member: {p}')
            files[p.relative_to(root).as_posix()] = {'bytes': p.stat().st_size, 'sha256': sha(p)}
    return files


def verify_source(identity_path):
    identity_path = checked_path(identity_path)
    identity = read(identity_path)
    staged = checked_path(Path(identity['staged']))
    require(identity['pin'] == PIN and identity['includesValidation'] is True
            and staged == identity_path.parent / 'liquidglass_ui'
            and re.fullmatch(r'[0-9a-f]{40}', identity['mainHead']), 'Unexpected staged identity')
    files = identity['files']
    digest = hashlib.sha256(json.dumps(files, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
    require(len(files) == identity['sourceCount'] and digest == identity['sourceDigest'], 'Source digest mismatch')
    require(all(k in files for k in REQUIRED), 'Missing diagnostic source')
    require(identity['originalExampleLock'] == files['example/pubspec.lock'], 'Frozen lock identity mismatch')
    for name, expected in files.items():
        require(sha(member(staged, name)) == expected, f'Source changed: {name}')
    for directory in ('lib', 'shaders', 'example/lib', 'example/assets', 'example/shaders',
                      'example/web', 'example/tool', 'test', 'example/test',
                      'example/integration_test', 'example/windows/runner'):
        if (staged / directory).exists():
            require(all(directory + '/' + name in files for name in file_tree(staged / directory)),
                    f'Unmanifested authored file: {directory}')
    return identity, staged / 'example'


def dependencies(identity_path, example):
    return build_manifest(example / '.dart_tool/package_config.json', example / 'pubspec.yaml',
                          example / 'pubspec.lock', identity_path)


def sdk_version(version, sdk):
    require(all(version.get(k) == v for k, v in SDK.items())
            and version.get('frameworkVersion') == '3.50.4'
            and checked_path(Path(version['flutterRoot'])) == sdk, 'SDK version differs from pin')


def verify_sdk_files(sdk):
    head = subprocess.run(['git', '-C', str(sdk), 'rev-parse', 'HEAD'], capture_output=True,
                          text=True, check=True, timeout=15).stdout.strip()
    require(head == SDK['frameworkRevision'], 'Flutter HEAD differs from pin')
    for path, value in [('bin/internal/engine.version', SDK['engineRevision']),
                        ('bin/cache/engine.stamp', SDK['engineRevision']),
                        ('bin/cache/engine-dart-sdk.stamp', SDK['engineRevision']),
                        ('bin/cache/dart-sdk/version', SDK['dartSdkVersion'])]:
        require(member(sdk, path).read_text().strip() == value, f'SDK stamp differs: {path}')


def verify_build(report_path):
    report_path = checked_path(report_path)
    report = read(report_path)
    require(report['status'] == 'prepared' and report['finishedUtc'], 'Build not successfully prepared')
    require(report['toolHashes'] == tool_hashes(), 'Preparation tooling changed')
    identity_path = checked_path(Path(report['sourceIdentity']))
    identity, example = verify_source(identity_path)
    require(report['sourceDigest'] == identity['sourceDigest'] and sha(identity_path) == report['sourceIdentitySha256'],
            'Build source binding mismatch')
    sdk = checked_path(Path(report['sdk']))
    verify_sdk_files(sdk)
    files = report['evidence']
    required = {'flutter-version.json', 'build.log', 'dependency-before.json', 'dependency-after.json',
                'dependency-transition.json', 'build-tree.json'}
    require(set(files) == required, 'Incomplete preparation evidence')
    for name, digest in files.items():
        require(sha(member(report_path.parent, name)) == digest, f'Preparation evidence changed: {name}')
    sdk_version(read(report_path.parent / 'flutter-version.json'), sdk)
    require(report['arguments'] == ARGS and report['buildExitCode'] == 0 and report['versionExitCode'] == 0,
            'Wrong diagnostic build command or unsuccessful exit')
    before = read(report_path.parent / 'dependency-before.json')
    after = read(report_path.parent / 'dependency-after.json')
    transition = verify_build_transition(before, after, identity)
    require(transition == read(report_path.parent / 'dependency-transition.json'), 'Dependency transition changed')
    require(dependencies(identity_path, example) == after, 'Resolved dependency bytes changed after build')
    tree = read(report_path.parent / 'build-tree.json')
    build = checked_path(example / BUILD)
    require(Path(tree['build']) == build and tree['sourceDigest'] == identity['sourceDigest']
            and tree['files'] == file_tree(build) and 'index.html' in tree['files'], 'Diagnostic build tree changed')
    if 'example/NOTICE.md' in identity['files']:
        require(tree['files'].get('assets/NOTICE.md', {}).get('sha256') == identity['files']['example/NOTICE.md'],
                'Bundled notice mismatch')
    return report


def run_step(argv, example, log, report, key, timeout, env):
    with log.open('xb') as stream:
        process = subprocess.Popen(argv, cwd=example, env=env, stdout=stream, stderr=subprocess.STDOUT)
        try:
            report[key] = process.wait(timeout=timeout)
        except BaseException:
            report['cleanup'] = terminate_owned_runner(process)
            report[key] = process.poll()
            raise
    require(report[key] == 0, f'Step failed: {log}')


def prepare(identity_path, sdk, out):
    require(os.name == 'nt', 'This build command targets the pinned Windows SDK')
    identity_path, sdk, out = map(checked_path, (identity_path, sdk, out))
    require(identity_path.drive.upper() == out.drive.upper() == 'D:', 'Use isolated D: stage and evidence')
    identity, example = verify_source(identity_path)
    require(not out.is_relative_to(identity_path.parent) and not out.exists(), 'Use fresh evidence outside stage')
    require(not checked_path(example / BUILD).exists(), 'Diagnostic build already exists; preserve it')
    flutter = member(sdk, 'bin/flutter.bat')
    out.mkdir()
    temp = out / 'temp'
    temp.mkdir()
    env = dict(os.environ, TEMP=str(temp), TMP=str(temp), CI='true', FLUTTER_SUPPRESS_ANALYTICS='true')
    report_path = out / 'preparation.json'
    report = {'status': 'partial', 'startedUtc': now(), 'sourceIdentity': str(identity_path),
              'sourceIdentitySha256': sha(identity_path), 'sourceDigest': identity['sourceDigest'],
              'sdk': str(sdk), 'arguments': ARGS, 'buildExitCode': None, 'versionExitCode': None,
              'toolHashes': tool_hashes(), 'evidence': {}}
    write(report_path, report)
    try:
        verify_sdk_files(sdk)
        run_step([str(flutter), '--version', '--machine'], example, out / 'flutter-version.json', report,
                 'versionExitCode', 60, env)
        sdk_version(read(out / 'flutter-version.json'), sdk)
        before = dependencies(identity_path, example)
        write(out / 'dependency-before.json', before)
        run_step([str(flutter), *ARGS], example, out / 'build.log', report, 'buildExitCode', 1800, env)
        verify_sdk_files(sdk)
        verify_source(identity_path)
        require(sha(identity_path) == report['sourceIdentitySha256'], 'Source identity changed during build')
        after = dependencies(identity_path, example)
        write(out / 'dependency-after.json', after)
        write(out / 'dependency-transition.json', verify_build_transition(before, after, identity))
        build = checked_path(example / BUILD)
        tree = file_tree(build)
        require('index.html' in tree, 'Missing build entrypoint')
        if 'example/NOTICE.md' in identity['files']:
            require(tree.get('assets/NOTICE.md', {}).get('sha256') == identity['files']['example/NOTICE.md'],
                    'Bundled notice mismatch')
        write(out / 'build-tree.json', {'build': str(build), 'sourceDigest': identity['sourceDigest'], 'files': tree})
        require(report['toolHashes'] == tool_hashes(), 'Preparation tooling changed during build')
        report['status'] = 'prepared'
    except BaseException as error:
        report['failure'] = str(error)
        raise
    finally:
        report['evidence'] = {p.name: sha(p) for p in out.iterdir() if p.is_file() and p != report_path}
        report['finishedUtc'] = now()
        write(report_path, report, 'w')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    build = sub.add_parser('prepare')
    for arg in ('source-identity', 'sdk', 'out'):
        build.add_argument('--' + arg, required=True, type=Path)
    verify = sub.add_parser('verify')
    verify.add_argument('--preparation', required=True, type=Path)
    args = parser.parse_args()
    if args.command == 'prepare':
        prepare(args.source_identity, args.sdk, args.out)
    else:
        verify_build(args.preparation)
    print('STANDARD_MOTION_BUILD_CUSTODY_OK')


if __name__ == '__main__':
    main()
