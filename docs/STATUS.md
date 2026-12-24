# Development preview status

Planned runtime and CLI version **0.1.0-dev.1**. Manifests prevent hosted publication until explicit approval. Not RC1.

- Flutter 3.50.4 / Dart 3.14.4; native Widgets-only runtime, 77 Gallery placements, Shiki syntax and 28 registry entries (22 component families).
- Prior rename checkpoint: 336 runtime, 74 Gallery, 6 interop and 2 pure Widgets consumer tests, 9 CLI, 53 Node and 39 Python passed; analyzers and 26 snippets checked. The current independent validation-motion change adds 3 focused passing tests, regenerates the registry and preserves the API snapshot. Actual native Gallery walkthrough passed and produced the README capture.
- Historical catalog proof: 56/56 identical resting-frame package-versus-source-install Flutter comparisons, 35 recipes, 37 shader programs loaded. Not React parity or physical device acceptance.
- Prior visual evidence: 216 static and 160 interaction pairs across sizes/themes, plus 12 corrective pairs; reveal/close timing, pressed dark Scrim/refraction and some optics still require review.
- Optional GPU remains experimental. Historical performance experiments are preserved separately.

## Next steps

1. Verify actual pub.dev dry-run archives; upload a dev prerelease only with explicit authorization. Preserve required license notices.
2. Repeat matched-quality profiling on the current SDK. Use [performance review](performance-review.md) and [historical experiment](../experiments/archive/pref-experiment-01) to select measured bottlenecks before optimizing.
3. Close remaining visual residuals with matched-clock renders; keep optical fidelity and accessibility.
4. Physical iOS/Android, native Windows/Linux, full accessibility-device coverage and sustained thermal/GPU tests are **deferred by the owner for this dev preview**, not passed or waived for a production release.
5. Keep CLI and Gallery examples derived from canonical Dart; report real CI outcomes honestly.

See [evidence custody](PUBLICATION.md). Dated reports document historical checkpoints, not today's acceptance.
