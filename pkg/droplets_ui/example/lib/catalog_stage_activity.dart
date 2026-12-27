import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Refresh the real preview's semantics geometry when its article scrolls.
///
/// Flutter 3.50 can retain a clipped descendant geometry when the containing
/// sliver item keeps the same visible size but its clip origin changes. In a
/// tall preview this can detach a now-visible native action after reversing
/// scroll direction. Invalidate the preview and its indexed article item via
/// the public render semantics API; leave layout, focus, native actions and
/// node identity alone. No work is scheduled by this when semantics is off.
class CatalogStageSemantics extends StatefulWidget {
  const CatalogStageSemantics({super.key, required this.child});

  final Semantics child;

  @override
  State<CatalogStageSemantics> createState() => _CatalogStageSemanticsState();
}

class _CatalogStageSemanticsState extends State<CatalogStageSemantics> {
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_refresh);
      _position = position;
      _position?.addListener(_refresh);
    }
  }

  void _refresh() {
    final stage = context.findRenderObject();
    if (stage == null ||
        !stage.attached ||
        stage.owner?.semanticsOwner == null) {
      return;
    }
    stage.markNeedsSemanticsUpdate();
    for (
      var ancestor = stage.parent;
      ancestor != null;
      ancestor = ancestor.parent
    ) {
      if (ancestor is RenderIndexedSemantics) {
        ancestor.markNeedsSemanticsUpdate();
        break;
      }
      if (ancestor is RenderAbstractViewport) break;
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Cache-extent children can be mounted without being visible. Mute their
/// decorative tickers until the actual demo intersects its scroll viewport.
/// One post-layout check per scroll frame, no polling ticker or capture.
class CatalogStageActivity extends StatefulWidget {
  const CatalogStageActivity({super.key, required this.child});

  final Widget child;

  @override
  State<CatalogStageActivity> createState() => _CatalogStageActivityState();
}

class _CatalogStageActivityState extends State<CatalogStageActivity> {
  ScrollPosition? _position;
  bool _scheduled = false;
  bool _visible = false;
  bool _ancestorEnabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Depend on viewport size changes as well as scroll position.
    MediaQuery.maybeSizeOf(context);
    _ancestorEnabled = TickerMode.valuesOf(context).enabled;
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_schedule);
      _position = position;
      _position?.addListener(_schedule);
    }
    _schedule();
  }

  @override
  void didUpdateWidget(CatalogStageActivity oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedule();
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final object = context.findRenderObject();
      var visible = false;
      if (object is RenderBox && object.attached && object.hasSize) {
        final viewport = RenderAbstractViewport.maybeOf(object);
        if (viewport == null) {
          visible = true;
        } else {
          final bounds = MatrixUtils.transformRect(
            object.getTransformTo(viewport),
            object.paintBounds,
          );
          visible = bounds.isFinite && bounds.overlaps(viewport.paintBounds);
        }
      }
      if (_visible != visible) setState(() => _visible = visible);
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_schedule);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      TickerMode(enabled: _visible && _ancestorEnabled, child: widget.child);
}
