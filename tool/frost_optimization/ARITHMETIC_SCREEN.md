# Edge frost arithmetic screen

This is a CPU-only proposal. No measured shader, generator, benchmark, native
artifact or existing screen is changed. Run from the repository root with the
existing Python/Pillow installation:

```powershell
python -B tool/frost_optimization/arithmetic_screen.py --summary
python -B tool/frost_optimization/arithmetic_screen.py
python -B tool/frost_optimization/arithmetic_screen.py --emit-glsl efficient
python -B tool/frost_optimization/arithmetic_screen.py --emit-glsl all
```

The last two commands print a proposed insertion, not an executable shader
or a modification to any source. The existing function is the fallback.

## Candidate

The frozen production edge branch selects phase 0.37 radians for efficient
and zero for balanced/reference. It chooses 24 positions for efficient and
balanced, 32 for reference. The radius and Gaussian weight depend on count,
and the sine/cosine depend on count index and phase, not the fragment or
material. Generate four separate float32 literals per tap: radius, cosine,
sine, weight; also generate the sum of the weights in original sequential
float32 order. Decimal literals use nine significant digits and round-trip
to binary32. The script asserts the expected source expressions and phase
selection so an unrelated change cannot silently be screened as the old one.

Keep the exact arithmetic association and tap order:

```glsl
vec2 at = p + (sigma * radius) * vec2(cosine, sine);
result += color * weight;
// after the last tap:
return result / orderedTotal;
```

Do not replace this with a premultiplied radius/direction vector, normalized
weights, a reciprocal multiply, or a rearranged reduction tree. These may
look equivalent in real arithmetic but change binary32 rounding. The
screen includes packed offsets and pre-normalized weights solely to quantify
that distinction.

For efficient, the branch uses 24 direct reads with no mip calculation.
For balanced, the same 24 positions use the original two tangent reads when
LOD exceeds 0.01, otherwise one. For reference, the same 32 positions use
the original ordered four-corner sum when LOD exceeds 0.01, otherwise one.
Hoist the footprint radius (wide) once per call, without changing the order
of its arithmetic. The exact 24/32 quality values and phase guards leave the
original implementation available for all other inputs. The full prototype
retains the per-tap LOD branch; a compiler may hoist it, or a later separate
prototype could split the entire direct/footprint branches. That split is
not needed for the first efficient-only experiment.

## Generation and backend tradeoffs

### Opt-in source patch (prepared, execution deferred)

The candidate is now available as a generator-only experiment:
`tool/generate_shaders.dart --efficient-frost-arithmetic`. It uses
`efficient_arithmetic.dart`'s pinned separate factor table and ordered
total, guarded by the exact 12.0 quality and 0.37 phase. Default generation
does not insert anything. The shared optical source is unchanged; an exact
fallback-body check rejects a stale candidate if the kernel changes.

This implements the full portable model as well as its edge specializations,
so the optional GPU adapter still derives from the actual full portable
model. This supersedes the initial edge-only deployment suggestion below.
The GPU adapter itself and its uniform ABI are unchanged. The unrotated
bezel path in the full model cannot enter the candidate. Cohesion strips the
exact insertion before restoring its historical guard blocks.

After the prime has finished the frozen run, first execute these checks from
the repository root, with accepted assets still present:

```powershell
python -B tool/frost_optimization/arithmetic_screen.py --check-dart-table
dart tool/frost_optimization/check_arithmetic_generator.dart
dart tool/generate_shaders.dart --check
dart tool/generate_cohesion_shader.dart --check
dart tool/generate_merged_shader.dart --check
dart pkg/liquidglass_ui_gpu/tool/prepare.dart --check
```

The dedicated check compares both source maps, generates the candidate
twice in memory, requires exactly six changed paths, reverses the exact
insertion in each (including live sampler adaptation), checks 24 read
and accumulation statements, and compares restored cohesion models. It
also checks the selected generated map against disk. The independent
Python check verifies each pinned literal and total against the earlier
binary32 arithmetic reference. Neither command writes assets.

Freeze byte-exact copies and SHA-256 hashes of the six portable assets
listed below and the four GPU files (fragment, generated binding, bundle,
custody JSON). Keep the existing baseline executable and all reports
separate. Also inventory hashes of unaffected historical assets before
and after the trial; generator checks compare normalized source, whereas
this inventory verifies exact bytes.

Apply the candidate only after releasing the measurement freeze:

```powershell
dart tool/generate_shaders.dart --efficient-frost-arithmetic
dart tool/generate_shaders.dart --efficient-frost-arithmetic --check
dart tool/frost_optimization/check_arithmetic_generator.dart --candidate-active
dart tool/generate_cohesion_shader.dart --check
dart tool/generate_merged_shader.dart --check
dart pkg/liquidglass_ui_gpu/tool/prepare.dart "<absolute pinned impellerc path>"
dart pkg/liquidglass_ui_gpu/tool/prepare.dart --check
```

Use the actual pinned SDK compiler path from the frozen setup; the quoted
placeholder is not a literal executable name. The main generator's
`--compile-gpu` flag compiles the historical experimental probe, not the
production GPU bundle, and is unnecessary here. Do not benchmark an
uncompiled or stale GPU bundle; `prepare.dart --source-only` does not
refresh binary custody.

Expected portable source differences (only the insertion):

* `pkg/liquidglass_ui/shaders/surface.frag`
* `pkg/liquidglass_ui/shaders/surface_edge_frost.frag`
* `pkg/liquidglass_ui/shaders/surface_edge_frost_live.frag`
* `pkg/liquidglass_ui/shaders/surface_edge_frost_press.frag`
* `pkg/liquidglass_ui/shaders/surface_edge_frost_press_live.frag`
* `pkg/liquidglass_ui/shaders/surface_edge_frost_reflection.frag`

The GPU preparation updates `pkg/liquidglass_ui_gpu/shaders/production.frag`,
`production.shaderbundle`, `production.bundle.json` and rewrites
`pkg/liquidglass_ui_gpu/lib/src/generated_surface_binding.dart` (binding
content should be unchanged). Check unaffected raw hashes, especially
historical probe, merged, cohesion, clear, radial and bezel outputs.

To revert, restore the ten byte-exact frozen files from the saved copies
and verify their SHA-256 hashes. Then run the baseline checks above.
Alternatively, regenerate without the opt-in flag and recompile the GPU
bundle with the pinned compiler; this restores default source content
but may not restore identical raw line endings or compiler-produced
binary bytes, so the saved-copy method is required for exact custody.
No Git reset or restore of unrelated dirty files is needed. No candidate
generation, compiler, or test was executed when preparing this patch.

### Original design notes

* Prefer an efficient-only first trial, behind a generator opt-in. The
  proposed insertion needs no new sampler ABI, dynamic arrays or helper
  function names. Every existing sampleAt call remains visible to the
  live adapter's current name-based mapping rewrite.
* Dynamic arrays of constants indexed by the loop may produce large
  select chains or local memory loads, and may be unsupported in a SkSL
  translation. An unrolled straight-line sequence avoids that dependency,
  but increases shader text and potentially binary size, register pressure,
  compiler time and instruction-cache demand. It also leaves the old
  fallback compiled unless the compiler proves it dead. Measure compiled
  size and initialization independently of steady-state time. Do not assume
  any compiler supports efficient constant-array indexing or automatically
  eliminates the existing arithmetic.
* The efficient path can remove the runtime angle/radius/weight evaluation,
  per-tap count guard, quality dispatch and weight summation. The balanced
  and reference candidates additionally hoist the repeated footprint
  expression, which an optimizing compiler may already do. These are
  source-level changes; the native compiler may already fold or unroll
  some of these computations. No speedup follows from counting source
  operations alone. Texture traffic and blending remain the same.
* Start from the specialized edge frost source, after
  `_specializeSurface` and before the live adapter. Apply to explicit,
  reflection and press variants only as separately validated. Leave the
  full production source and GPU transport on the previous implementation
  until tested independently. Radial and bezel retain their old paths.
* Cohesion currently reads the generated edge frost asset and invokes
  `restoreUnrotatedEdgeFrost`, whose exact text matches the old guard
  blocks. An inserted fast branch would survive that restore and may leave
  references to a removed phase parameter. Before enabling the candidate,
  derive cohesion from the pre-insertion specialized source or restore the
  exact original function before restoring the legacy guards. Assert
  byte-identical hashes for all unaffected outputs, including historical
  experiment assets, clear/radial/bezel shaders, cohesion and the GPU
  bundle. Do not broaden the current four nonnested frost guard pairs.

## Numerical and native acceptance

The CPU model rounds each primitive operation to binary32 without fused
multiply-add; host libm transcendental results are rounded to binary32.
This is a defined arithmetic model, not a proof of any shader compiler's
transcendental approximation, precision lowering, contraction, reassociation,
texture filtering or raster behavior. The source RGB samples use a clamped
bilinear proxy in physical pixel coordinates. The screen verifies input
hashes through the existing capture loader. It compares the actual source
sample positions, read counts, and RGB output of each variant against the
current expressions at sparse interior, optical-anchor and clamped-border
locations. It covers the accepted 1x fixture, previously held-out moving
phase and DPR2 fixture, both sides of the LOD threshold and several sigmas.
The images are from one synthetic family; the held-out sources were used
in earlier screens and are not fresh blind data. The RGB loader cannot
establish transparent premultiplied alpha parity.

The bounded run completed successfully for all 54 cases (3 fixtures,
6 sigmas, 3 quality modes). Error units below are logical pixels and
RGB channel values on a 0–255 scale, respectively.

| Variant | Unequal read positions | Max coordinate delta | Worst case MAE | Worst case P95 | Max channel delta |
|---|---:|---:|---:|---:|---:|
| Separate factors, ordered total | 0 | 0 | 0 | 0 | 0 |
| Packed radius/direction | 5,794 | 0.0000305176 | 0.00000416168 | 0.0000303984 | 0.0000911951 |
| Pre-normalized weights | 0 | 0 | 0.0000213019 | 0.0000607967 | 0.0000911951 |

The generated ordered totals are 7.3373799324035645 for 24 positions
and 9.786195755004883 for 32. The separate-factor variant is exact in
the defined model. The other variants are numerically close, but provide
no reason to change the association in the initial trial. No native
comparison or performance measurement was run here.

PowerShell Measure-Object reports 125 lines / 3,837 characters for the
efficient-only insertion and 817 lines / 25,713 characters for all modes
(excluding line separators). These are source measurements only. The
existing fallback is additional, and the backend compiler determines
actual program size. The larger all-mode version merits particular
attention to compilation and initialization cost.

Before promotion:

1. Preserve the frozen accepted shader/bundle hashes and baseline executable.
   Generate the new candidate separately; record source and compiled hashes,
   sizes, compiler identity, backend, initialization and compile failures.
   Confirm the unaffected historical paths remain byte-identical.
2. Compare candidate and accepted native renders under the same quality,
   optical settings, source and device scale. Start with efficient isolated
   frost (existing upstream MAE <=3, P95 <=10, exterior max <=1; accepted
   2.666543/8/0 reported by prime). Require candidate-vs-accepted exact
   pixels where feasible; investigate any delta rather than allowing the
   upstream gate alone to hide a regression. Repeat with held-out sigma,
   moving source, DPR2, partial mix, transparency, asymmetric and live
   mapping, press and reflection fixtures as applicable. For balanced and
   reference, explicitly exercise the LOD threshold on both sides and
   preserve 24/48 and 32/128 reads per kernel call.
3. Only after optical acceptance, run a serialized matched baseline vs
   candidate profile benchmark using frozen executable bundles, balanced
   order and identical static/moving workload. Report frame-time and
   tail-latency distributions, CPU/GPU timing where available, and compilation
   or initialization costs separately. Repeat on the actual supported
   runtime backends before a portable performance claim. Retain failed
   experiments. If a meaningful end-to-end improvement is absent or a
   backend regresses, keep the current implementation.

