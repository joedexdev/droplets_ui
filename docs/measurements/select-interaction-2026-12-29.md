# Search Select interaction work — 2026-12-29

Reference inspected: bilalgursen/liquid-glass at `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`.

The reference Select uses a 24 px panel radius, while generic Popover uses 26 px. `DropletPopover.cornerRadius` now defaults to 26 and forwards the same radius to the native outline and optical geometry. The search Select recipe explicitly chooses 24. This preserves the generic default and removes the recipe's geometry mismatch.

Keyboard and pointer highlight changes now notify only the old and new rows. They preserve the search editor and list elements. Filtering still rebuilds the changed result set.

A debug widget-test work counter records 336 element rebuilds for the first query edit, 282 for the next edit, and 38 for an arrow highlight change. The previous recorded arrow count was 255, a reduction of 85.1%. Query counts increased slightly from the extra per-row boundaries. These are deterministic framework work counts, not profile frame time or a claim of 85% faster rendering. Idle schedules no frames and rebuilds no elements over a 500 ms test window.

Tests assert zero editor rebuilds on an arrow change, at most 64 highlight rebuilds, stable list element identity across filtering, and optical/native radius agreement at 0, 24 and 26 px. All five existing search interaction tests and fifteen anchored popup tests pass.

Source stretch closing primarily rewinds the recorded opening trajectory at `closeSpeed / openSpeed`. The existing port already does this. The fallback spring branch does not justify replacing that primary behavior with a new closing spring.
