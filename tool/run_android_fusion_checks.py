#!/usr/bin/env python3
"""Run native theme/fusion tests and pull captures before Flutter uninstalls.

Requires an explicitly selected, authorized USB debugging device. This runner
installs only the project's integration-test app. It does not change device
settings, reset data, or interact with other apps.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--device', required=True)
    parser.add_argument('--out', required=True, type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parent.parent
    args.out = args.out.resolve()
    args.out.mkdir(parents=True, exist_ok=False)
    adb = ['adb', '-s', args.device]

    def read(command, **kwargs):
        return subprocess.check_output(command, text=True, **kwargs).strip()

    def source_files():
        paths = read(['git', 'ls-files', '-co', '--exclude-standard',
                      'pkg/liquidglass_ui', 'tool/run_android_fusion_checks.py'], cwd=root)
        return {name: hashlib.sha256((root / name).read_bytes()).hexdigest()
                for name in sorted(set(paths.splitlines())) if (root / name).is_file()}

    report = {
        'status': 'running', 'device': args.device,
        'model': read(adb + ['shell', 'getprop', 'ro.product.model']),
        'sdk': read(['flutter', '--version']),
        'head': read(['git', 'rev-parse', 'HEAD'], cwd=root),
        'captures': {},
        'files': source_files(),
        'limitation': 'Controlled test viewport; native pixels and input, not a performance ranking.',
    }
    (args.out / 'source.diff').write_text(read(['git', 'diff', 'HEAD'], cwd=root))
    command = ['flutter', 'test', 'integration_test/mobile_fidelity_suite_test.dart',
               '-d', args.device, '--reporter', 'expanded']
    with (args.out / 'test.log').open('w') as log:
        process = subprocess.Popen(command, cwd=root / 'pkg/liquidglass_ui/example',
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                   text=True, bufsize=1)
        failures = []
        for line in process.stdout:
            log.write(line)
            log.flush()
            print(line, end='', flush=True)
            match = re.search(r'MULTITOUCH_CAPTURE (\S+\.png)', line)
            if not match:
                continue
            remote = match.group(1)
            local = args.out / Path(remote).name
            result = subprocess.run(adb + ['pull', remote, str(local)], capture_output=True)
            if result.returncode:
                failures.append(result.stderr.decode(errors='replace'))
            else:
                report['captures'][local.name] = hashlib.sha256(local.read_bytes()).hexdigest()
        code = process.wait()
    if source_files() != report['files']:
        failures.append('Source files changed during the native test run')
    report.update(exitCode=code, captureErrors=failures,
                  status='passed' if code == 0 and not failures else 'failed')
    (args.out / 'report.json').write_text(json.dumps(report, indent=2) + '\n')
    raise SystemExit(0 if report['status'] == 'passed' else 1)


if __name__ == '__main__':
    main()
