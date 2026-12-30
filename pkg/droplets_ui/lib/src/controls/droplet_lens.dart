export 'droplet_tabs_optical_lens.dart' show DropletTabsOpticalLens;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';

/// Optional programmatic controller for [DropletAnimatedLens]. Allows imperative
/// updates to lens bounds, interaction state, and brief landing glow without
/// rebuilding unrelated subtrees.
class DropletLensController extends ChangeNotifier {
  DropletLensController({
    this._target,
    this._pressed = false,
    this._dragging = false,
    this._hovered = false,
    this._lightPosition,
  });

  Rect? _target;
  bool _pressed, _dragging, _hovered;
  Offset? _lightPosition;
  int _glowEpoch = 0;
  double _glowIntensity = 0;

  Rect? get target => _target;
  bool get pressed => _pressed;
  bool get dragging => _dragging;
  bool get hovered => _hovered;
  Offset? get lightPosition => _lightPosition;
  int get _pulseEpoch => _glowEpoch;
  double get _pulseIntensity => _glowIntensity;

  set target(Rect? value) {
    if (_target == value) return;
    _target = value;
    notifyListeners();
  }

  set pressed(bool value) {
    if (_pressed == value) return;
    _pressed = value;
    notifyListeners();
  }

  set dragging(bool value) {
    if (_dragging == value) return;
    _dragging = value;
    notifyListeners();
  }

  set hovered(bool value) {
    if (_hovered == value) return;
    _hovered = value;
    notifyListeners();
  }

  set lightPosition(Offset? value) {
    if (_lightPosition == value) return;
    _lightPosition = value;
    notifyListeners();
  }

  /// Atomically updates target geometry and optional interaction state.
  void moveTo(
    Rect? target, {
    bool? pressed,
    bool? dragging,
    bool? hovered,
    Offset? lightPosition,
  }) {
    var changed = false;
    if (_target != target) {
      _target = target;
      changed = true;
    }
    if (pressed != null && _pressed != pressed) {
      _pressed = pressed;
      changed = true;
    }
    if (dragging != null && _dragging != dragging) {
      _dragging = dragging;
      changed = true;
    }
    if (hovered != null && _hovered != hovered) {
      _hovered = hovered;
      changed = true;
    }
    if (lightPosition != null && _lightPosition != lightPosition) {
      _lightPosition = lightPosition;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Triggers a brief landing glow flash (upstream `GLOW_BRIEF` timing).
  void pulseGlow({double intensity = 1.6}) {
    assert(intensity.isFinite && intensity >= 0 && intensity <= 12);
    _glowIntensity = intensity;
    _glowEpoch++;
    notifyListeners();
  }
}

/// A passive, spring-driven optical lens in the local coordinate system of
/// [child]. The child establishes layout and is painted once, above the lens.
/// [target] is a rectangle in logical pixels; null hides the lens.
///
/// Geometry, not a scaled screenshot, is sent to DropletSurface. The surface
/// inherits a compatible DropletScene automatically, or chooses its normal
/// standalone backend. Foreground widgets remain crisp: this does not refract
/// arbitrary labels or implement the upstream selected-text clipping effect.
class DropletAnimatedLens<T> extends StatefulWidget {
  /// Whether the nearest lens is traveling between options or held open.
  /// Use below [child] to adjust foreground contrast. Dependents rebuild
  /// at phase changes, independently of the spring's per-frame updates.
  /// Returns false outside a lens and when decorative motion is disabled.
  static bool isTravelingOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_LensTravel>()
          ?.notifier
          ?.value ??
      false;

  const DropletAnimatedLens({
    super.key,
    required this.target,
    required this.child,
    this.cornerRadius,
    this.material,
    this.restingColor,
    this.motion,
    this.pressed = false,
    this.dragging = false,
    this.hovered = false,
    this.snap = false,
    this.swellOnTravel = true,
    this.pressScale = const Size(1.12, 1.35),
    this.hoverExpansion = 0,
    this.lightPosition,
    this.renderer = DropletRenderMode.auto,
    this.quality,
    this.controller,
    this.externalRect,
    this.externalOpen,
  }) : _mode = _LensMode.rectangle,
       value = null,
       assert(cornerRadius == null || cornerRadius >= 0),
       assert(hoverExpansion >= 0);

  /// Creates a [DropletAnimatedLens] driven imperatively by a [DropletLensController]
  /// without needing to pass [target] directly.
  const DropletAnimatedLens.controlled({
    super.key,
    required DropletLensController this.controller,
    required this.child,
    this.cornerRadius,
    this.material,
    this.restingColor,
    this.motion,
    this.snap = false,
    this.swellOnTravel = true,
    this.pressScale = const Size(1.12, 1.35),
    this.hoverExpansion = 0,
    this.renderer = DropletRenderMode.auto,
    this.quality,
  }) : target = null,
       value = null,
       _mode = _LensMode.controlled,
       pressed = false,
       dragging = false,
       hovered = false,
       lightPosition = null,
       externalRect = null,
       externalOpen = null,
       assert(cornerRadius == null || cornerRadius >= 0),
       assert(hoverExpansion >= 0);

  /// Locates the unique [DropletLensTarget] whose value equals [value] after
  /// layout and springs the lens over its bounds.
  ///
  /// Targets can move because of scrolling, resizing, reordering, text
  /// scaling or a reading-direction change; the lens remeasures after layout
  /// and hides when no unique target matches. The lens stays passive:
  /// gestures, focus and semantics belong to the controls inside [child].
  ///
  /// Each registered target value must be unique within this lens. Duplicate
  /// values are reported through [FlutterError.reportError] and make that
  /// value ambiguous, hiding the lens while the duplicates exist.
  const DropletAnimatedLens.follow({
    super.key,
    required T value,
    required this.child,
    this.cornerRadius,
    this.material,
    this.restingColor,
    this.motion,
    this.snap = false,
    this.swellOnTravel = true,
    this.pressScale = const Size(1.12, 1.35),
    this.hoverExpansion = 0,
    this.renderer = DropletRenderMode.auto,
    this.quality,
  }) : target = null,
       controller = null,
       // ignore: prefer_initializing_formals
       value = value,
       _mode = _LensMode.follow,
       pressed = false,
       dragging = false,
       hovered = false,
       lightPosition = null,
       externalRect = null,
       externalOpen = null,
       assert(cornerRadius == null || cornerRadius >= 0),
       assert(hoverExpansion >= 0);

  final Rect? target;

  /// Optional externally computed painted rectangle in local coordinates.
  /// Must be paired with [externalOpen], finite, and nonempty. When paired
  /// (and neither reduced motion nor [snap] is active), internal travel/open
  /// springs stop and this rectangle is rendered directly (no double filtering
  /// or [pressScale] clamping). Under reduced motion or [snap], the canonical
  /// [target] rect is rendered instead so stale external state never pins the
  /// lens.
  final Rect? externalRect;

  /// Optional externally computed lift/clear amount paired with [externalRect].
  /// Must be finite and provided iff [externalRect] is non-null.
  final double? externalOpen;
  final DropletLensController? controller;
  final Widget child;

  /// The selected value followed by [DropletAnimatedLens.follow], or null for
  /// the rectangle and controller constructors.
  final T? value;
  final _LensMode _mode;

  /// Null uses a capsule, otherwise a spring-interpolated circular radius.
  final double? cornerRadius;
  final DropletMaterial? material;

  /// Optional flat resting highlight. When moving the optical material is used.
  final Color? restingColor;
  final DropletMotion? motion;
  final bool pressed, dragging, hovered, snap, swellOnTravel;
  final Size pressScale;

  /// Extra hover width/height as a fraction of the target height.
  final double hoverExpansion;

  /// Optional pointer position in the same local coordinates as [target].
  final Offset? lightPosition;
  final DropletRenderMode renderer;
  final DropletQuality? quality;

  @override
  State<DropletAnimatedLens<T>> createState() => _DropletLensState<T>();
}

enum _LensMode { rectangle, controlled, follow }

/// Registers a visible [child] under [value] for the nearest
/// [DropletAnimatedLens.follow] ancestor.
///
/// Values must be unique within a lens. Duplicate registrations are reported
/// as Flutter errors and make that value ambiguous, so the lens hides while
/// the duplicates exist. Removing the target, or changing its value away from
/// the selected one, hides a lens that was following it.
///
/// The target is passive: it adds no gesture recognizer, focus node or
/// semantics node. Put the real control inside [child].
class DropletLensTarget<T> extends StatefulWidget {
  const DropletLensTarget({
    super.key,
    required this.value,
    required this.child,
  });

  /// Identifier compared with [DropletAnimatedLens.value] to select this
  /// target. Must be unique among mounted targets under one lens.
  final T value;

  /// The widget whose bounds the lens follows.
  final Widget child;

  @override
  State<DropletLensTarget<T>> createState() => _DropletLensTargetState<T>();
}

class _DropletLensTargetState<T> extends State<DropletLensTarget<T>> {
  _DropletLensRegistry? _registry;
  late final _LensTargetHandle _handle;

  @override
  void initState() {
    super.initState();
    _handle = _LensTargetHandle(widget.value, _currentRenderBox);
  }

  RenderBox? _currentRenderBox() {
    if (!mounted) return null;
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.attached &&
        renderObject.hasSize) {
      return renderObject;
    }
    return null;
  }

  void _geometryMayHaveChanged() {
    _registry?.onChanged?.call();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final registry = context
        .dependOnInheritedWidgetOfExactType<_DropletLensScope>()
        ?.registry;
    if (registry == _registry) return;
    _registry?.unregister(_handle);
    _registry = registry;
    _handle.value = widget.value;
    _registry?.register(_handle);
  }

  @override
  void didUpdateWidget(DropletLensTarget<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _registry?.move(_handle, widget.value);
    } else {
      // A keyed sliver can move an existing repaint boundary without
      // laying out or repainting its child. Read its offset after layout.
      _geometryMayHaveChanged();
    }
  }

  @override
  void dispose() {
    _registry?.unregister(_handle);
    _registry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _DropletLensTargetBox(
    onGeometryMayHaveChanged: _geometryMayHaveChanged,
    child: widget.child,
  );
}

class _LensTravel extends InheritedNotifier<ValueNotifier<bool>> {
  const _LensTravel({required super.notifier, required super.child});
}

class _DropletLensState<T> extends State<DropletAnimatedLens<T>>
    with SingleTickerProviderStateMixin {
  final _traveling = ValueNotifier(false);
  final _x = DropletSpringState(0);
  final _y = DropletSpringState(0);
  final _w = DropletSpringState(0);
  final _h = DropletSpringState(0);
  final _radius = DropletSpringState(0);
  final _open = DropletSpringState(0);
  final _hover = DropletSpringState(0);
  final _frame = ValueNotifier<int>(0);
  final _registry = _DropletLensRegistry();
  final _reportedDuplicates = <Object?>{};
  double _briefGlow = 0;
  int _lastPulseEpoch = 0;
  Rect? _lastEffectiveTarget;
  Rect? _followRect;
  bool _measureScheduled = false;
  TextDirection? _direction;
  TextScaler? _textScaler;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  DropletMotion _motion = DropletMotion.elastic;
  bool _reduced = false;
  (Rect, double)? _externalPair;

  bool get _isFollow => widget._mode == _LensMode.follow;

  bool get _pressed => widget.controller?.pressed ?? widget.pressed;
  bool get _dragging => widget.controller?.dragging ?? widget.dragging;
  bool get _hovered => widget.controller?.hovered ?? widget.hovered;
  Offset? get _lightPosition =>
      widget.controller?.lightPosition ?? widget.lightPosition;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    widget.controller?.addListener(_controllerChanged);
    _lastPulseEpoch = widget.controller?._pulseEpoch ?? 0;
    _registry.onChanged = _scheduleFollowMeasure;
    _snapGeometry();
    if (_isFollow) _scheduleFollowMeasure();
  }

  void _controllerChanged() {
    if (!mounted) return;
    final ctrl = widget.controller;
    if (ctrl != null && ctrl._pulseEpoch != _lastPulseEpoch) {
      _lastPulseEpoch = ctrl._pulseEpoch;
      if (!_reduced && _motion.enabled) {
        _briefGlow = math.max(_briefGlow, ctrl._pulseIntensity);
      }
    }
    if (_lastEffectiveTarget == null && _target != null) {
      _snapGeometry();
    }
    _sync();
    _frame.value++;
  }

  Rect? get _target {
    final rect = _isFollow
        ? _followRect
        : widget.controller?.target ?? widget.target;
    if (rect == null) return null;
    if (!rect.isFinite || rect.isEmpty) {
      if (_isFollow) return null;
      throw ArgumentError.value(
        rect,
        'target',
        'Expected a finite nonempty rect',
      );
    }
    return rect;
  }

  void _scheduleFollowMeasure() {
    if (!mounted || !_isFollow || _measureScheduled) return;
    _measureScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted || !_isFollow) return;
      _measureFollowTarget();
    });
    if (binding.schedulerPhase == SchedulerPhase.idle) {
      binding.ensureVisualUpdate();
    }
  }

  void _diagnoseDuplicateTargets() {
    final duplicates = <Object?>{};
    for (final entry in _registry._targets.entries) {
      if (entry.value.length > 1) duplicates.add(entry.key);
    }
    _reportedDuplicates.removeWhere((value) => !duplicates.contains(value));
    for (final value in duplicates) {
      if (!_reportedDuplicates.add(value)) continue;
      final count = _registry._targets[value]!.length;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: FlutterError(
            'DropletAnimatedLens.follow requires unique DropletLensTarget '
            'values. Found $count targets with the duplicate value "$value".',
          ),
          library: 'droplets_ui',
          context: ErrorDescription('measuring DropletAnimatedLens.follow'),
        ),
      );
    }
  }

  void _measureFollowTarget() {
    if (!mounted || !_isFollow) return;
    _diagnoseDuplicateTargets();
    Rect? next;
    final bucket = _registry._targets[widget.value];
    if (bucket != null && bucket.length == 1) {
      final targetBox = bucket.single.renderBox;
      final root = context.findRenderObject();
      if (targetBox != null &&
          root is RenderBox &&
          root.attached &&
          root.hasSize) {
        final topLeft = targetBox.localToGlobal(Offset.zero, ancestor: root);
        final bottomRight = targetBox.localToGlobal(
          Offset(targetBox.size.width, targetBox.size.height),
          ancestor: root,
        );
        final rect = Rect.fromPoints(topLeft, bottomRight);
        if (rect.isFinite && !rect.isEmpty) next = rect;
      }
    }
    if (next == _followRect) return;
    final wasHidden = _followRect == null;
    setState(() {
      _followRect = next;
    });
    if (wasHidden && next != null) _snapGeometry();
    _sync();
  }

  double _targetRadius(Rect rect) => math.min(
    widget.cornerRadius ?? rect.shortestSide / 2,
    rect.shortestSide / 2,
  );

  void _snapGeometry() {
    final target = _target;
    _lastEffectiveTarget = target;
    if (target != null) {
      _x.snap(target.center.dx);
      _y.snap(target.center.dy);
      _w.snap(target.width);
      _h.snap(target.height);
      _radius.snap(_targetRadius(target));
    }
    _open.snap(0);
    _traveling.value = false;
    _hover.snap(0);
    _briefGlow = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final direction = Directionality.maybeOf(context);
    final scaler = MediaQuery.maybeTextScalerOf(context);
    if (_direction != direction || _textScaler != scaler) {
      _direction = direction;
      _textScaler = scaler;
    }
    if (_isFollow) _scheduleFollowMeasure();
    _sync();
  }

  @override
  void didUpdateWidget(DropletAnimatedLens<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_controllerChanged);
      widget.controller?.addListener(_controllerChanged);
      _lastPulseEpoch = widget.controller?._pulseEpoch ?? 0;
    }
    if (_isFollow) {
      _scheduleFollowMeasure();
    } else if (oldWidget._mode == _LensMode.follow) {
      _followRect = null;
      _reportedDuplicates.clear();
    }
    if (_lastEffectiveTarget == null && _target != null) _snapGeometry();
    _sync();
  }

  /// Validates that [externalRect] and [externalOpen] are strictly paired and
  /// finite (and [externalRect] is nonempty). Throws [ArgumentError] on
  /// mismatch or invalid values, matching [target] and [pressScale].
  (Rect, double)? _validateExternal() {
    final external = widget.externalRect;
    final open = widget.externalOpen;
    if (external == null && open == null) return null;
    if (external == null && open != null) {
      throw ArgumentError.value(
        open,
        'externalOpen',
        'Must be null when externalRect is null',
      );
    }
    if (external != null && open == null) {
      throw ArgumentError.value(
        open,
        'externalOpen',
        'Must be provided when externalRect is non-null',
      );
    }
    if (!external!.isFinite || external.isEmpty) {
      throw ArgumentError.value(
        external,
        'externalRect',
        'Expected a finite nonempty rect',
      );
    }
    if (!open!.isFinite) {
      throw ArgumentError.value(
        open,
        'externalOpen',
        'Expected a finite value',
      );
    }
    return (external, open);
  }

  void _sync() {
    if (!widget.pressScale.isFinite ||
        widget.pressScale.width < 1 ||
        widget.pressScale.height < 1) {
      throw ArgumentError.value(widget.pressScale, 'pressScale');
    }
    final externalPair = _validateExternal();
    _externalPair = externalPair;
    _motion = widget.motion ?? DropletTheme.of(context).motion;
    _reduced =
        dropletSystemReducedMotion(context) ||
        !TickerMode.valuesOf(context).enabled;
    final target = _target;
    final moved = target?.center != _lastEffectiveTarget?.center;
    _lastEffectiveTarget = target;
    if (target == null || widget.snap || _reduced || !_motion.enabled) {
      _ticker.stop();
      _snapGeometry();
      return;
    }
    if (externalPair != null) {
      _ticker.stop();
      // Reset internal open state so leaving external mode later starts clean.
      _open.snap(0);
      final extOpen = externalPair.$2.clamp(0.0, 1.15);
      _traveling.value = extOpen > 0.002 || _pressed || _dragging;
      return;
    }
    _traveling.value = _isOpen(target, moved: moved);
    final changed =
        _x.x != target.center.dx ||
        _y.x != target.center.dy ||
        _w.x != target.width ||
        _h.x != target.height ||
        _radius.x != _targetRadius(target) ||
        _open.x != (_pressed || _dragging ? 1 : 0) ||
        _hover.x != (_hovered ? 1 : 0) ||
        _briefGlow > 0.002;
    if (changed && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  bool _isOpen(Rect target, {bool moved = false}) {
    if (_pressed || _dragging) return true;
    // Close on the first arrival. A rebound across the edge of the landing
    // band is still the same trip and should not reopen the lens.
    if (!widget.swellOnTravel || (!moved && !_traveling.value)) return false;
    return (Offset(_x.x, _y.x) - target.center).distance > target.width * .06;
  }

  void _tick(Duration elapsed) {
    final target = _target;
    if (target == null) {
      _ticker.stop();
      return;
    }
    final dt = ((elapsed - _last).inMicroseconds / 1000000).clamp(0.0, 0.05);
    _last = elapsed;
    final spec = _dragging ? DropletSpringSpec.drag : DropletSpringSpec.slide;
    final a = _x.step(target.center.dx, spec, dt);
    final b = _y.step(target.center.dy, spec, dt);
    final c = _w.step(target.width, spec, dt);
    final d = _h.step(target.height, spec, dt);
    final e = _radius.step(_targetRadius(target), spec, dt);
    _traveling.value = _isOpen(target);
    final f = _open.step(
      _traveling.value ? 1 : 0,
      _motion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    final g = _hover.step(
      _hovered ? 1 : 0,
      _motion.hoverX,
      dt,
      absoluteVelocityThreshold: true,
    );
    var h = false;
    if (_briefGlow > 0.002) {
      _briefGlow *= math.exp(-dt * 6.5);
      h = true;
    } else if (_briefGlow != 0) {
      _briefGlow = 0;
    }
    if (!(a || b || c || d || e || f || g || h)) _ticker.stop();
    _frame.value++;
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_controllerChanged);
    _registry.clear();
    _ticker.dispose();
    _traveling.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final material = widget.material ?? theme.material;
    Widget content = widget.child;
    if (_isFollow) {
      content = _DropletLensScope(
        registry: _registry,
        child: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            _scheduleFollowMeasure();
            return false;
          },
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (_) {
              _scheduleFollowMeasure();
              return false;
            },
            child: _LensLayoutObserver(
              onLayout: _scheduleFollowMeasure,
              child: widget.child,
            ),
          ),
        ),
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _frame,
                builder: (context, _) {
                  final target = _target;
                  if (target == null) return const SizedBox.shrink();
                  final externalPair = _externalPair;
                  final useExternal =
                      externalPair != null &&
                      !_reduced &&
                      _motion.enabled &&
                      !widget.snap;
                  final amount = useExternal
                      ? externalPair.$2.clamp(0.0, 1.15)
                      : (_reduced || !_motion.enabled || widget.snap
                            ? 0.0
                            : _open.x.clamp(0.0, 1.15));
                  final Rect rect;
                  final double height;
                  if (useExternal) {
                    rect = externalPair.$1;
                    height = externalPair.$1.height;
                  } else if (externalPair != null) {
                    // Reduced motion / snap with external geometry: snap to
                    // canonical target rect so stale externalRect cannot pin.
                    rect = target;
                    height = target.height;
                  } else {
                    final hover =
                        _hover.x.clamp(0.0, 1.15) * widget.hoverExpansion;
                    final width = math.max(
                      0.01,
                      _w.x * (1 + (widget.pressScale.width - 1) * amount) +
                          _h.x * hover,
                    );
                    height = math.max(
                      0.01,
                      _h.x * (1 + (widget.pressScale.height - 1) * amount) +
                          _h.x * hover,
                    );
                    rect = Rect.fromCenter(
                      center: Offset(_x.x, _y.x),
                      width: width,
                      height: height,
                    );
                  }
                  final resting = widget.restingColor;
                  final moving =
                      !_reduced &&
                      _motion.enabled &&
                      !widget.snap &&
                      (useExternal
                          ? (amount > 0.002 || _pressed || _dragging)
                          : (amount > 0 ||
                                _briefGlow > 0.002 ||
                                _pressed ||
                                _dragging ||
                                (_ticker.isActive &&
                                    (_x.x != target.center.dx ||
                                        _y.x != target.center.dy ||
                                        _w.x != target.width ||
                                        _h.x != target.height))));
                  final effective = resting == null || moving
                      ? () {
                          final optics = material.optics;
                          final supportsLight =
                              !material.isSolid &&
                              optics.bendMode == DropletBendMode.edge &&
                              optics.reflection == 0;
                          if (!supportsLight || optics.pressLight != null) {
                            return material;
                          }
                          final lightPos = _lightPosition;
                          final relativeLight =
                              (lightPos ?? rect.center) - rect.center;
                          final glowStrength =
                              (amount.clamp(0.0, 1.0) * 0.45 + _briefGlow)
                                  .clamp(0.0, 12.0);
                          return material.copyWith(
                            optics: optics.copyWith(
                              pressLight: DropletPressLight(
                                direction: relativeLight,
                                directionalMix: lightPos == null
                                    ? 0
                                    : amount.clamp(0.0, 1.0) * 0.35,
                                glow: DropletLightSpot(
                                  center: relativeLight,
                                  radius: math.max(1.0, height * 1.65),
                                  amount: glowStrength,
                                ),
                              ),
                            ),
                          );
                        }()
                      : DropletMaterial.solid(resting);
                  final shape = widget.cornerRadius == null
                      ? const StadiumBorder()
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            useExternal
                                ? math.min(
                                    widget.cornerRadius!,
                                    rect.shortestSide / 2,
                                  )
                                : (_radius.x *
                                          (1 +
                                              (widget.pressScale.height - 1) *
                                                  amount))
                                      .clamp(0.0, rect.shortestSide / 2),
                          ),
                        );
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fromRect(
                        rect: rect,
                        child: DropletSurface(
                          material: effective,
                          shape: shape,
                          renderer: widget.renderer,
                          quality: widget.quality,
                          // Restore the highlight as the lens closes. Waiting
                          // for the geometry ticker to settle causes a flash
                          // and leaves dark text on clear glass after landing.
                          child:
                              moving &&
                                  resting != null &&
                                  amount < 1 &&
                                  widget.swellOnTravel &&
                                  _briefGlow == 0
                              ? ColoredBox(
                                  color: resting.withValues(
                                    alpha: resting.a * (1 - amount),
                                  ),
                                )
                              : const SizedBox.expand(),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        _LensTravel(notifier: _traveling, child: content),
      ],
    );
  }
}

class _LensTargetHandle {
  _LensTargetHandle(this.value, this._renderBox);

  Object? value;
  final RenderBox? Function() _renderBox;

  RenderBox? get renderBox => _renderBox();
}

class _DropletLensRegistry {
  final Map<Object?, Set<_LensTargetHandle>> _targets =
      <Object?, Set<_LensTargetHandle>>{};
  VoidCallback? onChanged;

  void register(_LensTargetHandle handle) {
    _targets.putIfAbsent(handle.value, () => <_LensTargetHandle>{}).add(handle);
    onChanged?.call();
  }

  void unregister(_LensTargetHandle handle) {
    final bucket = _targets[handle.value];
    if (bucket == null || !bucket.remove(handle)) return;
    if (bucket.isEmpty) _targets.remove(handle.value);
    onChanged?.call();
  }

  void move(_LensTargetHandle handle, Object? value) {
    if (handle.value == value) return;
    final previous = handle.value;
    final bucket = _targets[previous];
    if (bucket != null) {
      bucket.remove(handle);
      if (bucket.isEmpty) _targets.remove(previous);
    }
    handle.value = value;
    _targets.putIfAbsent(value, () => <_LensTargetHandle>{}).add(handle);
    onChanged?.call();
  }

  void clear() {
    onChanged = null;
    _targets.clear();
  }
}

class _DropletLensScope extends InheritedWidget {
  const _DropletLensScope({required this.registry, required super.child});

  final _DropletLensRegistry registry;

  @override
  bool updateShouldNotify(_DropletLensScope oldWidget) =>
      !identical(registry, oldWidget.registry);
}

class _DropletLensTargetBox extends SingleChildRenderObjectWidget {
  const _DropletLensTargetBox({
    required this.onGeometryMayHaveChanged,
    required super.child,
  });

  final VoidCallback onGeometryMayHaveChanged;

  @override
  _RenderDropletLensTargetBox createRenderObject(BuildContext context) =>
      _RenderDropletLensTargetBox(onGeometryMayHaveChanged);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderDropletLensTargetBox renderObject,
  ) {
    renderObject.onGeometryMayHaveChanged = onGeometryMayHaveChanged;
  }
}

class _RenderDropletLensTargetBox extends RenderProxyBox {
  _RenderDropletLensTargetBox(this.onGeometryMayHaveChanged);

  VoidCallback onGeometryMayHaveChanged;
  Offset? _paintedPosition;
  Size? _paintedSize;

  @override
  void performLayout() {
    super.performLayout();
    onGeometryMayHaveChanged();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (attached && hasSize) {
      final position = localToGlobal(Offset.zero);
      final nextSize = size;
      if (position != _paintedPosition || nextSize != _paintedSize) {
        _paintedPosition = position;
        _paintedSize = nextSize;
        onGeometryMayHaveChanged();
      }
    }
    super.paint(context, offset);
  }
}

class _LensLayoutObserver extends SingleChildRenderObjectWidget {
  const _LensLayoutObserver({required this.onLayout, required super.child});

  final VoidCallback onLayout;

  @override
  _RenderLensLayoutObserver createRenderObject(BuildContext context) =>
      _RenderLensLayoutObserver(onLayout);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderLensLayoutObserver renderObject,
  ) {
    renderObject.onLayout = onLayout;
  }
}

class _RenderLensLayoutObserver extends RenderProxyBox {
  _RenderLensLayoutObserver(this.onLayout);

  VoidCallback onLayout;

  @override
  void performLayout() {
    super.performLayout();
    onLayout();
  }
}
