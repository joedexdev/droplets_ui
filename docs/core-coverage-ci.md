# Scoped core coverage and tooling CI

PRD §16.1 targets at least 85% line coverage for the testable pure-Dart
core. The baseline CI package test now runs with `--coverage` and checks
an explicit first scope of five production files:

- `lib/src/geometry/liquid_geometry.dart`
- `lib/src/physics/liquid_motion.dart`
- `lib/src/foundation/liquid_page_optics.dart`
- `lib/src/foundation/liquid_page_optics_controller.dart`
- `lib/src/controls/liquid_popup_stretch_history.dart`

These files depend only on Dart standard libraries or one another. The
threshold is weighted by instrumented source lines (sum of hit lines divided
by sum of found lines), not an average of file percentages. Each file must
have a distinct, nonempty LCOV record. The report includes per-file line
counts, uncovered line numbers, source SHA-256 hashes and the raw LCOV
SHA-256. The checker rejects missing, duplicate, truncated, malformed or
inconsistent scoped data and out-of-range source lines. It does not count
uninstrumented source lines or establish branch/invariant coverage; those
remain separate review obligations. This first scope is not the entire
PRD pure-Dart core or a proof of native/integration coverage.

Reproduce from the pinned SDK and reviewed package lock:

```sh
cd pkg/liquid_ui
flutter pub get --enforce-lockfile
flutter test --no-pub --coverage --reporter expanded
cd ../..
python -B tool/check_core_coverage.py --package pkg/liquid_ui --lcov pkg/liquid_ui/coverage/lcov.info --out core-coverage.json --test-outcome success
```

Use `--test-outcome failure` if the coverage-producing test command failed;
never identify partial or older LCOV as a successful current run. CI deletes
the old LCOV first, propagates the actual test step outcome, and uploads the
raw LCOV, report and test log even when the gate fails. The coverage check
does not alter SDK identity, dependency resolution or lock custody.

The isolated Windows snapshot validator also accepts `-CoreCoverage` with
`-Mode integrated` or `-Mode integrated-release`. It collects coverage during
the actual package test step into the new evidence directory
(`package-coverage.lcov`) and runs the same checker with that step's actual
outcome. A failed coverage threshold is retained as a failed gate and does
not prevent independent native/release evidence from being collected when
the tests themselves passed. No extra package test run is required.

The independent `tooling-contracts` job uses Node 22 for existing synthetic
interaction, standard-motion and transient-frame contracts and syntax-checks
the upstream recipe module. It also runs the standard-library Python gate
tests for notice/distribution, coverage, semantic API comparison, catalog
comparison/supervision, transient phases, GPU dependency custody and
dependency manifests. Pillow-dependent benchmark/optical tests remain
outside this job; no actual browser, SDK or GPU execution is implied by
these synthetic tests.

The optional Windows native GPU job is advisory, as the existing GPU probe
job already was. Its actual step failures still stop normal dependent
steps. Always-run custody checks remain, and the separate
`optional-gpu-outcomes` JSON artifact and job summary report the actual
checkout, setup, stage, native-validation, custody and artifact outcomes.
Any failed step reports FAIL; any missing/skipped/cancelled outcome reports
INCOMPLETE. A green advisory workflow is not GPU acceptance. A missing
outcomes artifact is also incomplete evidence, including runner cancellation
before final reporting. The existing GPU logs, stage verification and SDK
artifacts remain required for any GPU acceptance decision.

Current validation is limited to lightweight local synthetic tests and
workflow source review. Actual package LCOV, hosted execution, hardware
acceptance and immutable action SHA verification remain unrun.
