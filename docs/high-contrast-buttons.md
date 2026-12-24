# High contrast button defaults

`MediaQuery.highContrast` disables optical sampling in `LiquidSurface`.
Nontransparent material tint hues are retained as opaque colors; a completely
transparent tint has no visible hue and resolves to an opaque neutral backer
(white in a light theme, black in a dark theme). Normal mode is unchanged.

For `LiquidButton`, `LiquidTextButton`, `LiquidOutlinedButton`,
`LiquidFilledButton` and `LiquidIconButton` without caller paint overrides,
contrast mode pairs the actual opaque body with black or white native ink,
choosing the larger relative-luminance contrast ratio. The target for the
default inherited text and icon ink is at least 4.5:1 against that body,
independent of a bright, dark or busy scene behind it. Text buttons have a
body even when idle. Default filled buttons retain the primary tint hue and
choose ink against it; caller material tint hues are similarly retained.
Disabled default bodies have a distinct neutral shade and remain disabled
through the native action and semantics. An opaque body and a static paint
position keep the ink and native focus border aligned during interaction.
The default focus border is three logical pixels, using the contrasting ink;
outlined buttons retain their thinner default outline when unfocused.

An explicit `ButtonStyle` or `LiquidThemeData.buttonStyle` foreground,
icon, background, surface tint or overlay paint takes precedence and opts that button out
of the controlled pair; a native text button theme icon paint is likewise
respected. The luminance pair is scoped to sRGB material tints. Explicit
shape and side properties remain authoritative, so a
caller replacing the side also owns the focus appearance. Contrast mode
does not rewrite explicit colors embedded in arbitrary child widgets,
images, rich text spans, or custom painters. `LiquidSurface` alone does
not control its child's foreground, nor does the button pair prove
contrast for other controls with separate custom track, thumb, popup or
foreground rendering. These require their own contrast checks.

`pkg/liquid_ui/test/liquid_high_contrast_test.dart` covers the actual inherited
native ink and opaque body across the button variants, a mid-luminance
custom tint, explicit paint overrides, disabled state, and the normal-mode
transparent idle body. Its light/dark/busy backdrop cases capture actual
body and native keyboard-focus border pixels and verify keyboard activation.
These tests are added to the live candidate; execution is deferred to the
prime agent's next serial validation slot.
