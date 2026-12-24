# High contrast checkbox

The PRD §11.1 requires an accessible opaque variant when the surrounding
scene would otherwise make a control unreadable, 3:1 contrast for relevant
non-text controls, visible focus and preservation of the native action.

`LiquidCheckbox` uses the Flutter Widgets `ToggleableStateMixin` for
keyboard actions and gestures. It retains the controlled boolean or mixed
value, focus node, 48 logical pixel touch target and semantic label.
In high contrast only, the optical cap releases its source and
paints the actual mark on an opaque neutral surround. It neither samples
the scene nor fades the complete control when disabled. The unchecked
default has a contrasting outline; the selected default retains its
reference accent, with a black or white mark chosen for the actual
composited sRGB fill. Default disabled colors have distinct opaque shades.
The focus ring uses the opposite neutral color inside the surround, so
focus does not depend on the surrounding scene or on an optical highlight.
The value and mixed mark snap directly to the controlled state, and the
decorative cap no longer swells in this mode. Normal-mode optics and
interaction are unchanged.

Explicit `fillColor`, `activeColor`, `checkColor`, error color and shape/side
resolution retain their paint precedence. They can defeat contrast when
configured with unsuitable values. The neutral surround overrides the
decorative cap material in high contrast, including a custom solid cap.
No numeric contrast guarantee is made for non-sRGB tints or arbitrary
custom shapes/foregrounds. The guarantee concerns the default box, mark
and internal focus ring against their controlled substrate, rather than
every point where the outer silhouette meets an arbitrary surrounding
pattern. Disabled behavior remains controlled by the native checkbox.

`pkg/liquid_ui/test/liquid_checkbox_high_contrast_test.dart` exercises
light and dark themes over bright, dark and multicolor checkerboard
backgrounds, with Arabic RTL semantics and 1×, 1.5× and 2× text scaling.
It samples real painted pixels for the unchecked outline, selected and
mixed marks, disabled colors and keyboard-focus ring; checks the native
target, callback and disabled semantic action; and checks that custom
paint properties and ordinary optical-mode defaults remain intact.
The checkbox has no rendered text label of its own, so these text-scale
cases do not establish legibility of an external label. This is focused
widget coverage, not physical screen-reader, switch-access, platform or
full-catalog accessibility acceptance. The new test must be executed in
the prime agent's serial validation slot.
