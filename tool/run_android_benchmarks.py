#!/usr/bin/env python3
"""Run the production scene workload on an authorized rooted Android device."""
import argparse
import hashlib
import json
import pathlib
import subprocess
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--device', required=True)
    parser.add_argument('--out', type=pathlib.Path, required=True)
    parser.add_argument('--trials', type=int, default=3)
    args = parser.parse_args()
    if args.trials < 3:
        parser.error('At least three trials are required for this sustained protocol')
    root = pathlib.Path(__file__).resolve().parent.parent
    args.out.mkdir(parents=True, exist_ok=False)
    adb = ['adb', '-s', args.device]

    def run(command, **kwargs):
        return subprocess.check_output(command, **kwargs).decode()

    if run(adb + ['shell', 'id']).find('uid=0(') < 0:
        raise SystemExit('Rooted ADB is needed to read the app-owned benchmark report')
    output = '/data/user/0/com.example.liquidglass_ui_example/cache/device-benchmark.json'
    metadata = {
        'git': run(['git', 'rev-parse', 'HEAD'], cwd=root).strip(),
        'diff': run(['git', 'diff', 'HEAD'], cwd=root),
        'sdk': run(['flutter', '--version']),
        'device': args.device,
        'model': run(adb + ['shell', 'getprop', 'ro.product.model']).strip(),
        'android': run(adb + ['shell', 'getprop', 'ro.build.version.release']).strip(),
        'display': run(adb + ['shell', 'dumpsys', 'display']),
        'workload': 'production_benchmark scene/mobileMulti/reference, 5 s warmup, 30 s measurement',
    }
    example = root / 'pkg/liquidglass_ui/example'
    subprocess.run(['flutter', 'build', 'apk', '--profile', '--no-pub',
                    '--target', 'lib/production_benchmark.dart',
                    '--dart-define=BENCH_MODE=scene', '--dart-define=BENCH_CASE=mobileMulti',
                    '--dart-define=BENCH_QUALITY=reference',
                    '--dart-define=BENCH_SECONDS=30', '--dart-define=BENCH_WARMUP=5',
                    '--dart-define=BENCH_OUTPUT=' + output], cwd=example, check=True)
    apk = example / 'build/app/outputs/flutter-apk/app-profile.apk'
    metadata['apkSha256'] = hashlib.sha256(apk.read_bytes()).hexdigest()
    (args.out / 'environment.json').write_text(json.dumps(metadata, indent=2))
    subprocess.run(adb + ['install', '-r', str(apk)], check=True)
    for trial in range(1, args.trials + 1):
        trial_data = {}
        for key, service in [('battery', 'battery'), ('thermal', 'thermalservice')]:
            trial_data[key] = run(adb + ['shell', 'dumpsys', service])
        subprocess.run(adb + ['shell', 'am', 'force-stop', 'com.example.liquidglass_ui_example'], check=True)
        subprocess.run(adb + ['shell', 'rm', '-f', output], check=True)
        subprocess.run(adb + ['shell', 'input', 'keyevent', 'KEYCODE_WAKEUP'], check=True)
        subprocess.run(adb + ['shell', 'am', 'start', '-n',
                              'com.example.liquidglass_ui_example/.MainActivity'], check=True)
        deadline = time.monotonic() + 180
        last_wake = time.monotonic()
        while time.monotonic() < deadline:
            if time.monotonic() - last_wake > 10:
                subprocess.run(adb + ['shell', 'input', 'keyevent', 'KEYCODE_WAKEUP'], check=True)
                last_wake = time.monotonic()
            completed = subprocess.run(adb + ['exec-out', 'cat', output], capture_output=True)
            try:
                report = json.loads(completed.stdout)
            except (ValueError, UnicodeError):
                report = {}
            if report.get('status') in ('completed', 'failed'):
                break
            time.sleep(1)
        else:
            raise SystemExit('Timed out waiting for the app report')
        (args.out / f'trial-{trial}.json').write_bytes(completed.stdout)
        trial_data['thermalAfter'] = run(adb + ['shell', 'dumpsys', 'thermalservice'])
        (args.out / f'device-{trial}.json').write_text(json.dumps(trial_data, indent=2))
        if report.get('status') != 'completed':
            raise SystemExit('Native benchmark failed, see saved report')
        print(json.dumps({'trial': trial, 'summary': report['summary']}), flush=True)
    (args.out / 'environment.json').write_text(json.dumps(metadata, indent=2))


if __name__ == '__main__':
    main()
