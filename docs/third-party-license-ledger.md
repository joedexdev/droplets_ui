# Third-party license custody ledger

Status: local source and notice audit, not legal approval or publication
authorization. The owner selected MIT for original project code on 2026-12-24.
`publish_to: none` remains in effect. See new official archive and pre-reference-date license verification below; distribution approval remains open. PRD sections 2, 11.2 (SEC-01), 12, 16.2 and 17/19 remain
normative; this ledger does not close those gates by itself.

## Provenance method

Read the actual Git blobs from the six local `.research/` repositories at the
commits below (not floating branches or package badges). Several competitor
worktrees are absent, but `git -C .research/<repo> show HEAD:<path>` retrieves
the pinned local objects. The hashes in the research table are Git blob IDs;
other hashes explicitly marked SHA-256 are file-byte digests. License text
does not by itself establish which code is incorporated or permission for
unrelated assets.

## Material incorporated or directly depended upon

| Material | Exact source evidence | Local scope and custody |
| --- | --- | --- |
| Original Liquid Glass (MIT, Bilal Abdullah Gursen; exact name in notice) | `.research/original` commit `54339a38f2c8df4fd52243ece1e813cc4eeeaa86`, `LICENSE` blob `5ebf61bea63c5331eace3da26f68300aedfcf5bf`; `src/components/liquid-glass/engine.ts` blob `e0911f651fce0d6c1c388727db532fb1352c9777`; `src/docs/content.ts` blob `09fe556b18af74ab27cd1f99133ba0950166f003` | `shaders/optics.glsl`, generated surface shaders, reference controls and motion, page effects, optional GPU generated surface, example docs/demos. Complete MIT text copied from Git to all four NOTICE files. This is an inventory, not a claim of exhaustive file-by-file derivation. |
| Distortion Waves 0.1.0 (MIT, Jakub Antalik) | Pinned original `src/components/liquid-glass/glass-wave-model.ts` blob `0f64b0b7c43f0f401d034d818007cc2004268ccf`, `glass-wave-renderer.ts` blob `e7731e596e6892683eea238bbe95e086d4e465fd`; both identical full MIT headers, lines 8–19. Extracted notice SHA-256 `4d2eb25092e7d8c08bd49abbfb6b32aeb7e2170dfa0cc76a3099a4f8659135db`. | `pkg/droplets_ui/lib/src/foundation/liquid_sweep_decorations.dart`, `pkg/droplets_ui/shaders/page_sweep.frag`, `page_sweep_prepare.frag` carry attribution; full header text retained in all four NOTICE files, removing only `// ` syntax. No claim that the independent Distortion Waves repository itself was fetched. |
| glimm (MIT verified for historical npm releases; exact demo lineage unresolved) | Pinned original `src/components/liquid-glass/glass-sweep.ts` blob `03be4609c51ca72f85982a4275be45a9eb4ec404`, lines 25–38 and following commentary credit glimm.dev for band, reveal and timing. At the same pin, `glass-gather.ts` blob `7723c112b570cc1b605c1ac25c4d941b2308535e` (line 14 onward) credits GlimmScope for the page effect, and `glass-action-button.tsx` blob `198b63fce407bdbfa1abac970a841b2dcf544259` (line 45 onward) credits the Publish demo. Six historical registry archives contain an identical complete MIT notice; matching Gather expression is present in four releases before adoption. See the dated archive evidence below. The exact website/demo revision is not available. | Local `liquid_page_optics.dart`, `liquid_page_optics_controller.dart`, `liquid_sweep_surface.dart`, `liquid_sweep_decorations.dart` reference `glass-sweep.ts`. The local `page_gather.frag` explicitly references original Gather lines 118–186; `liquid_page_optics.dart` and its controller also reference Gather. Trace inherited expression across Gather, Sweep, Toast and Action Button before distribution. The upstream credits establish investigation scope, not a conclusion that every local control contains glimm code. The complete archived notice is embedded in all four NOTICE files for the verified published expression; applicability to all inherited website/demo material remains unresolved. |
| Flutter UI dependencies (BSD-3-Clause) | Resolved `material_ui` 1.13.0 and `cupertino_ui` 1.1.8 in `pkg/droplets_ui/pubspec.lock` and `.dart_tool/package_config.json`; both cached `LICENSE` files identical SHA-256 `420f7739f169097f0aad1242045169cd643c8f1d94e62866fad265ae4c369b7d`. Lock package archive digests respectively `a18af9f26adffed477925df0217e9a34e0ec932c5a67cc5588a7fa1e21e1cad7`, `97e193a476a8aae209594f9378dfffe4912ab9a4fe9616a8caacdcb788a8133f`. | Direct dependencies, not asserted vendored code. Full common license copied from local cache. Recheck exact resolved release dependencies and additional SDK/transitive licenses. |
| Geist / Geist Mono (SIL OFL 1.1) | `pkg/droplets_ui/example/assets/fonts/README.md` identifies Google Fonts commit `1179807583d55291a13604e30b6affd988d08bb4`; `Geist-OFL.txt`, `GeistMono-OFL.txt` identical SHA-256 `1781d2806a07d91c4edf4740b88449fab7d0eadad53f7c351b94cd4d4eb8c00f`. Font bytes SHA-256 `73894e0448cae90a92b6c2f8732b7bb9acb7b94c418bff559dad4a18e1de9659` and `d00e590b8eb3a59acc329b2d044fd143ae935090b7da33199ebee27cc7de8196`. | Example only, local unmodified font assets, existing license files included in example assets and registered by `docs_main.dart`. Full common text in root/example notices. Family-level match, not historical font-byte equivalence to upstream site. |
| Cal Sans (SIL OFL 1.1) | Same pinned Google Fonts provenance; `CalSans-OFL.txt` SHA-256 `f524c75cf03ff7554b96d9b9417081dcab3b4a8ee73c1fae215fb8c79a475030`; `CalSans.ttf` SHA-256 `d6d89f5501e22d9bb7ad7b72870e3eac7458b95852625e8de29820c0a6aa5ae5`. | Example only, original license asset and registration preserved. Full text in root/example notices. |
| Noto Sans Symbols / Noto Sans Symbols 2 (SIL OFL 1.1) | Google Fonts commit `1179807583d55291a13604e30b6affd988d08bb4`: `ofl/notosanssymbols/NotoSansSymbols[wght].ttf` SHA-256 `f7e7e04b4a24b6c78893d50cbfd2b2f6cae49617ab047bfef668d252adb128f7`, `ofl/notosanssymbols2/NotoSansSymbols2-Regular.ttf` SHA-256 `7d5fb73b7ca67a6798101741f5d280a3d016a56a197afcd4199dbb57b4b82a21`; both complete `OFL.txt` files SHA-256 `b118dd41337806a5d4797052c77caf3bd096aed783e5eb21b4d11154351e1ac0`. | Example only, unmodified local fallback fonts for UI/source symbols (`Ⅱ`, `⌘`, `▦`) so missing glyphs never trigger runtime Google Fonts requests; separate `NotoSansSymbols*-OFL.txt` assets declared in example pubspec and registered by `docs_main.dart` LicenseRegistry. |
| NumberFlow 0.6.2 (MIT) | `number-flow` from the frozen upstream pnpm closure; complete license SHA-256 `f8a3eac9fd2ae94f18a2bf0459e57d90da539f015a7ec4ad6186a5ca33a6aa9a`. | Example rolling-number timing and digit direction; native reimplementation, no runtime JS dependency. Original license asset and root/example notices retained. |
| Hugeicons (MIT) | `@hugeicons/core-free-icons` 4.4.0 identified in `pkg/droplets_ui/example/lib/catalog_demos/reference_button_icon.dart`; full local `assets/licenses/hugeicons.txt` SHA-256 `1658d8213209df7b9b86dfc05d724ede48d00dbc27abc15976ec7aDEC9601cde` (hex case immaterial). | Example only, Play, Pause, Plus and Mic01 outlines; existing asset and registration preserved. Full text in root/example notices. |
| Shiki Flutter 1.1.0 (Gallery only) | Pinned pub lock archive hashes: package `486b00ae4e26e6021b9be270b6bfad419b4dddf5ba328ab7e6256c4e0f405921`, Dart engine 1.0.0 `6af4d3c5d8425938a47b4f4ce4c2471837c64083ac40c9da9d00e3519a96c2df`, interface 1.0.0 `727c2a325f8349219aa883a3cb6ca96537955dc9a29ed04c705e374294556f3d`. All three cached root MIT LICENSE files are byte-identical SHA-256 `dc56801bd397cac8d94e86094f10a8b27ccfa7771a223ef05d0f126cdb21423d`; the publisher's complete grammar/theme notices are SHA-256 `001b35d4cb88752fb1009a67d61bc0c599290166f4381b4994592e51fcd847bf`. | Both unaltered files retained in `pkg/droplets_ui/example/assets/licenses/`, declared in the Gallery and registered with LicenseRegistry. No Shiki in consumer runtime or CLI-installed code. This is known-notice custody, not a full transitive license opinion or permission to publish. |

MIT source reuse requires the applicable copyright and permission notice;
OFL font distribution retains the complete copyright/license and observes
the font-specific conditions, including reserved names where applicable;
BSD source/binary redistributions retain the required notice, conditions
and disclaimer. This summary is not a substitute for the full texts.

### glimm historical archive evidence (2026-12-09)

The [official changelog](https://glimm.dev/changelog) records addition of
the MIT license in 0.1.4 on 2026-06-22. Read-only retrieval from the
[npm registry](https://registry.npmjs.org/glimm) recovered the following
six exact published archives. Each archive's SHA-512 SRI matched the registry
metadata. All six contain `package/LICENSE`, byte-identical at 1,082 bytes,
SHA-256 `77857966ba6e2e8d39cbc9f910f3044568d8b4ea52da9c87b03fd9e64f648f55`,
with copyright line `Copyright (c) 2026 Noman Ijaz - iamnoman.com`.
This is evidence from historical package bytes, not an inference from a
current license label.

| npm version | Registry publication (UTC) | Registry-reported gitHead | Archive SHA-256 |
| --- | --- | --- | --- |
| 0.1.4 | 2026-06-22 | `028d70cf69d4be636fd4496fe9b30fb0a84dd97f` | `0f1d96e6a9efac1d2a4dda4e9a6e0dfc07313e9e631eb78d003b0a0bc31d2a22` |
| 0.3.1 | 2026-09-13 | `ea7f5500b10979c1abd006b2462e38528fce1bb8` | `f561b79bdade8eb259e6d3b473eb4c3d2f605e74f8307c7bd6f5baaacab26a2d` |
| 0.4.0 | 2026-11-04 | `f875ddae79723b2a4d933382aa63c6b4cb0c5646` | `ec8b7760c55d66f04e28225611eef89d6cd357cb30bce08eff224f55cc9d253e` |
| 0.4.1 | 2026-11-06 | `6eb2ac79d2fdcbf10a4462ddd1300f9417d4c4ee` | `fc2bc145ac2ebb0527f39029be5f8392a6eeec43455c50044a2514cb01bd3f46` |
| 0.4.2 | 2026-11-25 | not available | `f72fc58c6389bc846b6b4d25ed54c301d1c4209587e9b025da7a6e8db7bddb0c` |
| 0.5.0 | 2026-11-30 | `b3ce260b4c603e8c2a02a645b9f63c576b84d4fe` | `5c5ded1b08d10d25c8c535c6bc76814f9eb33cf9090933fdcdc773a17d812118` |

The original Liquid Glass checkout is shallow. To establish historical dates
without changing that checkout, the public GitHub commit-history API was
queried for the three files at the exact pinned commit:

- [Gather introduction, 2026-12-02](https://github.com/bilalgursen/liquid-glass/commit/a52633258fc5f762778be30fe3b0ce685661b072):
  describes the glimm page-effect port for Toast and the original landing-page
  sweep in `src/site/sweep.ts`.
- [Sweep kit integration, 2026-12-03](https://github.com/bilalgursen/liquid-glass/commit/49f03148153836444d527fb773b67f548788a08e):
  moves the landing-page sweep into the kit and adds Action Button sweep
  integration. The Action Button itself was introduced on 2026-11-18
  (`502960748f0d5fe07d9e6887ab994b2bd5c47c50`); that earlier commit does
  not establish the later sweep's provenance.

The four 0.4.0, 0.4.1, 0.4.2 and 0.5.0 archives contain compiled JavaScript
chunks with the same distinctive Gather shader expression: the 16-tap
spiral using 2.39996, exponential falloff with 0.45 and pull 0.16, plus the
same surrounding blur calculation. In 0.4.1
(`package/dist/chunk-U6WLNRFO.js`), the crest/trough expression with 2.6
and 1.4 and displacement amplitudes 22 and 8 also matches the pinned
original Gather shader (lines 122–155, with local adaptations). The chunks
contain GlimmScope and playMaskedSweep. This corroborates inherited
expression from published, MIT-licensed material that predates the
December ports. It cannot identify which of those releases or which
unpackaged website demo was actually consulted. No source maps or TypeScript
source are included in the inspected archives; registry gitHead values are
publisher metadata, not independently fetched Git objects. The glimm
repository URL was inaccessible through the public web lookup.

Evidence is retained only on the research host at
`D:/liquid-glimm-provenance-20261209/`: original registry JSON, six tarballs,
exact extracted `notice-<version>/package/LICENSE` files and
`archive-inventory.json` (SHA-256
`46088ecd4143c099390ec2ed9f208f08325d46ed41f73c6499cdea1a7b0ce5c3`).
Registry JSON SHA-256:
`27d0f5df604875fc4ff60914dc2c0ca22b14e5d8c50341f6959a6a5bb5505457`.
Raw GitHub history JSON hashes: Gather
`f0b9ae52696ade92251568966b896ac62b7196202d88d9db10221ecbc529b4b1`,
Sweep `6ce7a71df34b063bf948377b4a4dbcfe5c1276a0092d9d227ce1eb1ee95731af`,
Action Button `1ac30ab7daafea2405b0594fb66e654a2701e0b7e213476720c0a4baab96a37d`.
No package was installed or executed. On 2026-12-09 the six extracted
LICENSE files were rechecked against the archived 1,082-byte SHA-256 above,
and their identical raw LF bytes were inserted directly into each of the four
NOTICE files, without retyping or reflowing the license. The custody checker
requires the complete glimm text block at the recorded hash (normalizing only
CRLF checkout line endings, as for the other notices), the upstream attribution
markers and the unresolved-scope/non-authorization wording. This integration
covers the matched published expression; exact demo lineage, other borrowed
material and distribution approval remain open.

## Research-only source inventory (not bundled or approved for reuse)

These pins and nested notices were read locally. They document reference
research, not a declaration that the competitors' licenses cover our code.
Any proposed source reuse must be traced and assessed independently, with
the applicable full license and notices added to its actual deliverable.

| Local repository / exact commit / version | Exact license or notice path at commit | Git blob ID / terms |
| --- | --- | --- |
| `.research/easy`, `ba732aa38927a05c2a8604f843fa4bb54b87fb14`, 5.2.0 | `LICENSE` | `2189933ee1517e6d721cd51decf8746a8b918970`, MIT Ahmed Gamil |
| `.research/g1455`, `9b0f62827c64618648b39772117969bafa7c51a1`, 0.5.0 | `LICENSE` | `73ec6432441fb9d0add7f9562723dbfc62a8b214`, MIT Mike Matiunin |
| same g1455 pin | `example/assets/fonts/OFL.txt` | `5ceee0025da23d2cd5fd14b28569708a8db4db2b`, JetBrains Mono SIL OFL 1.1 |
| `.research/liquidum`, `a0541304526209c00b9a62a98cac5a29793bda14`, 1.0.3 | `LICENSE` | `5d1ba60e2c95ce9e8cced6f3cf81dd6766d7e0a3`, MIT Mohammed AL-Samarraie |
| `.research/renderer`, `9292da98aa1b07953cab098b725a988546f22414`, liquid_glass_renderer 1.0.0-dev.3, apple_liquid_glass 1.0.0-dev.3, adaptive brightness 0.1.0-dev.1 | `LICENSE`, `packages/apple_liquid_glass/LICENSE`, `packages/liquid_glass_adaptive_brightness/LICENSE`, `packages/liquid_glass_renderer/LICENSE` | all `d645695673349e3947e8e5ae42332d0ac3164cd7`, Apache-2.0 |
| same renderer pin | `packages/liquid_glass_renderer/third_party/flutter/LICENSE` | `c6823b81eb845db89cee59cbbc7ee0b0b63d86ec`, BSD-3-Clause Flutter Authors |
| same renderer pin | `packages/liquid_glass_renderer/third_party/inigo_quilez/LICENSE` | `ec06489ef8ef188606a752db030b0911559ab962`, MIT Inigo Quilez |
| `.research/widgets`, `7f6370053d5562356c6a677e6ade81d54a2431ae`, 1.26.1 | `LICENSE` | `92b3e58b471c57fa9e7a06bd289cdd61971cab0b`, MIT Sebastian Degenaar |
| same widgets pin | `THIRD_PARTY_NOTICES` | `c48155487ef60ed6114a71f0dba922a0915ef46c`, historical renderer 0.2.0-dev.4 MIT (Tim Lehmann), motor 1.1.0 MIT (Tim Lehmann), Flutter Authors BSD progressive_blur.frag |
| same widgets pin | `lib/src/engine/LICENSE`, `lib/src/engine/ATTRIBUTION.md` | `439ee8bbbe77993dab38b8534287febc05800677` MIT Tim Lehmann; `3b6cbb3b36ac07069892560eba87f22429fce27b` file-level derivation/patch inventory |

The widgets historical renderer license is not the license of the separately
pinned current Apache-2.0 renderer. Apache reuse would also require applicable
license, change notices, retained relevant notices and compliance with the
license's patent/trademark provisions. The complete research license files
remain at the exact Git objects above; they are not included in distributable
notices as if research-only source were shipped. Do not infer a competitor
asset's license from the root license alone.

## Deliverable-local notice placement

| Deliverable | Notice path |
| --- | --- |
| Repository | `NOTICE.md` |
| Baseline Dart/Flutter source package | `pkg/droplets_ui/NOTICE.md` |
| Optional GPU source package | `pkg/droplets_ui_gpu/NOTICE.md` (includes baseline dependency attribution) |
| Example/docs source and asset bundle | `pkg/droplets_ui/example/NOTICE.md`, declared as `NOTICE.md` asset in example `pubspec.yaml`; existing individual OFL/Hugeicons assets and registry entries preserved |

Full verified MIT, BSD and OFL text, including the archived glimm MIT
notice for matching published expression, is embedded in the notice files; no
relative link to a repository-external license is required to read it. The
owner-approved MIT license now accompanies original runtime and CLI code; these notices preserve third-party terms. Optional GPU remains a private experiment.

## Outstanding engineering and owner gates

- Complete file-level source provenance, especially the exact glimm website/demo
  lineage and any other borrowed material, and inspect all
  release assets and exact dependency/SDK closure. Confirm full applicable
  notices in actual built web/native bundles and source archives, not just
  the source manifest; inspect generated shader artifacts and package scope.
- Add repeatable dependency/license/notice checks to CI and enforce an
  artifact allowlist, content hashes, secret scan, reproducible package
  dry-run and clean consumer. Source-level notice creation is not a dry-run.
- SEC-01: verify offline operation, transient image capture/disposal, bounded
  texture budgets, protected content handling, failure paths and no runtime
  upload/logging of sensitive pixels. A source scan is not full acceptance.
- Owner must choose the original project copyright identity and distribution
  license; resolve permissions if necessary, verify registry availability,
  and explicitly authorize publishing/signing/remote actions. Do not enable
  publication or claim legal approval on the basis of this ledger.

## Additional release attribution audit · 2026-12-24

- Official npm Glimm 0.4.1 and 0.5.0 SRI-verified archives were fetched without installation or execution; exact license SHA-256 77857966ba6e2e8d39cbc9f910f3044568d8b4ea52da9c87b03fd9e64f648f55 and previously cataloged archive hashes match. Both contain the Gather expression and masked sweep. Official changelog records MIT since 0.1.4 (https://glimm.dev/changelog). Exact website demo lineage remains open, not a finding that the publicly licensed expression is unlicensed.
- Apple Accordion: pinned upstream blob 48f8bd0133fbfd493f3b0d34010820f924d020e1 explicitly credits Chánh Đại's timings and motion. Official repository ncdai/chanhdai.com commit b46d7fd7b97c5f8c7010560f2137ce2f2de9736f, LICENSE blob 88b96c5bf0a40b051ecce314c51c3a0510112f0a, Apple Accordion source blob 7b85055b0010270cc8aca62b5f1a2b661a4e7fd2. Complete MIT notice added to all relevant deliverables.
- Glisse: original engine/layer and Card reference Kelvin Zhang's optics. Official 0kzh/glisse commit 91ea5e93786588b57c952ba28add1a4192caecc0, LICENSE blob 2b5b51d05fc86af75f4a1fedff13a438770c05fd, MIT. Complete notice added; exact commit originally consulted not stated upstream.
- Lué Studio: pinned glass-input.tsx explicitly describes inherited invalid-input shake/error pill motion from https://lue.studio/contact and credits code-derived values. Local Flutter input feedback is native Dart; the runtime includes it and inherited motion values. No public source license for Lué's contact implementation was verified. Keep provenance review open; if any inherited expressive implementation cannot be cleared, independently implement/re-tune the two effects or obtain permission. Do not remove accessible validation semantics.
- Emil Kowalski's quick UI animation guidance and Apple HIG are design references, not bundled assets. Gallery credits distinguish these from incorporated source.
- Owner MIT original-code license SHA256 6d3730e2caf4d9b240509597edf003fc70589af3ea8d305275db015d48f469ae; Chánh Đại full normalized notice 492348d60f5e00a28e825dcb58729408b5ce129b183e51f30c4fb60a255391f9; Glisse full normalized notice 4fcead1e6b34b82b09d371837c43d1215264e7c433386a5099d909a3bea4c463. Source license is not upload approval. Public runtime and CLI payloads must keep all relevant LICENSE/NOTICE/Credits; installer embeds the same LICENSE/NOTICE.

## Current release motion scope (independent redesign)

The prior private input feedback followed Lué Studio-derived movement values inherited via upstream GlassInputError and INPUT_SHAKE. Web source terms were not verified and that historical variant is not approved for public redistribution. Current original validation-feedback motion was specified to a separate implementer without access to that demo or old implementation: short continuous native nudge, restrained readable arrival, length-adjusted dwell, soft dismissal, interrupted retry continuity, persistent error semantics and reduced-motion handling. The native implementation uses its own 260 ms smooth oscillation and 220/180 ms arrival/dismiss with readable dwell, not the historical positional sequence or spring/blur choreography. Static optical pill appearance, field geometry and Flutter API are preserved. Historical design attribution remains; no assertion of a license to Lué Studio website source is made.

The actual shipped Glimm-related source is the pinned MIT upstream-derived native Gather/optical Sweep implementation, not its website or JS bundle. Verified official npm MIT 0.4.1/0.5.0 artifacts contain the matching Gather field, crest/trough, golden-angle samples, mask/sweep constructs, and hold/release timing signatures. The transported optics use native Flutter captures and shader/scene composition, and the local Sweep has its own 3.12/3.93-second variants; exact demo-site choreography is historical attribution, not redistributed website code. The original upstream and full official Glimm MIT notices remain. Exact historical website/demo lineage is not asserted resolved; only licensed shipped expression and independently owned native implementation are included in the new public snapshot.
