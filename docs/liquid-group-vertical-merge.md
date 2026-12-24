# Bounded vertical automatic merge

This successor expands the ordinary retained group path to a direct
unclipped `Column` or vertical `Flex` of two through five compatible
ordinary `LiquidButton` / `LiquidIconButton` controls:

```dart
LiquidScene(
  background: wallpaper,
  child: Center(
    child: LiquidGroup.merge(
      cohesion: 18,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          LiquidButton(
            shadows: false,
            onPressed: create,
            child: const Text('Create'),
          ),
          LiquidIconButton(
            shadows: false,
            onPressed: add,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    ),
  ),
)
```

The registered passive bodies must have equal actual heights, aligned
horizontal centers and nonoverlapping measured bounds. The existing
Padding/SizedBox wrapper allowlist and direct-slot ancestry, transform,
clip, source coverage, area, material, shape, style, native foreground
and resting-motion fences remain in force. The exact constraints and
platform density matter; a mismatched height is rejected, not normalized.
There is no automatic capture, generic recursive foreground collection,
or new live-compositor shader.

The same real clear cohesion program receives the ordered vertical body
rectangles and evaluates their common smooth-min field. Its optical frame
is centered on the union, with the union's width and **one measured body
height**. The shader calculates its design unit from this explicit frame
height (height / 120), and source sample coverage uses the same unit.
Using the entire stacked extent instead would amplify the bend and rim
scale merely because another control was placed above or below. The
common light center is a group optical choice, not individual-body
lighting parity.

All participating vertical bodies must explicitly disable shadows.
The existing shared horizontal caster's vertical fade is not calibrated
for a tall column. A request for any member shadow therefore keeps all
ordinary independent bodies; no requested shadow is silently removed.
Active press, hover, pull, focus, high contrast, incompatible materials,
missing source/program or any other original fence also leaves the
ordinary independent optical bodies intact. Only a successful shared
draw suppresses the original passive body slots for that paint traversal.
Native layout, hit testing, focus, actions and semantics remain in their
original trees and paint order.

Compatible ordered `glassId` values can use the existing retained geometry
history within the vertical arrangement. Orientation changes invalidate
identity compatibility; intermediate vertical rectangles must also remain
aligned, equal-height and nonoverlapping, with the same bounded source and
paint coverage. An invalid intermediate snaps to a validated target rather
than drawing outside those fences. No native state transfers.

## Validation gates

- `pkg/liquid_ui/example/integration_test/group_vertical_auto_merge_native_test.dart`
  is separately registered in the serial native suite. It requires an
  actual retained capture, shared shader draw, two suppressions, analytic
  bridge outside both individual shapes, and real raster brightness over
  the dark source. It checks measured 48-pixel optical frame height versus
  a 100-pixel total union, exact native geometry, passive gap, real press
  and keyboard/focus actions, unchanged native elements, and fallback
  for shadowed, mixed-shadow, unequal-height, misaligned, clipped and
  missing-source cases.
- `pkg/liquid_ui/test/liquid_group_vertical_auto_merge_test.dart`
  checks independent high-contrast/no-scene input without shader or image
  availability assumptions.

The new tests are authored but not executed by this implementation worker.
Source28's existing fixtures and timing corrections remain intact. This
is a bounded retained-source candidate, not a claim of general vertical
shadow, arbitrary recursive descendant, live compositor or PRD parity.
