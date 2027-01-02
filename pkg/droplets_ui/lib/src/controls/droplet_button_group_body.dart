import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_button_group_geometry.dart';
import '../foundation/droplet_surface.dart';

/// Internal shared optical backing for a leaf toolbar. Foreground children
/// are mounted exactly once and never captured; the group owns no image
/// readback. A scene supplies one existing background frame. An explicit
/// source is an opt-in mapping of its region to the padded optical envelope.
class DropletButtonGroupBody extends StatefulWidget {
  const DropletButtonGroupBody({
    super.key,
    required this.axis,
    required this.material,
    required this.motion,
    required this.pressed,
    required this.hovered,
    required this.child,
    this.source,
  });

  final Axis axis;
  final DropletMaterial material;
  final DropletMotion motion;
  final bool pressed, hovered;
  final Widget child;
  final DropletImageSource? source;

  @override
  State<DropletButtonGroupBody> createState() => _DropletButtonGroupBodyState();
}

class _DropletButtonGroupBodyState extends State<DropletButtonGroupBody>
    with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  final _press = DropletSpringState(0);
  final _hoverX = DropletSpringState(0);
  final _hoverY = DropletSpringState(0);
  late final Ticker _ticker;
  final _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;
  Size? _size;
  _GroupMapping? _mapping;
  ValueListenable<DropletSceneFrame?>? _frames;
  Listenable? _geometryChanges;
  ui.Image? _explicitImage;
  bool _scheduled = false, _prepared = false, _supported = false;
  bool _hasSceneNeighbors = false;
  bool _reduced = false;
  bool? _frost;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _replaceExplicit();
  }

  void _replaceExplicit() {
    final next = widget.source?.image.clone();
    final previous = _explicitImage;
    _explicitImage = next;
    previous?.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final frames = widget.source == null
        ? DropletSceneFrame.maybeOf(context)
        : null;
    _listenToFrames(frames);
    _configure();
  }

  void _listenToFrames(ValueListenable<DropletSceneFrame?>? frames) {
    if (identical(_frames, frames)) return;
    _frames?.removeListener(_onSceneChanged);
    _geometryChanges?.removeListener(_onSceneChanged);
    _geometryChanges = null;
    _frames = frames;
    _frames?.addListener(_onSceneChanged);
  }

  void _onSceneChanged() {
    if (!mounted) return;
    _schedule();
  }

  @override
  void didUpdateWidget(DropletButtonGroupBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    final mappingChanged =
        oldWidget.axis != widget.axis ||
        oldWidget.source?.rect != widget.source?.rect ||
        !identical(oldWidget.source?.image, widget.source?.image);
    final reconfigure =
        mappingChanged ||
        oldWidget.material != widget.material ||
        oldWidget.motion != widget.motion ||
        (oldWidget.source == null) != (widget.source == null);
    if (mappingChanged) _releaseMapping();
    if (!identical(oldWidget.source?.image, widget.source?.image)) {
      _replaceExplicit();
    }
    if ((oldWidget.source == null) != (widget.source == null)) {
      _listenToFrames(
        widget.source == null ? DropletSceneFrame.maybeOf(context) : null,
      );
    }
    if (reconfigure) {
      _configure();
    } else {
      // Press/hover-only updates retarget springs; layout, mapping and scene
      // observation inputs are unchanged, so no post-frame remeasure is needed.
      _syncMotion();
    }
  }

  final _neighborKey = Object();
  bool _reportedNeighbor = false;
  void Function(Object)? _removeNeighborFn;

  void _syncNeighbor(Size? size) {
    final shouldReport =
        !widget.material.isSolid &&
        widget.material.tint.a >= 0.70 &&
        size != null &&
        !size.isEmpty;
    if (!shouldReport) {
      if (_reportedNeighbor) {
        _reportedNeighbor = false;
        _removeNeighborFn?.call(_neighborKey);
        _removeNeighborFn = null;
      }
      return;
    }
    _reportedNeighbor = true;
    _removeNeighborFn = DropletScene.neighborRemoverOf(context);
    final color = widget.material.tint.withValues(alpha: 1.0);
    final radius = BorderRadius.circular(
      widget.axis == Axis.vertical ? 24.0 : size.shortestSide / 2,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ro = context.findRenderObject();
      if (ro is RenderBox && ro.attached && ro.hasSize) {
        DropletScene.reportNeighbor(context, _neighborKey, ro, radius, color);
      }
    });
  }

  void _configure({bool schedule = true}) {
    final optics = widget.material.optics;
    _reduced =
        !widget.motion.enabled ||
        dropletSystemReducedMotion(context) ||
        !TickerMode.valuesOf(context).enabled;
    final hasSceneNeighbors = _frames?.value?.hasNeighbors ?? false;
    _hasSceneNeighbors = hasSceneNeighbors;
    final useReflectiveLens =
        widget.source == null &&
        !widget.material.isSolid &&
        widget.material.blurSigma <= 0.01 &&
        widget.material.tint.a < 0.35 &&
        optics.bendMode == DropletBendMode.edge &&
        hasSceneNeighbors;
    _supported =
        !useReflectiveLens &&
        !widget.material.isSolid &&
        optics.bendMode == DropletBendMode.edge &&
        optics.pressLight == null &&
        optics.reflection == 0 &&
        !(MediaQuery.maybeHighContrastOf(context) ?? false);
    final frost = widget.material.blurSigma > .01;
    if (!_supported || (_frost != null && frost != _frost)) {
      _releaseMapping();
    }
    if (_supported &&
        (widget.source != null || _frames != null) &&
        _frost != frost) {
      _prepared = false;
      _frost = frost;
      final generation = ++_generation;
      DropletCohesionSurface.precache(widget.material).then<void>(
        (_) {
          if (mounted && generation == _generation) {
            _prepared = true;
            _schedule();
          }
        },
        onError: (Object _, StackTrace _) {
          if (mounted && generation == _generation) {
            _prepared = false;
            _schedule();
          }
        },
      );
    }
    _syncMotion();
    if (schedule) _schedule();
  }

  void _schedule() {
    if (!mounted || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _measure();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onGeometry() {
    // While using the native fallback no paint-based source polling is needed.
    if (_supported && (_frames != null || widget.source != null)) _schedule();
  }

  void _measure() {
    final object = _key.currentContext?.findRenderObject();
    if (object is! RenderBox || !object.attached || !object.hasSize) return;
    final size = object.size;
    final frame = _frames?.value;
    final geometryChanges = frame?.geometryChanges;
    if (!identical(geometryChanges, _geometryChanges)) {
      _geometryChanges?.removeListener(_onSceneChanged);
      _geometryChanges = geometryChanges;
      _geometryChanges?.addListener(_onSceneChanged);
    }
    final hasSceneNeighbors = frame?.hasNeighbors ?? false;
    if (hasSceneNeighbors != _hasSceneNeighbors) {
      _configure(schedule: false);
      _frame.value++;
    }
    final candidate = _resolve(object, size, frame);
    final previous = _mapping;
    final changed = candidate == null
        ? previous != null
        : previous == null ||
              !identical(candidate.original, previous.original) ||
              candidate.region != previous.region ||
              candidate.bounds != previous.bounds;
    if (!changed && size == _size) return;
    _GroupMapping? next = previous;
    if (changed) {
      next = null;
      if (candidate != null) {
        try {
          next = _GroupMapping(
            original: candidate.original,
            image:
                previous != null &&
                    identical(candidate.original, previous.original)
                ? previous.image
                : candidate.original.clone(),
            bounds: candidate.bounds,
            region: candidate.region,
          );
        } catch (_) {
          // The producer may have invalidated its source before publication.
          // Do not paint a stale or fabricated texture.
        }
      }
    }
    setState(() {
      _size = size;
      _mapping = next;
      _syncMotion();
    });
    if (changed && !identical(previous?.image, next?.image)) {
      previous?.image.dispose();
    }
  }

  _GroupSourceRegion? _resolve(
    RenderBox object,
    Size size,
    DropletSceneFrame? frame,
  ) {
    if (!_supported || !_prepared || !size.isFinite || size.isEmpty) {
      return null;
    }
    var bounds = DropletButtonGroupGeometry.envelope(size, widget.axis);
    final source = widget.source;
    final explicit = _explicitImage;
    late final ui.Image image;
    late final Rect region;
    if (source != null) {
      if (explicit == null) return null;
      image = explicit;
      region =
          source.rect ??
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    } else {
      if (frame == null ||
          !frame.boundary.attached ||
          !frame.boundary.hasSize ||
          frame.boundary.size != frame.logicalSize ||
          frame.boundary.owner != object.owner) {
        return null;
      }
      final transform = object.getTransformTo(frame.boundary);
      final m = transform.storage;
      // Keep fractional translations exactly. Rotations, scales, shear
      // and perspective fall back to the existing surface backend.
      const epsilon = 1e-8;
      if (!m.every((v) => v.isFinite) ||
          (m[0] - 1).abs() > epsilon ||
          (m[5] - 1).abs() > epsilon ||
          m[1].abs() > epsilon ||
          m[4].abs() > epsilon ||
          m[3].abs() > epsilon ||
          m[7].abs() > epsilon ||
          (m[15] - 1).abs() > epsilon ||
          !m[12].isFinite ||
          !m[13].isFinite) {
        return null;
      }
      // A partially off-scene native body should use the regular backend,
      // rather than drawing an incomplete shared body.
      image = frame.image;
      final mapped = DropletButtonGroupGeometry.sceneMapping(
        size: size,
        axis: widget.axis,
        sceneSize: frame.logicalSize,
        imageSize: Size(image.width.toDouble(), image.height.toDouble()),
        sceneOffset: Offset(m[12], m[13]),
      );
      if (mapped == null) return null;
      bounds = mapped.bounds;
      region = mapped.region;
    }
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    if (!bounds.isFinite || bounds.isEmpty || !dpr.isFinite || dpr <= 0) {
      return null;
    }
    final pixels = (bounds.width * dpr).ceil() * (bounds.height * dpr).ceil();
    if (pixels > 4000000 || !DropletImageSource(image, rect: region).isValid) {
      return null;
    }
    return _GroupSourceRegion(image, bounds, region);
  }

  void _syncMotion() {
    if (_reduced) {
      _ticker.stop();
      _press.snap(0);
      _hoverX.snap(0);
      _hoverY.snap(0);
      return;
    }
    final press = widget.pressed ? 1.0 : 0.0;
    final hover = widget.hovered ? 1.0 : 0.0;
    if (!_ticker.isActive &&
        (_press.x != press || _hoverX.x != hover || _hoverY.x != hover)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = math.min(.05, (elapsed - _last).inMicroseconds / 1000000);
    _last = elapsed;
    final press = widget.pressed ? 1.0 : 0.0;
    final hover = widget.hovered ? 1.0 : 0.0;
    final a = _press.step(press, widget.motion.press, dt);
    final b = _hoverX.step(hover, widget.motion.hoverX, dt);
    final c = _hoverY.step(hover, widget.motion.hoverY, dt);
    if (!(a || b || c)) _ticker.stop();
    _frame.value++;
  }

  void _releaseMapping() {
    _mapping?.image.dispose();
    _mapping = null;
  }

  @override
  void dispose() {
    if (_reportedNeighbor) {
      _removeNeighborFn?.call(_neighborKey);
      _removeNeighborFn = null;
    }
    _frames?.removeListener(_onSceneChanged);
    _geometryChanges?.removeListener(_onSceneChanged);
    _ticker.dispose();
    _frame.dispose();
    _releaseMapping();
    _explicitImage?.dispose();
    super.dispose();
  }

  DropletButtonGroupGeometry _geometryFor(Size size) =>
      DropletButtonGroupGeometry(
        size: size,
        axis: widget.axis,
        press: _press.x,
        hoverX: _hoverX.x,
        hoverY: _hoverY.x,
      );

  Widget _background(BuildContext context) {
    final size = _size;
    final mapping = _mapping;
    // Before the first post-layout measurement, paint the ordinary glass
    // from the current constraints so the group never flashes unbacked.
    if (mapping != null && size != null && !size.isEmpty) {
      final geometry = _geometryFor(size);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fromRect(
            key: const ValueKey('cohesive-group-body'),
            rect: mapping.bounds,
            child: DropletCohesionSurface(
              outputSize: mapping.bounds.size,
              geometry: geometry.geometry(origin: mapping.bounds.topLeft),
              source: DropletImageSource(mapping.image, rect: mapping.region),
              material: widget.material,
              quality: DropletTheme.of(context).quality,
              shadow: geometry.shadow,
            ),
          ),
        ],
      );
    }
    return LayoutBuilder(
      key: const ValueKey('native-group-backing'),
      builder: (context, bounds) {
        // The label already animates the width. Sample this layout directly
        // instead of springing towards last frame's size.
        final size = bounds.biggest;
        final geometry = _geometryFor(size);
        final hasNeighbors = _hasSceneNeighbors;
        final autoReflect =
            widget.source == null &&
            !widget.material.isSolid &&
            widget.material.blurSigma <= 0.01 &&
            widget.material.tint.a < 0.35 &&
            widget.material.optics.bendMode == DropletBendMode.edge &&
            widget.material.optics.reflection == 0 &&
            hasNeighbors;
        final effectiveMat = autoReflect
            ? widget.material.copyWith(
                optics: widget.material.optics.copyWith(
                  reflection: 1.0,
                  reflectionReach: (size.shortestSide * 0.85).clamp(24.0, 48.0),
                ),
              )
            : widget.material;
        final body = geometry.body;
        return OverflowBox(
          minWidth: body.width,
          maxWidth: body.width,
          minHeight: body.height,
          maxHeight: body.height,
          child: DropletSurface(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(geometry.radius),
            ),
            material: effectiveMat,
            child: const SizedBox.expand(),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    _syncNeighbor(_size);
    return _GroupGeometryObserver(
      key: _key,
      onLayout: _schedule,
      onPaint: _onGeometry,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) => _background(context),
                ),
              ),
            ),
          ),
          // Keep the actual native controls mounted even when the backend
          // changes from native to explicit or a scene frame is replaced.
          KeyedSubtree(
            key: const ValueKey('group-foreground'),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _GroupSourceRegion {
  const _GroupSourceRegion(this.original, this.bounds, this.region);
  final ui.Image original;
  final Rect bounds, region;
}

class _GroupMapping {
  const _GroupMapping({
    required this.original,
    required this.image,
    required this.bounds,
    required this.region,
  });
  final ui.Image original, image;
  final Rect bounds, region;
}

/// Observe actual paint/layout to remap after scrolling and fractional
/// translations. Retained ancestor transforms are signaled separately by
/// DropletSceneController.invalidateGeometry. No capture is done here.
class _GroupGeometryObserver extends SingleChildRenderObjectWidget {
  const _GroupGeometryObserver({
    super.key,
    required this.onLayout,
    required this.onPaint,
    required super.child,
  });
  final VoidCallback onLayout, onPaint;

  @override
  _RenderGroupGeometryObserver createRenderObject(BuildContext context) =>
      _RenderGroupGeometryObserver(onLayout, onPaint);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderGroupGeometryObserver renderObject,
  ) {
    renderObject
      ..onLayout = onLayout
      ..onPaint = onPaint;
  }
}

class _RenderGroupGeometryObserver extends RenderProxyBox {
  _RenderGroupGeometryObserver(this.onLayout, this.onPaint);
  VoidCallback onLayout, onPaint;

  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPaint();
  }
}
