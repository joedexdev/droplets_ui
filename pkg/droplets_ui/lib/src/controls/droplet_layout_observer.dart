import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Internal layout notification, deferred by the owner until after paint.
/// Does not poll every frame or trigger a build while layout is in progress.
class DropletLayoutObserver extends SingleChildRenderObjectWidget {
  const DropletLayoutObserver({
    super.key,
    required this.onLayout,
    required super.child,
  });

  final VoidCallback onLayout;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDropletLayoutObserver(onLayout);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderProxyBox renderObject,
  ) {
    (renderObject as _RenderDropletLayoutObserver).onLayout = onLayout;
  }
}

class _RenderDropletLayoutObserver extends RenderProxyBox {
  _RenderDropletLayoutObserver(this.onLayout);

  VoidCallback onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }
}
