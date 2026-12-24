# Independent clean consumer validation

Run this in the exclusive Flutter execution slot after choosing the immutable
D: package snapshot. The input is the existing `prepare_flutter_docs.py`
snapshot directory (containing `source-identity.json` and `liquidglass_ui/`), not
the live production working tree. Supply the previously recorded
`sourceDigest` from that snapshot's acceptance record. Do not generate a new
snapshot or substitute a newer digest to repair a failed run.

From the repository root in PowerShell:

```powershell
$snapshot = 'D:\path\to\frozen-source'
$digest = '<previously recorded sourceDigest>'
$out = 'D:\path\to\new-clean-consumer-validation'
$sdk = 'D:\path\to\restored-pinned-flutter'
python -B tool/reference_capture/validate_clean_consumer.py --snapshot $snapshot --source-digest $digest --out $out --flutter-root $sdk
```

The SDK root is mandatory: it must be an isolated existing D: SDK, disjoint
from the snapshot, output and live repository. The output must not already
exist or overlap the snapshot or repository. The
validator checks the upstream pin, manifest digest, every authored snapshot
file and the fixture inventory. It copies only manifest-listed package files
and the current independent fixture's authored inputs into these paths:

```text
<out>/pkg/liquidglass_ui/
<out>/experiments/clean_consumer/
<out>/evidence/
<out>/temp/
```

This preserves the fixture's existing `../../pkg/liquidglass_ui` dependency and
never writes to the original snapshot or repository fixture. The consumer
does not inherit an existing example's resolution or generated project files.
The validator invokes the selected SDK's absolute `bin/flutter.bat` and
`bin/cache/dart-sdk/bin/dart.exe` paths (never a PATH-selected Flutter).
It prepends the selected SDK bin directory to the child PATH and sets
`FLUTTER_ROOT` for those processes. Commands run from the copied fixture:

```text
flutter --version --machine
dart --version
flutter pub get --offline                    # only if fixture lock is absent
flutter pub get --offline --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
flutter --version --machine
dart --version
```

Before launching any Flutter/Dart process, the validator verifies actual
framework Git HEAD `ab2912035e160d9cad6306df307576da6128ebdb`, engine version
and both engine cache stamps `371f77202a73e8dff57a8b3bff75bca55c090aee`, and
the Dart SDK version file `3.14.0`. It checks machine-reported Flutter 3.50.0,
Dart 3.14.0, exact framework and engine revisions, and selected root, plus
the actual Dart executable's version output before and after the run.
The selected launcher, Dart executable, Flutter tools snapshot and stamp
bytes are hashed and checked before and after every command and at final
custody verification; wrong identity or monitored byte drift fails the gate.
The report retains these hashes and the actual machine-version logs.

The first offline lock,
if necessary, is hashed and retained at `evidence/consumer-pubspec.lock`
before the enforced resolution. An existing authored fixture lock is copied
verbatim and enforced from the outset. There is no online resolution, lock
rewrite workaround, generated runner, production/example pub get, or build
command. The operator can review the retained lock and deliberately integrate
it into the repository fixture after the run. The validator never does that
automatically.

Review `evidence/validation.json` for the status, pin, source and fixture
digests, SDK identity, command arguments, exit codes, log hashes, lock and
dependency custody. `source-before.json`, `source-staged.json` and
`source-after.json` retain source hashes and the copied/original fixture
inventories. The package_config resolution is inspected before and after
analysis/tests: it must point to the two staged local packages and must not
include the optional GPU package. Each SDK dependency declared in the generated
lock must resolve within the selected SDK: Flutter packages under its
`packages/` directory and `sky_engine` under `bin/cache/pkg/`.
Missing, unexpected or incorrectly rooted SDK dependencies fail the check,
as do conflicting Flutter root/version metadata if present in the package
configuration. The dependency manifests inventory and hash
the actual installed files at each resolved root, reusing the existing
dependency inventory helper. External dependency bytes and metadata must be
unchanged; known generated consumer plugin metadata is separately classified.
The package config and lock hashes must remain unchanged.

This inventory excludes `.dart_tool`, `.git`, `build`, and `node_modules`.
The SDK stamp, launcher, VM and tools snapshot checks are not an exhaustive
Flutter SDK worktree or engine/native-toolchain byte attestation or network
provenance. If closure capture cannot be completed, the report retains an
explicit limitation and does not mark the gate passed. A failed command,
source drift, dependency drift or missing cache remains a failed run. Keep
the evidence directory and use a fresh output directory for another attempt.
Analysis and test command exit codes are independently retained when both
commands can be run. No device, browser, shader performance or distribution
acceptance follows from passing this fixture alone.
