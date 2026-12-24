# Responsive retained group slots

This is a bounded API-04 / GEO-01 / RND-01 source increment. A direct
native Flex slot can use the exact built-in `Expanded` or `Flexible`
wrapper around a previously supported ordinary control:

```dart
LiquidScene(
  background: wallpaper,
  child: Center(
    child: SizedBox(
      width: 304,
      child: LiquidGroup.merge(
        child: Row(
          spacing: 4,
          children: [
            Expanded(
              child: LiquidSearchBar(
                glassId: 'search',
                focusNode: searchFocus,
                controller: searchController,
                constraints: const BoxConstraints.tightFor(height: 56),
              ),
            ),
            SizedBox.square(
              dimension: 56,
              child: LiquidIconButton(
                glassId: 'go',
                shadows: false,
                onPressed: search,
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ],
        ),
      ),
    ),
  ),
)
```

The exact outer Flex parent-data widget writes layout metadata only.
It is not a paint wrapper. The owner selection now recognizes it before
the existing Padding/SizedBox allowlist. Flutter still owns the Flex
algorithm, weights, fit, size constraints and native hit regions. The
render planner continues verifying actual registered passive bodies in
their original direct slots, not computing rectangles from flex factors.
No widget is reparented, flattened or moved into an overlay.

The existing bounded retained-source shader draws the smooth union first
and suppresses the corresponding passive bodies only for a successful draw
in that traversal. All previous eligibility fences apply, including source
coverage, no overlapping hit bounds, clip/translation/ancestry, common
capsule rest height, compatible material/shadow flags and native interaction
state. Search still requires one plain explicitly identified search field
and one compatible identified shadow-free button in a horizontal Flex.
The button-only vertical shadow-free rules are unchanged. No generic
ParentDataWidget, nested Flex tree, painted wrapper, custom control or
Flex parent-data wrapper in a Wrap is accepted. There is no intrinsic-size
or overflow correction; normal Flutter constraints must be valid.

## Remaining PRD coverage

The existing explicit registration path covers bounded ordered smooth
unions over caller-owned images. The ordinary retained path covers a single
identified body, compatible 2–5 ordinary buttons in a horizontal Flex or
single aligned horizontal Wrap run, shadow-free aligned vertical Flex and
the restricted mixed search pair. Responsive native flex allocation extends
those same eligible controls, not the geometry/material support matrix.

This does not establish general recursive collection, arbitrary foreground
hoisting, overlapping native controls, multirun or two-dimensional unions,
mixed shadows, frost, custom/animated content, active gesture cohesion or
live compositor merging. Those require stronger ordered paint ownership,
sample-support and optical-model validation than the current bounded
direct-slot suppression protocol provides.

PRD §7.1/7.4: the real explicitly scoped retained image and full-source
allocation plan are reused; the group's mapping, sample reach and output
budget are computed from actual body geometry. Geometry-only relayout adds
no capture. Ordinary groups are latency-tolerant retained consumers, not
strict numbered freshness requests. Owner-tagged freshness is available
through the separate bounded backdrop API. The regional/atlas helpers are
not an enabled production atlas: a pre-capture demand registry, compatible
mapping/lifetime policy and measured quality-equivalent benefit are still
needed. No automatic arbitrary capture, compositor readback, GPU-pass
count or presented-frame age is claimed.

## Validation

- `test/liquid_group_flexible_auto_merge_test.dart`: weighted tight and
  loose native slot bounds, no-source fallback, native element identity,
  passive gap and keyboard/button input.
- `example/integration_test/group_flexible_auto_merge_native_test.dart`:
  real retained mixed-search union, two actual passive-body suppressions,
  measured native and drawn bounds at two widths and loose fit, nonzero
  raster bridge outside both bodies, passive gap, editor and button focus,
  capture reuse, incompatible height, insufficient source sample coverage,
  clipped layout and foreign painted wrapper fallback. Registered in the
  serial native suite.

Tests are authored, not executed in this worker's restricted validation
slot. The native draw witness and raster check are not a performance claim.
