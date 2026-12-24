# Full serial catalog release matrix

From the repository root, after the current isolated documentation release
has actually built and its dependency transition is verified:

```powershell
$b = 'D:/liquid-reference-pinned-54339a38'
python -B tool/reference_capture/run_catalog_matrix.py `
  --snapshot "$b/flutter-integrated-source-25" `
  --validation "$b/source25-integrated-release-1/validation.json" `
  --out "$b/source25-catalog-matrix-1" `
  --chrome 'C:/Program Files/Google/Chrome/Application/chrome.exe'
```

Default global functional deadline: 1800 seconds **per cohort**, unchanged.
Source30 mobile-dark reached that limit with 13/26 route, 29/55 variant and
11/22 hero screenshots, 35/77 interaction classifications, and 26/55 code
copies. Its final report retained exit 1 and the failed Dropdown menu Stretch
AX lookup; a completed cleanup report allowed the next independent cohort.
The omitted coverage is not inferred to pass. For a *new* successor whose
frozen browser runner explicitly supports the extended catalog deadline, add:

```powershell
--cohort-timeout mobile-dark=3600 --cohort-timeout mobile-light=3600 --catalog-scroll-diagnostics
```

Append those arguments to the complete command above (with actual successor
paths). `--timeout-seconds N` sets the default for all selected cohorts;
repeat `--cohort-timeout COHORT=N` for selected individual overrides. Bounds
are 5–3600 seconds, also limited by the frozen runner's own explicit cap.
Unknown or duplicate overrides, unselected cohort overrides and unsupported
frozen-runner caps fail before launching; Source30's 1800-second cap is not
bypassed. This extends only the global cohort deadline, not individual
interaction, CDP, retry or witness timeouts. Scroll diagnostics are opt-in
read-only observations forwarded verbatim to the frozen runner; they can add
capture overhead. The exact selected deadlines and switch are in `matrix.json`.

Use the actual current frozen snapshot and completed validation, not a
historical release relabeled as current. The runner verifies authored source
and full compiled build-tree bytes, pinned validation SDK, successful docs
release command/log and exact pre/post dependency evidence. It generates a
fresh inventory against that frozen source and the pinned upstream. It runs
the frozen Node browser driver, one browser at a time, with actual catalog
interaction, code and clipboard checks, hardware renderer verification and
mobile touch emulation. TEMP/TMP remain in the new D: evidence directory.

Four planned cohorts: desktop/light, mobile/dark, desktop/dark, mobile/light.
Each must cover 26 routes (including the four guides and Flutter-only Range
extension), 22 hero placements, 55 reference variant placements, 77 scoped
interaction classifications, 55 variant clipboard checks and all four guide
copy checks. A passing status does not infer interactive behavior for static
examples or standard-motion coverage while accessibility reduces motion.
Each failed attempt is retained. A scoped runtime/interaction failure does
not prevent independent cohorts; a missing report or cleanup failure stops
the run because owned-process safety cannot be verified. Normal continuation
requires a finalized `completedUtc`, no cleanup failure, matching deadline,
runner identity and exit/status. The outer supervisor waits at most the
functional deadline plus 120 seconds for the owned runner to exit; on a
watchdog or interrupt it attempts bounded termination of only the live owned
runner tree on Windows, then the direct process. This is best effort, not
independent proof of every descendant's exit: the entire matrix stops and
retains diagnostics even if that root exits. Inspect remaining owned processes
before any further browser execution; never kill an unrelated Chrome process.
`--cohort` permits an explicitly scoped run; a successful subset receives
`passed-functional-cohort-scope`, not `passed-functional-matrix`. Do not mix
releases or rerun passing cohorts merely to hide failures.

The matrix index records raw report paths, SHA-256, actual runner exits and
observed scope counts. The existing comparison tool still independently
verifies report and PNG bytes and retains unmatched optical phases. No
functional result alone passes matched optics, motion or performance.
`python -B tool/reference_capture/test_run_catalog_matrix.py` validates the
synthetic scope/custody guard, explicit timeout bounds, frozen cap guard, and
owned synthetic Python process timeout/exit, not a real browser run. A passing
cohort additionally requires every exact planned page/variant/return step
(107), 77 unique terminal interaction classifications, 55 unique variant code
copies, 55 unique variant returns, and all four exact guide identities.
The reported variants must match the audited inventory's exact source paths
and digests and the frozen source identity; a running/unknown interaction
status or duplicate record cannot satisfy coverage.
