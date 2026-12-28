# Upgrade to the Droplet API

This checkout targets 0.2.0-dev.1. The published 0.1 releases use the old spelling. Use a matching runtime or editable source tree throughout a widget hierarchy. The Flutter SDK baseline is 3.50.4 and Dart 3.14.4.

## Before upgrading dependencies

Start with a clean working tree and a resolved 0.1 project. From this repository root install the checkout's CLI.

```sh
dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"
```

Run the migration in your app before replacing its old dependencies.

```sh
flutter pub get
droplet migrate --dry-run
droplet migrate
```

For a preview build point the app's droplets_ui dependency at the local pkg/droplets_ui checkout. Run `flutter pub get`, `flutter analyze` and `flutter test`. Keep the local backup private and out of version control. Review the diff before committing. If a source-installed file was edited or deleted, migration stops with the conflicting paths. Save the changes separately, reconcile with the original version and reapply them after migrating. Unknown files must never be overwritten.

## Names and callbacks

The [machine-readable map](droplet-migration.json) covers the 157 renamed runtime types, four show helpers and five optional GPU exports. Keep `package:droplets_ui/droplets_ui.dart`. The advanced and diagnostics entry points retain their original scope. Unbranded Page types keep their existing names.

| 0.1 | 0.2 |
| --- | --- |
| LiquidButton, LiquidButton.icon | DropletButton, DropletButton.icon |
| LiquidActionTarget | DropletActionTarget or DropletActionTarget.builder |
| LiquidActionButton, LiquidSlideToConfirm | DropletActionButton, DropletSlideToConfirm |
| LiquidLens, LiquidLens.controlled | DropletAnimatedLens, DropletAnimatedLens.controlled |
| LiquidMorph | DropletAnimatedMorph |
| LiquidSweepTransition, LiquidGatherTransition | DropletAnimatedSweep, DropletAnimatedGather |
| showLiquidDialog | showDropletDialog |
| lib/ui/liquid/button.dart | lib/ui/droplet/button.dart |

```dart
DropletActionButton(
  onPressed: saveDraft,
  onStarted: startProgress,
  onCompleted: reloadSummary,
  onError: reportFailure,
  contentBuilder: (context, state, child) => switch (state.phase) {
    DropletActionPhase.running => const Text('Sending'),
    DropletActionPhase.completed => const Text('Sent'),
    _ => child,
  },
  child: const Text('Save'),
)
```

Keep the operation in onPressed or onConfirm and return its actual Future. The button locks before work starts. onCompleted runs once on successful completion. onError receives the original object and stack trace. Old pending and success widgets move into contentBuilder. Omit the builder for standard feedback. Rendering may repeat, so perform side effects only in the callbacks. Change resetKey when the underlying record changes. Reset during a request discards the result and holds the lock until the request settles.

Use DropletActionController with ValueListenableBuilder to disable related inputs. The control owns a controller it creates. Dispose any controller you create. Keep the default release threshold on destructive slides unless your interaction explicitly requires another behavior.

## Compose a workflow

Start with a controlled component for one value. For a custom action, use DropletActionTarget.builder to draw from focus, hover and press state inside one semantic hit region. Use DropletButtonGroup for related toolbar commands. Use DropletGroup.disjoint to share non-overlapping backdrop input and DropletGroup.merge to join compatible glass shapes. DropletScene.painted is useful for a moving painted background. Regional capture stays opt-in for localized changing content.

For a complete editable workflow, run the following from a Flutter app.

```sh
droplet list --type block
droplet view settings-card
droplet add settings-card --example
flutter run -t lib/ui/droplet/examples/settings_card.dart
droplet diff settings-card
```

The block owns the draft and disables its inputs during save. Supply the persistence callback. The example can simulate a failure. The installed block has no fake service or delay. Other blocks include media-toolbar, checkout-confirmation and gallery-carousel. Their inputs remain under app control. The media toolbar receives the player position. Checkout accepts an amount and formatter. The gallery builds pages lazily.

## Appearance and motion

Use size and variant for common button choices and DropletButton.styleFrom for plain colors, padding and shape. For state-dependent fields pass a DropletButtonStyle with WidgetStateProperty resolvers. Explicit fields override theme values and preset defaults. The appearance presets clear, frosted and hybrid are independent of backend selection.

Use DropletAnimatedCounter for changing numbers, DropletAnimatedSwap for keyed content and DropletAnimatedReveal for disclosure. Select a moving lens by value with DropletAnimatedLens<T>.follow and one DropletLensTarget<T> per unique ID. Respect the user's reduced-motion preference and keep the actual gesture on the control beneath the lens.
