# B13 native Profile matrix

Run only in the exclusive benchmark slot, serially with the B13 web matrix.
The native matrix consumes an existing isolated **static B01 diagnostic
Profile build** of the exact selected fixture and frozen source. It never
builds, resolves packages, launches Chrome, or changes an input snapshot.
Use a new output path on D:.

```powershell
$r = 'D:/liquid-reference-pinned-54339a38'
python -B tool/competitive_benchmark/run_b13_native_matrix.py --b01 "$r/b01-static-1" --source-identity "$r/flutter-integrated-source-27/source-identity.json" --fixture edge-isolated-1x --out "$r/b13-native-1x-1"
```

Use the actual final accepted source identity, not the example source number
if it has changed. For 2x, use a separate B01 build/evidence directory
for `edge-isolated-2x` and a real native viewport at exactly DPR 2.
The app rejects mismatched DPR; do not call an emulated viewport physical
mobile evidence. Three rounds × two freshness cohorts × two optical/fallback
arms = 12 independent processes per fixture (default 30s measured, 5s
warmup; alternate order). No ranking is emitted.

The runner checks the historical B01 actual build witness, frozen package
source/stage identity and full retained input, generated-input and bundle
inventories, resolved dependency/tool manifests and actual configured tool
paths, before and after every trial. It records actual B01 batch status;
a failed B01 optical comparison does not become a B01 pass. By default,
external dependency/tool manifests establish historical build custody only,
not the current contents of those external paths. Supply
`--verify-current-external` to rehash the original full external trees and
tool files before and after the matrix; missing/changed paths then fail
closed. No substitution with the current PATH SDK is made.
The B01 evidence manifest is pinned at entry and checked throughout; this
is local byte custody, not a signed build attestation or independent
reproduction of the binary.

`matrix.json` retains exact launch arguments, fixture/duration, actual PID,
viewport/refresh/runtime, host power/display reports, runner/comparator/
Python hashes and package version, logs and raw artifact inventory. It
reconstructs timing quantiles and checks the actual callback timestamp
window and cycle partitions. The retained baseline and all preflight
source/composite/transparent-layer gates retain their existing thresholds.
Counterfactual PNG RGB is straight-alpha; Flutter rawRgba is premultiplied.
Opaque interior comparisons must match exactly; translucent reconstruction
is recorded separately, never described as exact raw pixel evidence. Both
the original app raw gate and PNG gate must pass.

An interrupted or timed-out owned process is killed via its process handle
and waited on before any further trial. No unrelated PID/name termination;
this fixture does not declare subprocess transport, and arbitrary descendant
process containment or OS crash recovery is not claimed. A custody or cleanup
failure stops the batch, retaining partial evidence. Failed but cleanly
exited app/optical checks can remain descriptive failures.

Fallback is intentionally non-equivalent optical quality. Native
FrameTiming is engine wall time, not GPU execution or presented frames.
Host-reported adapters are not proof of the selected renderer. This is
not physical mobile validation, energy/thermal measurement, or PRD
acceptance. The synthetic unit tests exercise verification logic and process
cleanup mocks only; actual measured trials are separate evidence.

```powershell
python -B -m unittest discover -s tool/competitive_benchmark -p test_b13_native_matrix.py -v
```
