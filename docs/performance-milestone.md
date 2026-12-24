# Windows performance experiments · 2026-12-08

Evidence lives under `reference/results/performance-milestone/`. Preserve the
failed preflights. See [current performance notes](performance.md) for later
implementations and separate Linux measurements.

| Experiment | Decision and evidence |
| --- | --- |
| Rotated 24-read efficient frost | Accepted at equal cost. Interior RGB MAE 3.273115 → 2.666543, p95 8, exterior max 0 over 72,852 channels. Reference MAE 1.621383. Rejected 12/16/20 reads with held-out error ratios 1.840/1.351/1.286 against 24. |
| Optional GPU regeneration | Nine profiles passed, worst RGB MAE 0.000245. Transport and resource cost remain separate. |
| Rounded clip | Rejected after three alternating pairs per case. Raster p95 rose from 7.730 to 8.471 ms live and 9.365 to 9.998 ms retained. Both missed exact pixels. |
| Skip sharp sample under full frost | Rejected despite isolated matches. Moving p95 7.151 → 8.100 ms, retained 16.198 → 13.201 ms. Both missed exact pixels. Spatial audit found 114 and two changed pixels. Cause unresolved. |
| Motion and displacement | Reverse/remount exact, IoU above .992, ramp error at most .154335 physical px. DPR1 phases .25/.75 missed the .25 logical px [centroid gate](optical-motion-centroid-audit.md). |
| Opaque clip control | [50 images](clip-coverage-isolation.md) showed transform-aware inflation and clip-fill reducing straight-edge errors to .5. Optical verification is separate. |
| Diagnostics | Two completed runs and two failures before measurement. In 30 s live committed 907 cycles with 907 filter creations. Retained committed 1,821 cycles with 7,284 draws and zero new captures. Raster p95 6.851/10.474 ms. |
| Browser | Offline Motion Studio blocked a Symbols font download. Replaced the arrow with text and revised the mobile dark-panel palette. Later tests use different builds. |

## Protocol


`run_production_benchmark.ps1` can compare an immutable previous Profile
bundle with a new build, verifying both manifests before/after and using
fresh processes with alternating version order. The actual prior bundle
under `.dart_tool/convergence-moving-smoke/profile-bundle/` was rehashed:
all 36 paths, byte lengths and SHA256 hashes agree with its recorded manifest.
PowerShell 5.1 can serialize deserialized arrays differently; comparison now
uses ordered manifest fields instead of comparing JSON serialization.

Reference-quality pair selection isolates the ordinary rounded-rect clipping
change from the efficient sampling phase (inactive at reference quality).
The static scene and moving-live paths remain separate workloads. A strict
exact-pixel preflight is required by the new paired comparator for ranking;
nonidentical results are diagnostics until a separate equivalence review.
No continuous source freshness or hardware GPU timing claim follows.

Reproduction from `pkg/liquid_ui/example`:

```powershell
./tool/run_production_benchmark.ps1 -Cases small,retained -Modes live,scene -CaseModes 'small:live','retained:scene' -Repetitions 3 -Seconds 30 -Warmup 5 -Quality reference -BeforeDirectory <frozen-batch> -OutputDirectory <new-batch>
python tool/compare_paired_benchmark.py <new-batch> <new-batch>/paired-summary.json
```

The two cohorts compare each path to its previous implementation, not live
versus scene. The historical source-freshness caveats still apply. Source
hashes cover the actual production benchmark and package inputs, and no
heavy native workload is run concurrently.

Full experiment log at `c4eb778` (historical archived revision c4eb7780c8e8fe2e3b375141e26f03395100218a; source path docs/performance-milestone.md, not part of the public Git history).
