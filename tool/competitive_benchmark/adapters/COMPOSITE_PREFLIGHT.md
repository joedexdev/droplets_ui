# Adapter composite-only preflight

This is a separate offline screen for real isolated adapter output. It does not edit or replace the existing `compare_fixture_phases.py` optical gate. It uses the same pinned geometry mask and RGB statistics, and never invents a transparent layer from an opaque composite.

From the repository root, with real adapter output and an existing original phase capture (both already complete):

```powershell
python -B tool/competitive_benchmark/adapters/compare_composite_preflight.py --adapter D:/work/liquidglass-competitive-adapters-20261209/trials/g1455-scroll-1 --reference reference/results/performance-milestone/rc1-validation/matched-screen-6/reference-scroll --out D:/work/liquidglass-competitive-adapters-20261209/trials/g1455-scroll-1-comparison.json
```

Use the matching retained reference folder for retained mode. Use matching actual 2x captures for 2x mode; never resize pixels. The default pinned manifest is `reference/captures/manifest.json`; an archived equivalent can be supplied with `--pinned`. The original phase-capture launcher, driver and fixture file hashes must match the audited repository files. An incompatible static-lens trial is invalid because the existing original phase captures move the lens; no approximate alignment or substitution is attempted.

The adapter report must be completed and profile, and contain the exact pinned fixture entry, known adapter/commit, and ordered preflight phases 0, 17, 30, 90. The original manifest must be completed with matching fixture, freshness, DPR, exact source shift, motion center and unchanged material uniforms. Pinned source and composite PNG dimensions, file sizes and SHA-256 are checked. Every original source is also checked against the exact wrapped phase-zero pixels. Phase-zero original composite must match the retained pinned composite. Actual PNG hashes are recorded, and source pixels must be identical (decoded RGBA bytes).

The existing 2-physical-pixel interior/exterior exclusion band and 8x8 physical-pixel sample-weighted RGB SSIM are reused. Required per-phase composite gates: interior RGB MAE <=3, P95 <=10, exterior max difference from exact source <=1, interior SSIM >=.98, >100 changed interior channels, and matching composite alpha. The intervening edge band and full-frame statistics are reported, not used to relax the gate. Matching opaque alpha is not optical-layer alpha. Both layer alpha MAE and silhouette IoU are explicitly null; the existing .98 silhouette IoU gate remains unmeasured.

Freshness uses the runner's actual fixed-lens old/current and eight readback PNGs, recomputing the runner's interior MAE (distance <= -3 logical pixels) and classifications from pixels and the recorded repeat-noise floor. The repeat-old image is not saved. The old template is compared against exact original phase zero; the current template and readbacks' exterior are checked against the exact source shifted 34 logical pixels. Original phase 17 moves the lens, so it is not a valid fixed-lens current-composite reference. G1455 actual-atlas diagnostics are checked for consistent reported old/current classifications and source shift tags; the runner does not save raw atlas pixels, so those numbers cannot be independently reproduced here. Even with consistent composite readbacks and controlled atlas samples, this does not establish freshness of every timed optical draw. Widgets' pinned source-only scroll invalidation defect remains an explicit exclusion. Easy/widgets do not provide positive per-phase real optical draw counters. A visible composite change alone is insufficient to prove real refraction or capture freshness.

Exit 0 means all four source/composite phase gates passed; exit 1 means a failed composite gate or invalid/incomplete inputs. Both preserve a new JSON report. An existing output is never overwritten. Exit 0 does not authorize timing ranking: `rankingAllowed` and `existingOpticalGatePassed` are always false, with explicit reasons (including stock, unsupported routes, unconfirmed optics and freshness where applicable). No equivalence, presentation FPS, GPU time or speedup may be inferred from this screen. It does not perform a hardware-timed original comparison or replicate/power/thermal validation.

Lightweight verification (existing Pillow only):

```powershell
python -B tool/competitive_benchmark/adapters/test_compare_composite_preflight.py
```

The tests exercise exact wrapped pixels, the noise/atlas guard, actual retained pinned reference metrics against the existing comparator, stock rejection and an exterior corruption. They do not represent native competitor evidence.
