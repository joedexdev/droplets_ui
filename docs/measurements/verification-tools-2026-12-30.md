# Verification tool acceptance — 2026-12-30

The source HEAD was checked against origin and remains 64e81488d06060c6e5d3a4625a25d8fcf31afc0b. No new upstream commit was assumed. Direct package dependencies were inspected with pub outdated; none required a resolvable upgrade in this checkout.

Browser benchmark acceptance now offers two explicit controls:

- --contention-policy fail rejects high initial host load before launching browser samples. If load becomes contended during measurement, it writes raw.json and summary.md for diagnosis and exits unsuccessfully. It never silently waits, drops outliers or calls the noisy report accepted. The default record policy preserves exploratory runs and their contention flags.
- --interaction-policy matched requires an explicit component recipe. Unknown components using the generic pointer sweep are marked unmatched, and strict mode rejects them before measurement. A generic sweep cannot establish functional interaction coverage for every component.

Both policies are recorded in report metadata and summaries. Tests exercise accepted/rejected policies, both contention thresholds, and unknown component recipes. Existing network-backed renderer proof, resource timing, page errors, worker-inclusive process CPU, main-thread CPU and memory exclusions remain in place. These controls do not prove absence of all OS interference or per-widget GPU execution time.

The deployment gate now requires smoke report hashes for main.dart.js, main.dart.wasm, main.dart.mjs, flutter_bootstrap.js and shiki_tokenize_worker.js. Previously the JavaScript digest alone could accept a modified Wasm artifact. Every required file is independently mutation-tested, and reports missing the artifact map fail closed. Full desktop/mobile docs smoke with actual Wasm requests remains required.

Full catalog route coverage is being upgraded separately from the historical pinned upstream inventory. The dated Gallery audit records which routes, interactions, source bytes and CLI commands were actually checked. Visual matches, functional checks and performance samples remain distinct evidence.

## Compiled shader and full-catalog correction

The first complete browser run exposed an invalid comparison in the new shader gate: Flutter web .frag release assets are compiler-generated JSON, not raw GLSL. The gate now verifies raw source SHA against the manifest, validates non-empty backend shader code and format metadata in the compiled asset, and records both hashes separately. Structural validation is explicitly not proof of compiler equivalence or execution of every shader. Deployment binds all five runtime artifacts to the successful smoke report. Forty compiled shader assets are inventoried.

Desktop index navigation also had an obsolete ARIA banner assumption. The corrected gate requires actual visible top-bar geometry and three stable samples of the same actionable index row before trusted input; it accepts the release StaticText shape as well as legacy banner semantics. Selected retry scopes retain the complete catalog manifest and declare the walked subset separately. No direct app callbacks or synthetic app-state writes replace functional input.

The CLI tooling lock was refreshed with eight resolvable transitive development dependency updates. Runtime direct dependencies did not change; Flutter SDK-pinned transitive packages were not overridden. Nine new root core tests cover sweep image ownership/cancellation/budget rejection, merged shader pixels/source replacement, page-host lookup and fallback ordering, and actual Widgets text-selection copy behavior.


## Retained evidence and rebuild boundary

A tool runtime transition removed ignored temporary build directories after the earlier catalog traversal. Committed source and the sanitized native/visual result JSON survived. The release was therefore rebuilt from c89031e and its docs walkthrough repeated. Earlier in-memory catalog step counts do not constitute a retained passing artifact; the targeted follow-up reports declare their actual scope. Publication hashes and native runtime freeze remain unchanged.
