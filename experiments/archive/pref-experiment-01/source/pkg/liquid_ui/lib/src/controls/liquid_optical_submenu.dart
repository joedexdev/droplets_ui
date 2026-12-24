import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_card.dart';
import '../foundation/liquid_material.dart';
import '../foundation/liquid_scene.dart';
import '../foundation/liquid_source.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_accessible_motion.dart';
import 'liquid_popup_primitives.dart';

/// Native submenu with an independent radial card, not a continuation of
/// its parent's outline (glass-menu.tsx:132–138,215–230). Native SubmenuButton
/// owns all interactions and placement. The bounded decoration samples the
/// existing scene, never the menu foreground.
class LiquidOpticalSubmenu extends StatefulWidget {
  const LiquidOpticalSubmenu({
    super.key,
    required this.menuChildren,
    required this.child,
    this.leadingIcon,
    this.alignmentOffset,
    this.focusNode,
    this.onOpen,
    this.onClose,
    this.material,
    this.hoverOpenDelay = const Duration(milliseconds: 180),
  });

  final List<Widget> menuChildren;
  final Widget child;
  final Widget? leadingIcon;
  final Offset? alignmentOffset;
  final FocusNode? focusNode;
  final VoidCallback? onOpen, onClose;
  final LiquidMaterial? material;
  final Duration hoverOpenDelay;

  static const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(24)),
  );

  /// SURFACE_CARD from glass-popup.tsx:68–99.
  static LiquidMaterial referenceMaterial(Brightness brightness) =>
      LiquidMaterial(
        tint: brightness == Brightness.dark
            ? const Color(0x99000000)
            : const Color(0x99FFFFFF),
        blurSigma: 10.25,
        optics: const LiquidOptics(
          bendMode: LiquidBendMode.radial,
          bendDepth: .7,
          bendCurve: 12,
          dispersion: 0,
          light: 0,
          saturation: 1.5,
          frostMix: .89,
          frostEdge: 1.15,
        ),
      );

  @override
  State<LiquidOpticalSubmenu> createState() => _SubmenuState();
}

class _Mapping {
  const _Mapping(
    this.original,
    this.image,
    this.sceneSize,
    this.scene,
    this.overlay,
  );
  final ui.Image original, image;
  final Size sceneSize;
  final Rect scene, overlay;

  Rect region(Rect local) {
    final rect = local.shift(scene.topLeft);
    final sx = image.width / sceneSize.width;
    final sy = image.height / sceneSize.height;
    return Rect.fromLTRB(
      (rect.left * sx).clamp(0.0, image.width.toDouble()),
      (rect.top * sy).clamp(0.0, image.height.toDouble()),
      (rect.right * sx).clamp(0.0, image.width.toDouble()),
      (rect.bottom * sy).clamp(0.0, image.height.toDouble()),
    );
  }
}

class _IdempotentSubmenuController extends MenuController {
  @override
  void open({Offset? position}) {
    if (isOpen && position == null) return;
    super.open(position: position);
  }
}

class _SubmenuState extends State<LiquidOpticalSubmenu>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _panel = GlobalKey();
  final _portal = OverlayPortalController();
  final _controller = _IdempotentSubmenuController();
  final _mapping = ValueNotifier<_Mapping?>(null);
  late final AnimationController _motion;
  ValueListenable<LiquidSceneFrame?>? _frames;
  Listenable? _geometry;
  LiquidMaterial? _material;
  bool _open = false, _allowed = false, _prepared = false, _attempted = false;
  bool _scheduled = false, _disposing = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 150),
          reverseDuration: const Duration(milliseconds: 100),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && !_open) {
            _replace(null);
            _schedule();
          }
        });
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final frames = LiquidSceneFrame.maybeOf(context);
    if (!identical(frames, _frames)) {
      _frames?.removeListener(_schedule);
      _frames = frames;
      _frames?.addListener(_schedule);
      _geometry?.removeListener(_schedule);
      _geometry = null;
    }
    _configure();
  }

  @override
  void didUpdateWidget(LiquidOpticalSubmenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
  }

  void _configure() {
    final material =
        widget.material ??
        LiquidOpticalSubmenu.referenceMaterial(Theme.of(context).brightness);
    _allowed =
        !liquidReducedMotion(context) &&
        !MediaQuery.highContrastOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        !material.isSolid &&
        material.optics.bendMode == LiquidBendMode.radial;
    if (_material != material) {
      _material = material;
      _prepared = false;
      _attempted = false;
      _generation++;
    }
    if (_allowed && _frames != null && !_attempted) {
      _attempted = true;
      final generation = ++_generation;
      LiquidSurface.precache(material, explicitSource: true).then<void>((_) {
        if (mounted && !_disposing && generation == _generation) {
          _prepared = true;
          _schedule();
        }
      }, onError: (Object _, StackTrace _) {});
    }
    _schedule();
  }

  void _replace(_Mapping? next) {
    final old = _mapping.value;
    if (_disposing || identical(old, next)) return;
    _mapping.value = next;
    if (old != null && !identical(old.image, next?.image)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.image.dispose());
    }
  }

  void _onOpen() {
    if (_disposing) return;
    _open = true;
    _schedule();
    widget.onOpen?.call();
  }

  void _onClose() {
    if (_disposing) return;
    _open = false;
    if (_allowed && _mapping.value != null && _motion.value > 0) {
      _motion.reverse();
    } else {
      _motion.stop();
      _schedule();
    }
    widget.onClose?.call();
  }

  @override
  void didChangeMetrics() {
    if (!_open) {
      _motion.stop();
      _schedule();
    }
    _schedule();
  }

  void _schedule() {
    if (_scheduled || !mounted || _disposing) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && !_disposing) _measure();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Rect? _translation(RenderBox object, RenderBox target) {
    if (!object.attached ||
        !target.attached ||
        !object.hasSize ||
        !target.hasSize ||
        object.owner != target.owner ||
        object.size.isEmpty ||
        !object.size.isFinite) {
      return null;
    }
    final m = object.getTransformTo(target).storage;
    if (!m.every((v) => v.isFinite) ||
        (m[0] - 1).abs() > 1e-8 ||
        (m[5] - 1).abs() > 1e-8 ||
        m[1].abs() > 1e-8 ||
        m[4].abs() > 1e-8 ||
        m[3].abs() > 1e-8 ||
        m[7].abs() > 1e-8 ||
        (m[15] - 1).abs() > 1e-8) {
      return null;
    }
    return Offset(m[12], m[13]) & object.size;
  }

  bool _contains(Rect outer, Rect inner) =>
      outer.left <= inner.left + .001 &&
      outer.top <= inner.top + .001 &&
      outer.right >= inner.right - .001 &&
      outer.bottom >= inner.bottom - .001;

  void _measure() {
    final frame = _frames?.value;
    final geometry = frame?.geometryChanges;
    if (!identical(_geometry, geometry)) {
      _geometry?.removeListener(_schedule);
      _geometry = geometry;
      _geometry?.addListener(_schedule);
    }
    if (!_allowed || !_prepared) {
      _motion.stop();
      _replace(null);
      if (_portal.isShowing) _portal.hide();
      return;
    }
    if (!_open) {
      if (!_motion.isAnimating) {
        _replace(null);
        if (_portal.isShowing) _portal.hide();
      }
      return;
    }
    final panel = _panel.currentContext?.findRenderObject();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (frame == null ||
        panel is! RenderBox ||
        overlay is! RenderBox ||
        !frame.boundary.attached ||
        !frame.boundary.hasSize ||
        frame.boundary.size != frame.logicalSize) {
      _replace(null);
      return;
    }
    final scene = _translation(panel, frame.boundary);
    final rect = _translation(panel, overlay);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (scene == null ||
        rect == null ||
        !_contains(Offset.zero & frame.logicalSize, scene) ||
        !_contains(Offset.zero & overlay.size, rect) ||
        !dpr.isFinite ||
        dpr <= 0 ||
        panel.size.width * panel.size.height * dpr * dpr > 1200000) {
      _replace(null);
      return;
    }
    final old = _mapping.value;
    if (old != null &&
        identical(old.original, frame.image) &&
        old.sceneSize == frame.logicalSize &&
        old.scene == scene &&
        old.overlay == rect) {
      if (_motion.status == AnimationStatus.reverse) _motion.forward();
      return;
    }
    try {
      _replace(
        _Mapping(
          frame.image,
          old != null && identical(old.original, frame.image)
              ? old.image
              : frame.image.clone(),
          frame.logicalSize,
          scene,
          rect,
        ),
      );
      if (!_portal.isShowing) _portal.show();
      if (old == null) {
        _motion.forward(from: 0);
      } else if (_motion.status == AnimationStatus.reverse) {
        _motion.forward();
      }
    } catch (_) {
      _replace(null);
    }
  }

  double get _progress => Curves.easeOutCubic.transform(_motion.value);

  Widget _card(_Mapping mapping, {required bool overlay}) {
    final p = _progress;
    final bounds = Offset.zero & mapping.scene.size;
    // .97→1 silhouette with a freshly mapped rect, not an ancestor scale
    // applied to a shader still sampling the unscaled region.
    final local = Rect.fromCenter(
      center: bounds.center,
      width: bounds.width * (.97 + .03 * p),
      height: bounds.height * (.97 + .03 * p),
    );
    return Positioned.fromRect(
      rect: overlay ? local.shift(mapping.overlay.topLeft) : local,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Opacity(
            opacity: p,
            child: LiquidCard(
              key: const ValueKey('submenu-radial-card'),
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.all(Radius.circular(24)),
                side: LiquidPopupGlass.hairlineSide(
                  Theme.of(context).brightness,
                ),
              ),
              material: _material!,
              renderer: LiquidRenderMode.explicit,
              source: LiquidImageSource(
                mapping.image,
                rect: mapping.region(local),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _return(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: ValueListenableBuilder<_Mapping?>(
        valueListenable: _mapping,
        builder: (context, mapping, _) => AnimatedBuilder(
          animation: _motion,
          builder: (context, _) => Stack(
            fit: StackFit.expand,
            children: [
              if (!_open && mapping != null && _motion.value > 0)
                _card(mapping, overlay: true),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _nativePanel(Color fallback) => _PanelProbe(
    key: _panel,
    onGeometry: _schedule,
    child: ValueListenableBuilder<_Mapping?>(
      valueListenable: _mapping,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: widget.menuChildren,
        ),
      ),
      builder: (context, mapping, child) => AnimatedBuilder(
        animation: _motion,
        child: child,
        builder: (context, child) => Stack(
          clipBehavior: Clip.none,
          children: [
            if (mapping == null || !_open)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: LiquidOpticalSubmenu.shape,
                      color: fallback,
                    ),
                  ),
                ),
              )
            else
              _card(mapping, overlay: false),
            Opacity(
              opacity: mapping == null || !_open ? 1 : _progress,
              alwaysIncludeSemantics: true,
              child: child,
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: _return,
    child: SubmenuButton(
      controller: _controller,
      focusNode: widget.focusNode,
      hoverOpenDelay: widget.hoverOpenDelay,
      onOpen: _onOpen,
      onClose: _onClose,
      leadingIcon: widget.leadingIcon,
      alignmentOffset: widget.alignmentOffset,
      menuStyle: const MenuStyle(
        padding: WidgetStatePropertyAll(EdgeInsets.zero),
        backgroundColor: WidgetStatePropertyAll(Colors.transparent),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        shadowColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(LiquidOpticalSubmenu.shape),
      ),
      menuChildren: [
        _nativePanel(Theme.of(context).colorScheme.surfaceContainerHigh),
      ],
      child: widget.child,
    ),
  );

  @override
  void dispose() {
    _disposing = true;
    WidgetsBinding.instance.removeObserver(this);
    _frames?.removeListener(_schedule);
    _geometry?.removeListener(_schedule);
    _motion.dispose();
    _mapping.value?.image.dispose();
    _mapping.dispose();
    super.dispose();
  }
}

class _PanelProbe extends SingleChildRenderObjectWidget {
  const _PanelProbe({
    super.key,
    required this.onGeometry,
    required super.child,
  });
  final VoidCallback onGeometry;

  @override
  _RenderPanelProbe createRenderObject(BuildContext context) =>
      _RenderPanelProbe(onGeometry);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPanelProbe renderObject,
  ) {
    renderObject.onGeometry = onGeometry;
  }
}

class _RenderPanelProbe extends RenderProxyBox {
  _RenderPanelProbe(this.onGeometry);
  VoidCallback onGeometry;

  @override
  void performLayout() {
    super.performLayout();
    onGeometry();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onGeometry();
  }
}
