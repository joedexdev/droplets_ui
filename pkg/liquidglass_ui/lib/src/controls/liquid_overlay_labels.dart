import 'package:flutter/widgets.dart';

/// Provide translated labels above triggers or the application navigator.
/// Captured themes carry them to nested and root popup routes.
class LiquidOverlayLabels extends InheritedTheme {
  const LiquidOverlayLabels({
    super.key,
    required super.child,
    this.dismiss = 'Dismiss',
    this.close = 'Close',
    this.back = 'Back',
    this.clear = 'Clear',
  });
  final String dismiss, close, back, clear;
  static LiquidOverlayLabels of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LiquidOverlayLabels>() ??
      const LiquidOverlayLabels(child: SizedBox.shrink());

  @override
  bool updateShouldNotify(LiquidOverlayLabels oldWidget) =>
      dismiss != oldWidget.dismiss ||
      close != oldWidget.close ||
      back != oldWidget.back ||
      clear != oldWidget.clear;
  @override
  Widget wrap(BuildContext context, Widget child) => LiquidOverlayLabels(
    dismiss: dismiss,
    close: close,
    back: back,
    clear: clear,
    child: child,
  );
}
