# Static fidelity evidence — 2026-12-31

Baseline runtime: `4ed7923832755cbf96a52f7f506a3d6dcdf2eb59` (dev.3). Candidate: `a349de3ccecdde391539bca720d0effaf9199938`. Exact React source: `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`.

Both themes contain all 59 demos. Every before/after pair passes capture readiness and bound metadata/screenshot checks. Score reports retain capture/build/driver hashes and full scoring parameters; raw bound screenshots and receipts are retained in the local experiment artifact. The reports alone do not contain those raw pixels.

`static-comparison.json` contains all 59 per-theme results; `static-changes.html` highlights the three improved Tabs/Slide variants. Mean pixel errors use 0–255 channel units and are lower when closer to the reference. Independent captures can exhibit raster/animation drift. The largest bounded-crop increases are 0.013 (light Card Basic) and 0.015 (dark Date Reel); these small changes are not claimed to be a regression or improvement without repeat analysis.

This is static optical evidence, not pixel identity, per-widget Flutter shader activation, motion acceptance, or a CPU/GPU speedup claim. Functional catalog, motion and performance evidence are reported separately.

Motion reports cover six recipes in each theme (128 ms trace intervals, 1408 ms endpoint). They expose repeated-reference pixel drift separately. In particular, dark vertical Carousel changes in six repeated React frames with mean repeated-reference error 0.247; its motion score cannot be presented as exact matched-frame acceptance. No unresponsive phases were observed. The finite-ring multi-wrap limitation, missing nonlinear floating-bar rim curl, and remaining Select/vertical Tabs motion error are unresolved fidelity limits. Physical-device final-candidate measurements and per-widget web shader activation are not attested by this run.
