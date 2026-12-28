# Notifications in a Widgets app

Ordinary snack bars and toasts share **one queue per host**. Install the host above the navigator if a message should survive navigation:

```dart
WidgetsApp(
  color: const Color(0xff171717),
  builder: (_, navigator) => DropletNotificationHost(child: navigator!),
  // Keep your normal route factory and home page.
  // ...
);
```

Show a notice from a descendant context, using the Widgets-only barrel
`package:droplets_ui/widgets.dart`:

```dart
final handle = DropletSnackBar(
  content: const Text('Draft saved'),
  action: DropletSnackBarAction(label: 'Undo', onPressed: undo),
).show(context);
final DropletSnackBarClosedReason why = await handle.closed;
```

`DropletToast(title: ..., description: ...).show(context)` queues behind ordinary snack bars. `handle.close()` dismisses its own entry, even if it is waiting; it does not dismiss another notice. A host removed from the tree completes all outstanding handles. Set `persist: false` if an action-bearing notice should time out. The visible countdown pauses when the host leaves the foreground or its ticker is disabled.

**Migration:** Replace `SnackBarAction`, `SnackBarBehavior` and `SnackBarClosedReason` with the corresponding `DropletSnackBar…` types. Replace `ScaffoldMessenger.showSnackBar(bar.toSnackBar(context))` with `bar.show(context)`. A Material `ScaffoldMessenger` is neither used nor a substitute for a `DropletNotificationHost`. This is an intentional source-level change for callers of the old adapters, not binary/API parity.

**Bounded stacks:** To attach a toast to a component, use `DropletToastScope` and `toast.showScoped(context)`; no ordinary notification host is required. Inline stacks stay mounted when another viewport displays a toast. Among overlay stacks in the same viewport, different placements clear one another, while equal placements can coexist. An independent nested overlay is a separate viewport. Gather needs a compatible bounded source; fallback appearance alone does not prove optical parity.

## Reproduce the checks

From `pkg/droplets_ui`: `flutter test --no-pub test/widgets_notification_host_test.dart test/liquid_feedback_controls_test.dart test/liquid_toast_scope_test.dart test/liquid_toast_overlay_lifetime_test.dart`. This exercises the FIFO across two routes, queued cancellation, action/timeout/swipe/teardown reasons, scoped stacks and nested viewport geometry. From `example`: `flutter test --no-pub -d macos integration_test/toast_gather_native_test.dart` checks that the *real bounded page image*, rather than the toast’s own image or a fallback, is sampled and warped on arrival.

The native Gather run on Flutter 3.50.4/Dart 3.14.4 reported `observed=true`, 21 mounted samples, 14 active painter samples and peak 0.2058. It is a functional/optical pipeline check on that Mac, not pixel parity with React or physical-mobile acceptance. The reference toast geometry/placement comes from the pinned `glass-toast.tsx` at `54339a38f2c8df4fd52243ece1e813cc4eeeaa86`. The example bell/envelope use the corresponding Hugeicons 4.4.0 outlines; status glyphs follow that pinned source’s inline paths. Compare light/dark triggered arrival **and** a settled visible toast, not two empty idle panels.

### When a toast looks clipped only while the page ripples

The pinned React call skips the toast region when gathering the page. The earlier Flutter app put the page optics host **outside** the navigator. At +750 ms a pre-arrival page image painted over the beginning of the title and all of Undo; the full card reappeared when the ripple settled at +1700 ms. This is a paint-order bug; the hit target and the text still existed in the widget tree.

Put the ordinary notification host above the navigator and the optical page host **inside each page route**. A portalled toast then paints above the page mesh. For a genuinely inline toast, the package protects the actual laid-out card bounds inside the effect’s render tree. It does not exclude the transparent full-height stack, nor is a hole requested for an already-external navigator overlay. Card typography and insets follow the source: 14 px snug text, a half-step of vertical padding around the text column, 16/12 px leading/trailing padding, and a 13 px semibold action.

Run `flutter test --no-pub -d macos integration_test/toast_foreground_native_test.dart` in the example. Against the real docs app, the inline failure recorded **0/400** bright pixels at the weakest sample on each edge of a live 20×20 marker (both markers fully visible at rest). After the correction, each mode held at least **380/400** pixels at both edges throughout 49 sampled ripple frames, and **1,743** sampled points of the independent striped page changed during the same run. A fallback which disables the page effect cannot pass. The numeric results are samples from macOS, not thresholds for absolute equivalence or measurements on physical iOS/Android devices.

### Actual reference and gallery captures

[Compare the pinned React reference, earlier Flutter build and corrected Flutter gallery](../reference/results/mac-2026-12-23/widgets-migration/toast-before-after-light-dark.png). Each column uses the same crop of a 680 × 520 viewport. In both light and dark, the complete title and Undo action now remain visible at **+750 ms** while Gather runs, and at **+1700 ms** after it settles. The original Flutter card was visible only after settling. Within the fixed toast rectangle (x=296…671, y=8…99), mean absolute RGB channel differences to React at arrival dropped from 13.50 to 9.61 in light and 12.94 to 9.03 in dark (scale 0–255, not a parity percentage). The corrected card is still about 3 px shorter; the border, lettering and shading differ slightly. These are desktop browser captures, not mobile acceptance.

The custom-message gallery reserves the source's empty 20 px result line and 16 px gap even before Reply. On the two 520 px-high test stages (680/393 px wide), the old trigger center measured y=260 rather than y=242. The corrected control stays centered at y=242 before and after an actual Reply. Run the gallery's `test/toast_custom_geometry_test.dart`; the separately identified follow-up captures show the corrected rest state in both themes.
