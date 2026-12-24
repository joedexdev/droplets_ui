# Local unsigned Android release validation

No signing or device installation is authorized by this gate. The example's
normal development release mode still uses its existing debug signing config;
the explicit `liquidglassUiUnsignedAcceptance=true` Gradle property instead sets
the release signing config to null. The hosted build workflow selects that
property for APK builds, but its execution is not local evidence.

Use the actual reviewed portable source identity and a later reviewed Git
commit containing the Android-only build inputs. The helper requires every
reviewed base package Git blob to match the later commit, then separately
records and checks the exact Android authored inputs. It never adds files to
the immutable base snapshot. The output must be a fresh D: directory.

Run only after the current integrated/browser/benchmark exclusive workload
has completed, with sufficient RAM and storage. Example for the actual local
toolchain (substitute the actual selected candidate and Android commit):

```powershell
$b='D:/liquid-reference-pinned-54339a38'
$gradle=Get-ChildItem "$env:USERPROFILE/.gradle/wrapper/dists/gradle-9.5.0-all" -Recurse -Filter gradle.bat | Where-Object {$_.Directory.Parent.Name -eq 'gradle-9.5.0'}
if (@($gradle).Count -ne 1) { throw 'Select one actual cached Gradle 9.5.0 distribution' }
python -B tool/reference_capture/validate_android_unsigned.py --source-identity "$b/SELECTED-CANDIDATE/source-identity.json" --android-head (git rev-parse HEAD).Trim() --sdk "$b/sdk-3.50.0/flutter" --android-sdk $env:ANDROID_HOME --java-home $env:JAVA_HOME --gradle $gradle.FullName --gradle-cache "$env:USERPROFILE/.gradle/caches/modules-2" --out "$b/SELECTED-CANDIDATE-android-unsigned-1"
```

The helper copies cached Gradle dependency modules, excluding lock/GC files,
into a fresh home; no shared Gradle init scripts or user properties are used.
It requires actual pinned Flutter and Android API 36/NDK 28.2.13676358, actual
Gradle 9.5.0, offline lock-enforced Dart resolution, and an actual release
task dry-run with no explicit signing or signing validation task. The build
is offline, no daemon reuse, one Gradle worker and bounded JVM memory. It
retains the actual runtime dependency listing, every command/log/exit, the
cached input inventory, full Dart resolution manifests, and local generated
deltas. External Dart packages and authored inputs must remain unchanged.
No missing cached Maven/Gradle input is silently substituted or fetched.

Success requires a single actual unsigned APK with Android manifest, DEX,
compiled Flutter application and engine libraries for all three requested
ABIs, exact bundled notice, no v1 signature files, and no v2/v3 APK signing
block. This is an unsigned local compile/package gate, not a signed release,
device test, exhaustive Maven/NDK provenance attestation or distribution
approval. A failed dry-run, missing cache, actual build or custody failure is
retained; do not retry into the same evidence directory. If resources or
offline dependencies prevent the build, report that exact blocker.

Lightweight synthetic tests (no Gradle/SDK):

```powershell
python -B -m unittest discover -s tool/reference_capture -p test_validate_android_unsigned.py
```

The synthetic APKs are only parser fixtures and are not compiled applications.
