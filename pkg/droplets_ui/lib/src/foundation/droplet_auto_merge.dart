import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_adaptive_quality.dart';
import 'droplet_cohesion_painter.dart';
import 'droplet_cohesion_surface.dart';
import 'droplet_material.dart';
import 'droplet_merged_surface.dart' show DropletMergedShadow;
import 'droplet_scene.dart';
import 'droplet_shader_programs.dart';

/// Internal, bounded cooperation for compatible retained controls. No geometry
/// is inferred from widgets, and no new background capture is requested.
@internal
class DropletAutoMergeHost extends StatefulWidget {
  const DropletAutoMergeHost({
    super.key,
    required this.owners,
    this.proximity = false,
    required this.cohesion,
    required this.child,
  });

  /// Use only the pinned proximity curve for automatic scene cooperation.
  final bool proximity;

  // Preserve the original element tree under the host when the number of
  // buttons changes. Never walk arbitrary descendants or hoist a foreground.
  static Widget sceneChild(Widget child, {required bool enabled}) {
    Widget layout = child;
    while (layout is Align || layout is Padding || layout is SizedBox) {
      final nested = (layout as SingleChildRenderObjectWidget).child;
      if (nested == null) return child;
      layout = nested;
    }
    if (layout is! Flex && layout is! Wrap) return child;
    final slots = (layout as MultiChildRenderObjectWidget).children;
    final owners = <Widget>[];
    if (enabled &&
        slots.length >= 2 &&
        slots.length <= DropletCohesionGeometry.maxShapes) {
      for (var slot in slots) {
        if (layout is Flex && slot is Flexible) slot = slot.child;
        while (slot is Padding || slot is SizedBox) {
          final nested = (slot as SingleChildRenderObjectWidget).child;
          if (nested == null) break;
          slot = nested;
        }
        owners.add(slot);
      }
    }
    return DropletAutoMergeHost(
      owners: owners,
      cohesion: 6,
      proximity: true,
      child: child,
    );
  }

  final List<Widget> owners;
  final double cohesion;
  final Widget child;

  @override
  State<DropletAutoMergeHost> createState() => _DropletAutoMergeHostState();
}

class _DropletAutoMergeHostState extends State<DropletAutoMergeHost> {
  final _registry = _AutoRegistry();
  Future<ui.FragmentProgram>? _loading;

  @override
  Widget build(BuildContext context) {
    final frames = widget.owners.isEmpty
        ? null
        : DropletSceneFrame.maybeOf(context);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    if (frames != null && !highContrast) {
      _loading ??= DropletShaderPrograms.loadAsset(
        'packages/droplets_ui/shaders/cohesion_edge_clear.frag',
      );
    }
    final theme = DropletTheme.of(context);
    final quality = DropletAdaptiveQuality.resolve(context, theme.quality);
    final reduction = DropletAdaptiveQuality.effectReduction(
      context,
      theme.quality,
    );
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    final motion = theme.motion;
    final animate =
        !dropletReducedMotion(context) && TickerMode.valuesOf(context).enabled;
    return FutureBuilder<ui.FragmentProgram>(
      future: _loading,
      builder: (context, snapshot) => _AutoMergePaint(
        registry: _registry,
        expected: widget.owners.length,
        proximity: widget.proximity,
        cohesion: widget.cohesion,
        frames: frames,
        program: snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null,
        quality: quality,
        reduction: reduction,
        dpr: dpr,
        highContrast: highContrast,
        motion: motion,
        animate: animate,
        child: DropletAutoMergeScope._(
          registry: _registry,
          owners: List<Widget>.unmodifiable(widget.owners),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Nearest-group boundary. Ordinary and explicit groups mask outer scopes.
@internal
class DropletAutoMergeScope extends InheritedWidget {
  const DropletAutoMergeScope.disabled({super.key, required super.child})
    : _registry = null,
      _owners = const [];

  const DropletAutoMergeScope._({
    required this._registry,
    required this._owners,
    required super.child,
  });

  final _AutoRegistry? _registry;
  final List<Widget> _owners;

  static DropletAutoMergeRegistration? registrationOf(
    BuildContext context,
    Widget owner,
  ) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<DropletAutoMergeScope>();
    final registry = scope?._registry;
    if (scope == null || registry == null) return null;
    var slot = -1;
    for (var i = 0; i < scope._owners.length; i++) {
      if (!identical(scope._owners[i], owner)) continue;
      // Reusing the same Widget instance in two direct slots is ambiguous.
      if (slot >= 0) return null;
      slot = i;
    }
    return slot < 0 ? null : DropletAutoMergeRegistration._(registry, slot);
  }

  @override
  bool updateShouldNotify(DropletAutoMergeScope oldWidget) =>
      _registry != oldWidget._registry ||
      !listEquals(_owners, oldWidget._owners);
}

@internal
typedef DropletPullBody = ({
  Rect bounds,
  bool moving,
  double press,
  DropletPressLight light,
});

@internal
class DropletAutoMergeRegistration {
  const DropletAutoMergeRegistration._(this._registry, this._slot);

  final _AutoRegistry _registry;
  final int _slot;

  Widget body(
    BuildContext context, {
    required bool eligible,
    required ShapeBorder shape,
    required DropletMaterial material,
    required bool shadows,
    Object? glassId,
    DropletPullBody? pull,
    required Widget child,
  }) => _AutoBody(
    registry: _registry,
    slot: _slot,
    eligible: eligible,
    shape: shape,
    direction: Directionality.of(context),
    material: material,
    shadows: shadows,
    glassId: glassId,
    pull: pull,
    child: child,
  );
}

class _AutoRegistry {
  final members = <_RenderAutoBody>{};
  DropletAutoMergeRenderBox? host;

  // Valid only during the host's synchronous child paint, after a successful
  // real optical draw. Not a persistent visibility or widget-state flag.
  Set<_RenderAutoBody>? paintingMembers;
  int suppressed = 0;

  void changed() {
    final target = host;
    if (target != null && target.attached) target.markNeedsPaint();
  }
}

class _AutoBody extends SingleChildRenderObjectWidget {
  const _AutoBody({
    required this.registry,
    required this.slot,
    required this.eligible,
    required this.shape,
    required this.direction,
    required this.material,
    required this.shadows,
    required this.glassId,
    required this.pull,
    required super.child,
  });

  final _AutoRegistry registry;
  final int slot;
  final bool eligible;
  final ShapeBorder shape;
  final TextDirection direction;
  final DropletMaterial material;
  final bool shadows;
  final Object? glassId;
  final DropletPullBody? pull;

  @override
  _RenderAutoBody createRenderObject(BuildContext context) =>
      _RenderAutoBody(this);

  @override
  void updateRenderObject(BuildContext context, _RenderAutoBody renderObject) =>
      renderObject.configure(this);
}

class _RenderAutoBody extends RenderProxyBox {
  _RenderAutoBody(this._config);
  _AutoBody _config;

  void configure(_AutoBody config) {
    final old = _config;
    if (attached && old.registry != config.registry) {
      old.registry.members.remove(this);
      old.registry.changed();
      config.registry.members.add(this);
    }
    _config = config;
    if (old.registry != config.registry ||
        old.slot != config.slot ||
        old.eligible != config.eligible ||
        old.shape != config.shape ||
        old.direction != config.direction ||
        old.material != config.material ||
        old.glassId != config.glassId ||
        old.pull != config.pull ||
        old.shadows != config.shadows) {
      markNeedsPaint();
      config.registry.changed();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _config.registry.members.add(this);
    _config.registry.changed();
  }

  @override
  void detach() {
    _config.registry.members.remove(this);
    _config.registry.changed();
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final registry = _config.registry;
    if (registry.paintingMembers?.contains(this) ?? false) {
      registry.suppressed++;
      return;
    }
    super.paint(context, offset);
  }
}

class _AutoMergePaint extends SingleChildRenderObjectWidget {
  const _AutoMergePaint({
    required this.registry,
    required this.expected,
    required this.proximity,
    required this.cohesion,
    required this.frames,
    required this.program,
    required this.quality,
    required this.reduction,
    required this.dpr,
    required this.highContrast,
    required this.motion,
    required this.animate,
    required super.child,
  });

  final _AutoRegistry registry;
  final int expected;
  final bool proximity;
  final double cohesion;
  final ValueListenable<DropletSceneFrame?>? frames;
  final ui.FragmentProgram? program;
  final DropletQuality quality;
  final int reduction;
  final double dpr;
  final bool highContrast;
  final DropletMotion motion;
  final bool animate;

  @override
  DropletAutoMergeRenderBox createRenderObject(BuildContext context) =>
      DropletAutoMergeRenderBox._(this);

  @override
  void updateRenderObject(
    BuildContext context,
    DropletAutoMergeRenderBox renderObject,
  ) => renderObject._configure(this);
}

typedef _Plan = ({
  Set<_RenderAutoBody> members,
  Rect canvas,
  Rect region,
  DropletCohesionGeometry geometry,
  DropletMaterial material,
  DropletMergedShadow shadow,
  List<Rect> sceneRects,
  List<DropletMaterial>? movingMaterials,
});

// No retained widget, element, image or global registry. Only actual last
// drawn scene-local rectangles survive a compatible same-group replacement.
typedef _IdentityStyle = ({
  DropletMaterial material,
  bool shadows,
  bool vertical,
  DropletQuality quality,
  double dpr,
  double cohesion,
  DropletMotion motion,
});

@internal
class DropletAutoMergeRenderBox extends RenderProxyBox {
  DropletAutoMergeRenderBox._(this._config) {
    _ticker = Ticker(_tickIdentity);
  }
  _AutoMergePaint _config;
  DropletSceneFrame? _frame;
  ui.Image? _image;
  ui.FragmentProgram? _shaderProgram;
  ui.FragmentShader? _shader;
  late final Ticker _ticker;
  final _progress = DropletSpringState(1);
  Duration _lastTick = Duration.zero;
  List<Object>? _ids;
  _IdentityStyle? _identityStyle;
  List<Rect>? _drawnSceneRects;
  List<Rect>? _fromSceneRects;
  List<Rect>? _targetSceneRects;

  // Actual draw/suppression witness, not proof of presented GPU pixels.
  @visibleForTesting
  DropletCohesionGeometry? lastDrawGeometry;
  @visibleForTesting
  Rect? lastDrawCanvas;
  // Used by opt-in diagnostics and the native bridge regression.
  int lastSuppressedMembers = 0;

  void _configure(_AutoMergePaint config) {
    final old = _config;
    if (attached && old.registry != config.registry) {
      old.registry.host = null;
      config.registry.host = this;
    }
    if (attached && old.frames != config.frames) {
      old.frames?.removeListener(_frameChanged);
    }
    _config = config;
    if (attached && old.frames != config.frames) {
      config.frames?.addListener(_frameChanged);
      _frameChanged();
    }
    if (old.registry != config.registry ||
        old.expected != config.expected ||
        old.reduction != config.reduction ||
        old.proximity != config.proximity ||
        old.cohesion != config.cohesion ||
        old.frames != config.frames ||
        old.program != config.program ||
        old.quality != config.quality ||
        old.dpr != config.dpr ||
        old.motion != config.motion ||
        old.animate != config.animate ||
        old.highContrast != config.highContrast) {
      _clearIdentity();
      markNeedsPaint();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    _config.registry.host = this;
    super.attach(owner);
    _config.frames?.addListener(_frameChanged);
    _frameChanged();
  }

  @override
  void detach() {
    _clearIdentity();
    _config.registry.host = null;
    _config.frames?.removeListener(_frameChanged);
    _frame?.geometryChanges?.removeListener(markNeedsPaint);
    _frame = null;
    _image?.dispose();
    _image = null;
    super.detach();
  }

  void _frameChanged() {
    final frame = _config.frames?.value;
    if (identical(frame, _frame)) return;
    // A different acquired frame is a new optical ownership epoch.
    _clearIdentity();
    final next = frame?.image.clone();
    _frame?.geometryChanges?.removeListener(markNeedsPaint);
    _image?.dispose();
    _frame = frame;
    _image = next;
    frame?.geometryChanges?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    _image?.dispose();
    super.dispose();
  }

  // Reserve the bounded optical envelope without changing layout or hit test.
  // The row can already paint its individual animated bodies outside layout.
  @override
  Rect get paintBounds {
    if (!hasSize) return Rect.zero;
    final base = Offset.zero & size;
    final k = _config.cohesion;
    return _config.expected >= 1 &&
            _config.frames != null &&
            size.isFinite &&
            k.isFinite &&
            k >= 0 &&
            k <= 64
        ? base.inflate(size.height * 2 + k + 16)
        : base;
  }

  static bool _contains(Rect outer, Rect inner) =>
      inner.left >= outer.left &&
      inner.top >= outer.top &&
      inner.right <= outer.right &&
      inner.bottom <= outer.bottom;

  void _clearIdentity() {
    _ticker.stop();
    _ids = null;
    _identityStyle = null;
    _drawnSceneRects = null;
    _fromSceneRects = null;
    _targetSceneRects = null;
    _progress.snap(1);
  }

  void _tickIdentity(Duration elapsed) {
    if (!attached) {
      _clearIdentity();
      return;
    }
    // Match control springs after a slow frame or a resumed frame clock.
    // A single overdue tick should not skip the visible transfer.
    final dt = ((elapsed - _lastTick).inMicroseconds / 1000000).clamp(0.0, .05);
    _lastTick = elapsed;
    final style = _identityStyle;
    if (style == null || !_config.animate) {
      _clearIdentity();
      markNeedsPaint();
      return;
    }
    final moving = _progress.step(1, style.motion.press, dt);
    if (!moving || _progress.x >= 1) {
      _progress.snap(1);
      _ticker.stop();
    }
    markNeedsPaint();
  }

  List<Rect> _identityRects(
    List<Object>? ids,
    _IdentityStyle style,
    List<Rect> target,
  ) {
    final spring = style.motion.press;
    if (ids == null ||
        !_config.animate ||
        !spring.omega.isFinite ||
        spring.omega <= 0 ||
        !spring.zeta.isFinite ||
        spring.zeta <= 0) {
      _clearIdentity();
      return target;
    }
    final previous = _drawnSceneRects;
    if (!listEquals(ids, _ids) || style != _identityStyle || previous == null) {
      _clearIdentity();
      _ids = ids;
      _identityStyle = style;
      _targetSceneRects = target;
      return target;
    }
    if (!listEquals(target, _targetSceneRects)) {
      _ticker.stop();
      _targetSceneRects = target;
      _fromSceneRects = previous;
      _progress.snap(listEquals(previous, target) ? 1 : 0);
      if (_progress.x == 0) {
        _lastTick = Duration.zero;
        _ticker.start();
      }
    }
    final from = _fromSceneRects;
    if (from == null || _progress.x >= 1) return target;
    final progress = _progress.x.clamp(0.0, 1.0);
    return [
      for (var i = 0; i < target.length; i++)
        Rect.lerp(from[i], target[i], progress)!,
    ];
  }

  static Offset? _translation(RenderObject from, RenderObject to) {
    final m = from.getTransformTo(to).storage;
    const eps = 1e-8;
    if (m.any((v) => !v.isFinite)) return null;
    for (var i = 0; i < 16; i++) {
      if (i == 12 || i == 13) continue;
      final expected = i % 5 == 0 ? 1.0 : 0.0;
      if ((m[i] - expected).abs() > eps) return null;
    }
    return Offset(m[12], m[13]);
  }

  // Only permit the scene's own foreground with ordinary static sizing/
  // alignment/padding ancestors. No scroll, transform, opacity, separate
  // retained repaint boundary or intervening painted surface can move this
  // group's explicit source independently of the group's paint.
  bool _scenePath(DropletSceneFrame frame) {
    final boundary = frame.boundary;
    final stack = boundary.parent;
    if (!boundary.attached ||
        !boundary.hasSize ||
        boundary.size != frame.logicalSize ||
        boundary.owner != owner ||
        stack is! RenderStack) {
      return false;
    }
    RenderObject? cursor = parent;
    while (cursor != null && cursor != stack) {
      if (cursor.isRepaintBoundary ||
          (cursor is! RenderPositionedBox &&
              cursor is! RenderConstrainedBox &&
              cursor is! RenderPadding)) {
        return false;
      }
      cursor = cursor.parent;
    }
    return cursor == stack;
  }

  // Pinned engine.ts cohere(). At half reach the smooth minimum
  // touches across the gap. Beyond reach both bodies paint independently.
  static double pullSoftness(double gap, double height, double limit) {
    final reach = math.min(limit, (height * 1.2).clamp(2.0, 6.0));
    if (gap >= reach || reach <= 0) return 0;
    final t = (2 * gap / reach - 1).clamp(0.0, 1.0);
    return reach * (1 - t * t * (3 - 2 * t));
  }

  _Plan? _plan([Set<_RenderAutoBody> excluded = const {}]) {
    final frame = _frame;
    final image = _image;
    var arrangement = child;
    if (_config.proximity) {
      // Only traverse the non-painting wrappers admitted by sceneChild.
      while (arrangement is RenderPositionedBox ||
          arrangement is RenderPadding ||
          arrangement is RenderConstrainedBox) {
        arrangement =
            (arrangement as RenderObjectWithChildMixin<RenderBox>).child;
      }
    }
    final dpr = _config.dpr;
    final k = _config.cohesion;
    final members = _config.registry.members;
    if (_config.highContrast ||
        _config.program == null ||
        frame == null ||
        image == null ||
        arrangement == null ||
        _config.expected < 1 ||
        _config.expected > DropletCohesionGeometry.maxShapes ||
        members.length != _config.expected ||
        !size.isFinite ||
        size.isEmpty ||
        !dpr.isFinite ||
        dpr <= 0 ||
        !k.isFinite ||
        k < 0 ||
        (_config.expected > 1 && k == 0) ||
        k > 64 ||
        !_scenePath(frame)) {
      return null;
    }
    final single = _config.expected == 1;
    final RenderObject container;
    RenderBox? direct;
    RenderBox? Function(RenderBox) next;
    if (single) {
      container = this;
      direct = arrangement;
      next = (_) => null;
    } else if (arrangement is RenderFlex &&
        arrangement.clipBehavior == Clip.none &&
        arrangement.childCount == _config.expected) {
      container = arrangement;
      direct = arrangement.firstChild;
      next = arrangement.childAfter;
    } else if (arrangement is RenderWrap &&
        arrangement.direction == Axis.horizontal &&
        arrangement.clipBehavior == Clip.none &&
        arrangement.childCount == _config.expected) {
      container = arrangement;
      direct = arrangement.firstChild;
      next = arrangement.childAfter;
    } else {
      return null;
    }

    final ordered = members.toList()
      ..sort((a, b) => a._config.slot.compareTo(b._config.slot));
    final first = ordered.first._config;
    final material = first.material;
    final pulling =
        _config.proximity ||
        !single &&
            _config.animate &&
            ordered.any(
              (body) =>
                  !excluded.contains(body) &&
                  (body._config.pull?.moving ?? false),
            );
    final vertical =
        !single &&
        arrangement is RenderFlex &&
        arrangement.direction == Axis.vertical;
    // The existing common caster's vertical fade was calibrated for
    // horizontal bodies. Do not silently remove or reinterpret a requested
    // shadow on a vertically extended field.
    if (vertical && first.shadows) return null;
    // Precisely the clear edge profile, with an optional tint. No unverified
    // frost, magnification, custom press lighting or reflection kernels.
    if (material.isSolid ||
        (material.blurSigma != 0 && !(pulling && material.isTinted)) ||
        material.optics != DropletMaterial.clear.optics) {
      return null;
    }
    final rects = <Rect>[];
    final ids = <Object>[];
    var allIdentified = true;
    for (var i = 0; i < ordered.length; i++) {
      final body = ordered[i];
      final c = body._config;
      if (c.slot != i ||
          (pulling
              ? c.pull == null ||
                    c.material.isSolid ||
                    (c.material.blurSigma != 0 && !c.material.isTinted) ||
                    c.material.optics != DropletMaterial.clear.optics
              : !c.eligible || c.material != material) ||
          c.shadows != first.shadows ||
          !body.attached ||
          body.owner != owner ||
          !body.hasSize ||
          !body.size.isFinite ||
          body.size.shortestSide < 1) {
        return null;
      }
      final id = c.glassId;
      if (id == null) {
        allIdentified = false;
      } else if (ids.contains(id)) {
        // Ambiguous active visual ownership never chooses a winner.
        return null;
      } else {
        ids.add(id);
      }
      // Every registered body must be in the corresponding direct
      // child's original paint path, with no intervening retained layer or
      // independent clip. Never suppress a cached descendant display list.
      RenderObject cursor = body;
      while (cursor.parent != container) {
        final ancestor = cursor.parent;
        if (ancestor == null ||
            ancestor.isRepaintBoundary ||
            ancestor.describeApproximatePaintClip(cursor) != null) {
          return null;
        }
        cursor = ancestor;
      }
      if (cursor != direct || direct == null || cursor.isRepaintBoundary) {
        return null;
      }
      direct = next(direct);

      final offset = _translation(body, this);
      if (offset == null) return null;
      final rect = offset & body.size;
      if (!_contains(Offset.zero & size, rect)) return null;
      // Native default button shapes are capsules; reject custom contours
      // and strokes rather than changing their boundary.
      final shape = c.shape;
      if (shape is StadiumBorder) {
        if (shape.side != BorderSide.none) return null;
      } else if (shape is RoundedRectangleBorder) {
        final radius = shape.borderRadius.resolve(c.direction);
        if (shape.side != BorderSide.none ||
            [
              radius.topLeft,
              radius.topRight,
              radius.bottomRight,
              radius.bottomLeft,
            ].any(
              (r) => !r.x.isFinite || r.x != r.y || r.x < rect.shortestSide / 2,
            )) {
          return null;
        }
      } else {
        return null;
      }
      // Common rest optical scale requires equal body heights. Horizontal
      // bodies share a top edge, vertical bodies share their x center.
      // Disallow overlapping native foreground bounds and flex overflow.
      if (rects.any((r) => r.overlaps(rect)) ||
          (rects.isNotEmpty &&
              (rect.height != rects.first.height ||
                  (vertical
                      ? rect.center.dx != rects.first.center.dx
                      : rect.top != rects.first.top)))) {
        return null;
      }
      rects.add(rect);
    }
    if (single && !allIdentified) return null;

    final sceneOffset = _translation(this, frame.boundary);
    if (sceneOffset == null) return null;
    if (pulling) {
      _clearIdentity();
      // Follow the connected component of the moving glass. Each member
      // retains its own tint and press origin in the shared shader.
      var moving = ordered.indexWhere(
        (b) => !excluded.contains(b) && b._config.pull!.moving,
      );
      // Layout alone brings buttons into range. Keep the same per-member
      // surface and light path while hovering, pressing and separating.
      if (moving < 0 && _config.proximity) {
        moving = ordered.indexWhere((b) => !excluded.contains(b));
      }
      if (moving < 0) return null;
      Rect visual(int i) =>
          ordered[i]._config.pull!.bounds.shift(rects[i].topLeft);
      final component = <int>[moving];
      var softness = 0.0;
      for (var cursor = 0; cursor < component.length; cursor++) {
        final a = visual(component[cursor]);
        for (var i = 0; i < ordered.length; i++) {
          if (component.contains(i) || excluded.contains(ordered[i])) continue;
          final b = visual(i);
          final gap = math.max(
            math.max(a.left - b.right, b.left - a.right),
            math.max(a.top - b.bottom, b.top - a.bottom),
          );
          final soft = pullSoftness(gap, rects.first.height, k);
          if (soft <= .05) continue;
          component.add(i);
          softness = math.max(softness, soft);
        }
      }
      if (component.length < 2) {
        if (excluded.length + 2 >= ordered.length) return null;
        return _plan({...excluded, ordered[moving]});
      }
      final active = ordered[moving]._config;
      return _mappedPlan(
        [for (final i in component) visual(i)],
        [for (final i in component) ordered[i]],
        DropletMaterial(
          tint: active.material.tint,
          optics: active.material.optics.copyWith(
            pressLight: active.pull!.light,
            clearPressLight: _config.reduction >= 2,
          ),
        ),
        active.shadows,
        frame,
        image,
        sceneOffset,
        vertical: false,
        pullSoftness: softness,
      );
    }
    final target = _mappedPlan(
      rects,
      ordered,
      material,
      first.shadows,
      frame,
      image,
      sceneOffset,
      vertical: vertical,
    );
    if (target == null) return null;
    final style = (
      material: material,
      shadows: first.shadows,
      vertical: vertical,
      quality: _config.quality,
      dpr: dpr,
      cohesion: k,
      motion: _config.motion,
    );
    final visualIds = allIdentified ? ids : null;
    final display = _identityRects(visualIds, style, target.sceneRects);
    if (listEquals(display, target.sceneRects)) return target;
    final animated = _mappedPlan(
      [for (final rect in display) rect.shift(-sceneOffset)],
      ordered,
      material,
      first.shadows,
      frame,
      image,
      sceneOffset,
      vertical: vertical,
    );
    // Never clip, stretch, or display an unavailable old shape. If a
    // transition exceeds the same source/paint envelope, snap to the
    // already validated target and seed a fresh visual history.
    if (animated == null) {
      _clearIdentity();
      _identityRects(visualIds, style, target.sceneRects);
      return target;
    }
    return animated;
  }

  _Plan? _mappedPlan(
    List<Rect> rects,
    List<_RenderAutoBody> ordered,
    DropletMaterial material,
    bool shadows,
    DropletSceneFrame frame,
    ui.Image image,
    Offset sceneOffset, {
    required bool vertical,
    double? pullSoftness,
  }) {
    final dpr = _config.dpr;
    final k = pullSoftness ?? _config.cohesion;
    final raw = rects.reduce((a, b) => a.expandToInclude(b));
    // The shader derives bend depth/strength and rim scale from its
    // optical frame, not the output canvas. A vertical union's overall
    // height includes every body and gap; using that height as the optical
    // unit would artificially amplify refraction. Keep the shared light
    // center but use one actual common body height.
    if (vertical) {
      final first = rects.first;
      for (var i = 0; i < rects.length; i++) {
        final rect = rects[i];
        if ((rect.height - first.height).abs() > 1e-8 ||
            (rect.center.dx - first.center.dx).abs() > 1e-8 ||
            rects.take(i).any((other) => other.overlaps(rect))) {
          return null;
        }
      }
    }
    final opticalFrame = (vertical || pullSoftness != null)
        ? Rect.fromCenter(
            center: raw.center,
            width: raw.width,
            height: pullSoftness == null
                ? rects.first.height
                : ordered.first.size.height,
          )
        : raw;
    final unit = opticalFrame.height / 120;
    // Match the isolated caster at the instant both bodies join.
    final press = pullSoftness == null
        ? 0.0
        : ordered.first._config.pull!.press;
    // A merged body needs the common union's exterior shadow, not the
    // independent casters' shadows inside the newly joined glass.
    final shadow = shadows
        ? DropletMergedShadow(
            opacity: .12 * (.55 + .45 * press),
            softness: 34 * (.6 + .4 * press) * unit,
            offset: 22 * (.5 + .5 * press) * unit,
          )
        : DropletMergedShadow.none;
    final extension = (rects.length - 1) * k / 4;
    final shadowReach = shadows
        ? shadow.offset * 1.6 + shadow.softness * 1.5 + 14 / dpr
        : 0.0;
    final padded = raw.inflate(extension + shadowReach + 2 / dpr);
    final canvas = Rect.fromLTRB(
      (padded.left * dpr).floorToDouble() / dpr,
      (padded.top * dpr).floorToDouble() / dpr,
      (padded.right * dpr).ceilToDouble() / dpr,
      (padded.bottom * dpr).ceilToDouble() / dpr,
    );
    final pixels = canvas.width * canvas.height * dpr * dpr;
    if (!canvas.isFinite ||
        canvas.isEmpty ||
        !_contains(paintBounds, canvas) ||
        !pixels.isFinite ||
        pixels > 1200000) {
      return null;
    }
    final sourceRect = canvas.shift(sceneOffset);
    // Clear default edge optics has zero mip blur and magnification. Bound
    // the complete chromatic bend reach plus a linear-sampling texel guard.
    final sx = image.width / frame.logicalSize.width;
    final sy = image.height / frame.logicalSize.height;
    if (!sx.isFinite || !sy.isFinite || sx <= 0 || sy <= 0) return null;
    final reach = 44 * unit * (1 + .12 * .35) + 2 / math.min(sx, sy);
    // Exterior shadow pixels never sample the scene. For moving pairs
    // bound the actual union plus AA and the complete bend envelope.
    final sampleBounds = pullSoftness == null
        ? sourceRect
        : raw.shift(sceneOffset).inflate(extension + 2 / dpr);
    if (!_contains(
      Offset.zero & frame.logicalSize,
      sampleBounds.inflate(reach),
    )) {
      return null;
    }
    final region = Rect.fromLTRB(
      sourceRect.left * sx,
      sourceRect.top * sy,
      sourceRect.right * sx,
      sourceRect.bottom * sy,
    );
    final geometry = DropletCohesionGeometry(
      shapes: [
        for (final rect in rects)
          DropletCohesionShape.roundedRect(
            rect.shift(-canvas.topLeft),
            corners: BorderRadius.circular(rect.shortestSide / 2),
          ),
      ],
      smoothness: k,
      opticalFrame: vertical || pullSoftness != null
          ? opticalFrame.shift(-canvas.topLeft)
          : null,
    );
    return (
      members: ordered.toSet(),
      canvas: canvas,
      region: region,
      geometry: geometry,
      material: material,
      shadow: shadow,
      sceneRects: [for (final rect in rects) rect.shift(sceneOffset)],
      movingMaterials: pullSoftness == null
          ? null
          : [
              for (final body in ordered)
                body._config.material.copyWith(
                  optics: body._config.material.optics.copyWith(
                    pressLight: body._config.pull!.light,
                    clearPressLight: _config.reduction >= 2,
                  ),
                ),
            ],
    );
  }

  bool _draw(PaintingContext context, Offset offset, _Plan plan) {
    final program = _config.program!;
    if (!identical(_shaderProgram, program)) {
      _shader?.dispose();
      _shader = null;
      _shaderProgram = program;
      try {
        _shader = program.fragmentShader();
      } catch (_) {
        return false;
      }
    }
    final shader = _shader;
    if (shader == null) return false;
    final canvas = context.canvas;
    canvas.save();
    try {
      canvas.translate(
        offset.dx + plan.canvas.left,
        offset.dy + plan.canvas.top,
      );
      DropletCohesionPainter(
        shader: shader,
        image: _config.reduction >= 1
            ? _image!
            : _frame?.imageWithNeighbors() ?? _image!,
        region: plan.region,
        output: plan.canvas.size,
        geometry: plan.geometry,
        material: plan.material,
        movingMaterials: plan.movingMaterials,
        shadow: plan.shadow,
        quality: _config.quality,
        dpr: _config.dpr,
      ).paint(canvas, plan.canvas.size);
      _frame?.recordDiagnosticOpticalDraw(plan.region);
      return true;
    } catch (_) {
      // A failed shader binding/draw cannot suppress any member.
      return false;
    } finally {
      canvas.restore();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final registry = _config.registry;
    registry.suppressed = 0;
    lastDrawGeometry = null;
    lastDrawCanvas = null;
    lastSuppressedMembers = 0;
    final painted = <_RenderAutoBody>{};
    final sceneRects = <Rect>[];
    while (painted.length < _config.expected) {
      final plan = _plan(painted);
      if (plan == null ||
          plan.members.any(painted.contains) ||
          !_draw(context, offset, plan)) {
        break;
      }
      painted.addAll(plan.members);
      sceneRects.addAll(plan.sceneRects);
      lastDrawGeometry ??= plan.geometry;
      lastDrawCanvas ??= plan.canvas;
    }
    if (painted.isNotEmpty) {
      _drawnSceneRects = sceneRects;
      registry.paintingMembers = painted;
    } else {
      _clearIdentity();
    }
    try {
      // Native row and its children remain in their original tree and paint
      // order; suppression is scoped to participating passive bodies only.
      super.paint(context, offset);
    } finally {
      lastSuppressedMembers = registry.suppressed;
      registry.paintingMembers = null;
    }
  }
}
