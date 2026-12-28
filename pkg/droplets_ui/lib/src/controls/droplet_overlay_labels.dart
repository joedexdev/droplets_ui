import 'package:flutter/widgets.dart';

/// Provide translated labels above triggers or the application navigator.
/// Captured themes carry them to nested and root popup routes.
class DropletOverlayLabels extends InheritedTheme {
  const DropletOverlayLabels({
    super.key,
    required super.child,
    this.dismiss = 'Dismiss',
    this.close = 'Close',
    this.back = 'Back',
    this.clear = 'Clear',
  });
  final String dismiss, close, back, clear;
  static DropletOverlayLabels of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DropletOverlayLabels>() ??
      const DropletOverlayLabels(child: SizedBox.shrink());

  @override
  bool updateShouldNotify(DropletOverlayLabels oldWidget) =>
      dismiss != oldWidget.dismiss ||
      close != oldWidget.close ||
      back != oldWidget.back ||
      clear != oldWidget.clear;
  @override
  Widget wrap(BuildContext context, Widget child) => DropletOverlayLabels(
    dismiss: dismiss,
    close: close,
    back: back,
    clear: clear,
    child: child,
  );
}
