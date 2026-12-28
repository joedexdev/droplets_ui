import 'package:flutter/widgets.dart';

class DropletBackdropScope extends InheritedWidget {
  const DropletBackdropScope({
    super.key,
    required this.backdropKey,
    required super.child,
  });
  static BackdropKey? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DropletBackdropScope>()
      ?.backdropKey;

  final BackdropKey? backdropKey;

  @override
  bool updateShouldNotify(DropletBackdropScope oldWidget) =>
      backdropKey != oldWidget.backdropKey;
}
