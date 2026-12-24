# ADR — Public API snapshot (PRD API-08)

Use the resolved Dart analyzer element model to record the accessible namespace
of each supported `liquid_ui` entrypoint. The tool is isolated from the Flutter
package and does not add a production dependency. Its baseline belongs at
`docs/public-api-snapshot.json` and should be reviewed as a source diff.

## Contract and scope

`tool/api_snapshot/snapshot.dart` uses analyzer 14.3.0 and Dart 3.14.0, the
versions present in the pinned Flutter 3.50.0 SDK's tooling environment.
It records the normal, advanced and diagnostics entrypoints separately,
including the defining library URI of every accessible declaration. Dart
export combinators, reexports and part declarations are resolved by the
analyzer. It records classes, enums, mixins, named extensions, extension types,
typedefs, public constructors and declared members, top-level functions and
properties, generic bounds, parameter names and kinds, resolved types,
constructor defaults (including inherited defaults), return types, class
modifiers and hierarchy. Enum declaration order is retained. A public
implicit constructor is included when present. Output order is deterministic.

Types use the pinned analyzer's display format, including nullability and
function signatures. Constant defaults are recorded as normalized source
expressions, not evaluated values; changes to the implementation of a
referenced constant may require manual review. The snapshot records declared
members and the type hierarchy, not the complete inherited Flutter SDK member
surface. It does not replace public consumer compilation, behavioral tests,
or compatibility review. Named type identity is represented by the analyzer's
display string; a same-spelling type from a different import may need manual
review. Each defining library is checked for analyzer errors before writing.

## Commands

Run from the repository root with the pinned Flutter SDK on PATH. Resolve the
standalone tooling package independently, then resolve the target package
using its own reviewed lock before generating or checking the API:

```powershell
Push-Location tool/api_snapshot
# Initial lock creation only; review the generated lock before checking it in.
dart pub get --offline
# Every subsequent resolution, including the initial validation after creation:
dart pub get --offline --enforce-lockfile
Pop-Location
```

The initial offline command is needed only when the tool lock does not yet
exist. A fresh CI runner uses `dart pub get --enforce-lockfile` to retrieve
the reviewed versions. Do not regenerate the lock to bypass a failed
resolution. The tooling dependency versions are separate from the Flutter
package.

```powershell
# Resolve the target package first; for a frozen snapshot use its actual path.
$target = (Resolve-Path 'pkg/liquid_ui').Path
Push-Location $target
flutter pub get --offline --enforce-lockfile
Pop-Location

# Use the standalone tool's package configuration with the pinned SDK VM.
$flutterBin = Split-Path -Parent (Get-Command flutter).Source
$dart = Join-Path $flutterBin 'cache/dart-sdk/bin/dart.exe'
$config = (Resolve-Path 'tool/api_snapshot/.dart_tool/package_config.json').Path

# First generation or explicitly approved API changes only:
& $dart "--packages=$config" tool/api_snapshot/snapshot.dart --write --package-root $target
git diff -- docs/public-api-snapshot.json

# Verification: exits nonzero for missing or differing snapshot.
& $dart "--packages=$config" tool/api_snapshot/snapshot.dart --check --package-root $target

# Isolated synthetic contract tests, using an existing scratch directory.
& $dart "--packages=$config" tool/api_snapshot/snapshot_test.dart D:/Temp
```

On a development machine whose pinned Flutter SDK already has the required
analyzer and path package in its own tooling configuration, the same scripts
can run without `pub get`, using the Dart VM directly:

```powershell
$flutterSdk = '/home/developer/develop/flutter'
$dart = "$flutterSdk/bin/cache/dart-sdk/bin/dart.exe"
$config = "$flutterSdk/packages/flutter_tools/.dart_tool/package_config.json"
& $dart "--packages=$config" tool/api_snapshot/snapshot.dart --write
& $dart "--packages=$config" tool/api_snapshot/snapshot.dart --check
& $dart "--packages=$config" tool/api_snapshot/snapshot_test.dart D:/Temp
```

This diagnostic alternative assumes the configuration has analyzer 14.3.0
and path 1.9.1; verify them before use. It does not satisfy standalone tool
lock custody and is not used in CI. Full resolution of the Flutter API graph can
consume substantial memory and should run serially with other Flutter work.
For verification, never regenerate the baseline first: run `--check` against
the reviewed, tracked baseline. Only run `--write` when generating the initial
reviewed contract or accepting an intentional API change. Review changes with
the PRD's API governance policy; changes to public names require a documented
ADR and user approval before stable freeze.

The mandatory `api-snapshot` CI job checks the actual checkout using the
independent tool lock and resolved package configuration. It verifies the
pinned SDK revisions, runs the synthetic contract fixture, and compares the
reviewed baseline with `--check`; it never runs `--write`. The shared
notice/lock preflight requires the tool lock and baseline to exist, be tracked,
and agree with HEAD. A missing baseline or lock is a gate failure, not an
instruction to generate one in CI. See [notice custody and locked CI](../notice-custody-ci.md).
