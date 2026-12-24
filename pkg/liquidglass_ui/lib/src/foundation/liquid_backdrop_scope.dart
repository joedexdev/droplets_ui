import 'package:flutter/widgets.dart';

class LiquidBackdropScope extends InheritedWidget {
  const LiquidBackdropScope({
    super.key,
    required this.backdropKey,
    required super.child,
  });
  static BackdropKey? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<LiquidBackdropScope>()
      ?.backdropKey;

  final BackdropKey? backdropKey;

  @override
  bool updateShouldNotify(LiquidBackdropScope oldWidget) =>
      backdropKey != oldWidget.backdropKey;
}
