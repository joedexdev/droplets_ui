# Feedback controls

The feedback controls use the native Material widgets supplied by the
package's pinned `material_ui` dependency. For passive information, optical
effects are explicit opt-ins; neither a badge count nor a progress value
requires glass.

```dart
LiquidBadge.count(
  count: unread,
  maxCount: 99,
  material: .tinted(Color(0xDD2459A8)),
  textColor: Colors.white,
  semanticsLabel: '$unread unread messages',
  child: const Icon(Icons.mail),
)

LiquidLinearProgressIndicator(
  value: downloadedFraction,
  minHeight: 8,
  semanticsLabel: 'Downloading',
  material: .clear,
)

LiquidCircularProgressIndicator(
  semanticsLabel: 'Loading',
  controller: progressController,
)
```

The badge uses the SDK's label placement, text theme and size rules. Its
decorative overlay is pointer-transparent, so the anchored button retains
its own gestures and semantics. An optional semantic label describes a dot
or replaces the visible count. Glass is limited to the badge label/dot.
As with native Badge, `offset` applies to labeled badges only; a dot
uses its direction-aware alignment without an additional offset.

Progress uses native determinate/indeterminate painters and semantics.
Supplying a material adds a track plate beneath the indicator; explicit or
theme track colors may cover the plate. The circular plate is a background
disc, not a refractive animated arc. System reduced-motion and accessible
navigation freeze an indeterminate phase without reporting a false progress
percentage, and do not stop or dispose caller-owned animation controllers.
The pinned SDK's determinate progress-bar semantics role expects numeric
percentage strings (for example `semanticsValue: '42'`, not `'42 percent'`).
Omit this override for the native computed value; put descriptive text in
`semanticsLabel`. The initial prose-value test exposed the SDK assertion;
the corrected native semantics test passed with values `42` and `75`.

```dart
final notification = LiquidSnackBar(
  content: const Text('Changes saved'),
  action: SnackBarAction(label: 'Undo', onPressed: restore),
).show(context);

final reason = await notification.closed;

LiquidToast(
  title: const Text('Export ready'),
  description: const Text('The file is available in Downloads.'),
  icon: const Icon(Icons.check),
).show(context);
```

`LiquidSnackBar` is a configuration with `toSnackBar(context)` and
`show(context)`. Its converted native `SnackBar` can also be passed directly
to `ScaffoldMessenger.of(context).showSnackBar(...)`. The convenience
functions `showLiquidSnackBar` and `showLiquidToast` return the ordinary
native `ScaffoldFeatureController<SnackBar, SnackBarClosedReason>`. Call from
an event handler, following the SDK messenger contract.

The entire visible notification content, including its native action and
close button, shares a single optical surface. Native queueing, live-region
announcement, dismissal, persistence, timeout, route handling and closed
reasons remain with ScaffoldMessenger. The action is a real
`SnackBarAction` inside the content, so it dismisses with the native action
reason. Actions occupy a wrapping row below the message to accommodate
narrow screens and text scaling. The outer floating margin and the fixed
snack bar's system safe area are not glass. Default floating shape is 22 px
unless overridden by the SDK snack-bar theme. The material, background,
text color, shape and native layout parameters can be overridden; explicit
low-opacity materials require checking foreground contrast.

The toast is a title/description/icon convenience for the same messenger
queue; it does not install a second queue or global overlay. There is no
claim of upstream animated badge marquee, stacked/expanded toast region,
page gather/ripple, promise notification, arbitrary toast positioning, or
adaptive Cupertino progress parity. The progress track plate is optional,
and the snack bar is intentionally not a subtype of the native widget.
Native action-overflow thresholds are not exposed because this composition
uses its own wrapping action row. Renderer-specific optical quality and
physical screen-reader validation remain separate acceptance gates.

Focused native-behavior regression:
`flutter test test/liquid_feedback_controls_test.dart` from `pkg/liquid_ui`.
These tests use solid material to isolate layout, pointer behavior,
semantics, controller ownership and notification lifecycle from shader
availability. They do not constitute optical acceptance evidence.
