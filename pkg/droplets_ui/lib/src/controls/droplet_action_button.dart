import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_page_optics.dart';
import '../foundation/droplet_page_optics_host.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_sweep_origin.dart';
import '../physics/droplet_motion.dart';
import '../physics/droplet_pull.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_async_action.dart';
import 'droplet_button_shadow.dart';
import 'droplet_content_swap.dart';

/// Optional page-sweep configuration for [DropletActionButton].
///
/// When provided and a [DropletPageOpticsHost] is present in the widget tree,
/// activating the action button runs the full upstream Gather (`1500ms`) ->
/// Strike (`175ms`) -> Turn -> Wave (`240ms` clipped release + full wave)
/// choreography synchronized with the button's `pending -> success` transition.
final class DropletActionSweep {
  const DropletActionSweep({
    this.from = PageWaveFrom.center,
    this.palette,
    this.onChange,
    this.root = false,
    this.keepOrigin = true,
  });

  /// Wave entry origin or side (defaults to [PageWaveFrom.center]).
  final PageWaveFrom from;

  /// Optional 4-stop OKLab palette `[deep, vivid, light, pale]`.
  final List<Color>? palette;

  /// State mutation executed on the exact turn frame when the wave launches.
  final FutureOr<void> Function()? onChange;

  /// Whether to target the outermost [DropletPageOpticsHost] (`true`) or the
  /// nearest enclosing host (`false`, default).
  final bool root;

  /// Whether to keep this button crisp above the gather field when
  /// [from] is [PageWaveFrom.center].
  final bool keepOrigin;
}

// Both themes use a uniform neutral backdrop when no real source exists.
// Resolve it before the first paint so a stale async completion cannot
// switch a mounted button back to the previous theme.
final _lightSource = _neutralSource(const Color(0xFFECECEE));
final _darkSource = _neutralSource(const Color(0xFF121315));

DropletImageSource? _neutralSource(Color color) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(color, BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return DropletImageSource(picture.toImageSync(2, 2));
  } catch (_) {
    // Backends without picture rasterization use the painted contour.
    return null;
  } finally {
    picture.dispose();
  }
}

/// An asynchronous action with a native button's focus, keyboard and semantics.
/// A full-sized droplet and a retracting body melt through one continuous
/// smooth-min optical field with full hover/press spring swell, elastic pull,
/// transition nod, success pulse, exterior drop shadow, and optional page-sweep
/// synchronization via [sweep].
class DropletActionButton extends StatefulWidget {
  const DropletActionButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.onStarted,
    this.onCompleted,
    this.onError,
    this.contentBuilder,
    this.controller,
    this.resetKey,
    this.resetAfter,
    this.icon,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.material,
    this.motion,
    this.source,
    this.quality,
    this.sweep,
  });

  final Future<void> Function()? onPressed;
  final Widget child;

  /// Called exactly once, synchronously, when an operation starts.
  final void Function()? onStarted;

  /// Called exactly once when an operation completes successfully.
  final void Function()? onCompleted;

  /// Called with the original error and stack trace when an operation fails.
  final void Function(Object, StackTrace)? onError;

  /// Builds the label for the current phase.
  ///
  /// `child` is the default content for the current phase (the idle [child],
  /// or the built-in working/completed/failed feedback). Return `child` to
  /// keep the built-in feedback for any omitted phase.
  final Widget Function(
    BuildContext context,
    DropletActionState state,
    Widget child,
  )?
  contentBuilder;

  /// Optional external lifecycle controller. When omitted, the widget owns
  /// and disposes its controller. External owners dispose their controllers.
  final DropletActionController? controller;

  final Widget? icon;
  final Object? resetKey;
  final Duration? resetAfter;

  /// Native button styling; background is always transparent so that the
  /// signature optical bodies are visible. The optical geometry stays pill
  /// shaped even if a custom style supplies a different native focus shape.
  final DropletButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;
  final DropletMaterial? material;
  final DropletMotion? motion;

  /// Optional explicit image region for the complete output. When omitted,
  /// clear action buttons automatically sample an enclosing [DropletScene] if
  /// available, and tinted action buttons render full GPU bevel/specular optics
  /// automatically.
  final DropletImageSource? source;
  final DropletQuality? quality;

  /// Optional page-sweep integration executed via [DropletPageOpticsHost].
  final DropletActionSweep? sweep;

  @override
  State<DropletActionButton> createState() => _DropletActionButtonState();
}

class _DropletActionButtonState extends State<DropletActionButton>
    with SingleTickerProviderStateMixin {
  late DropletActionController _controller;
  bool _ownsController = false;
  // Pinned engine.ts:493–500 & glass-layer.tsx:210–237.
  static const _in = DropletSpringSpec(omega: 13, zeta: .7);
  static const _out = DropletSpringSpec(omega: 5, zeta: .72);
  static const _hoverXSpec = DropletSpringSpec(omega: 17, zeta: .42);
  static const _hoverYSpec = DropletSpringSpec(omega: 12, zeta: .34);
  static const _pressSpec = DropletSpringSpec(omega: 16, zeta: .6);
  // Upstream GlassActionButton constants (seconds unless noted).
  static const _checkedAt = .54; // check draw: .12s delay + .42s draw
  static const _successWait = .6;
  static const _swellHold = _checkedAt + _successWait; // 1.14 s swollen
  static const _mergedShift = 3.0;
  static const _pulseKick = Offset(24, 20); // PULSE_KICK, px/s spring kick
  static const _bendAmount = .5; // PULSE_BEND.amount
  static const _hoverGrow = .08; // HOVER_GROW
  static const _transitionCurve = Cubic(.2, .8, .2, 1);

  final _apart = DropletSpringState(1);
  final _hoverX = DropletSpringState(0);
  final _hoverY = DropletSpringState(0);
  final _press = DropletSpringState(0);
  final _scale = DropletSpringState(1);
  final _pull = DropletPullState();
  late final _pullTracking = DropletPullTracking(
    _pull,
    box: () {
      if (!mounted) return null;
      final target = _hostKey.currentContext?.findRenderObject();
      return target is RenderBox ? target : null;
    },
    wake: _wake,
  );
  final _frame = ValueNotifier<int>(0);
  final _hostKey = GlobalKey();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _reduced = false;
  bool _focused = false;
  bool _hovered = false;
  bool _touched = false;
  int? _pointer;
  double _closing = 0;
  double _successTime = 2;
  double _nodTimer = 0;
  double _bend = 0;
  double _bendFrom = 0;
  double _shiftProgress = 0;
  Offset? _lightPoint;
  double _hoverAimMix = 0;
  Size _layout = Size.zero;
  bool _prevJoined = false;
  DropletActionPhase _previous = DropletActionPhase.idle;
  bool? _preparedFrost;
  Future<void>? _opticalPreparation;

  // Smooth 300ms tint color morph (e.g. Pay Now #171717 -> #30D158).
  Color? _currentTint;
  Color? _fromTint;
  Color? _toTint;
  double _tintElapsed = 1.0;

  // Automatic DropletScene subscription when widget.source is omitted.
  ValueListenable<DropletSceneFrame?>? _sceneFrames;

  bool get _joined {
    final phase = _controller.value.phase;
    return phase == DropletActionPhase.running ||
        phase == DropletActionPhase.completed;
  }

  // The droplet melts in while held, as GlassLayer's `apart` does (`!pressed`);
  // reduced motion switches only with the action state, never on a press.
  double get _target => _joined || (!_reduced && _pointer != null) ? 0 : 1;
  bool get _enabled => widget.onPressed != null && _controller.canStart;
  bool get _greeting => !_reduced && _successTime < _swellHold;
  double get _aimGoal =>
      !_reduced &&
          ((_hovered && _enabled) || _pointer != null) &&
          _lightPoint != null
      ? 1.0
      : 0.0;
  double get _pressCap =>
      _layout.width > 0 ? math.min(.08, 12 / math.max(_layout.width, 1)) : .08;
  double get _hoverCap =>
      _layout.width > 0 ? math.min(.04, 12 / math.max(_layout.width, 1)) : .04;
  double _scaleGoal(bool hov, bool down) => down
      ? 1 + _pressCap
      : hov
      ? 1 + _hoverCap
      : 1.0;

  // Host-scale and bend scales of glass-layer.tsx:835–890. Both are exact
  // spring/rate formulas so content and icon stretch with the glass.
  double get _bendX {
    if (_bend == 0 || _layout.width <= 0) return 1;
    final by = _bend * _bendAmount * 2 * _hoverGrow;
    return 1 + by * (_hoverX.x - _bendFrom) * (_layout.height / _layout.width);
  }

  double get _bendY {
    if (_bend == 0) return 1;
    final by = _bend * _bendAmount * 2 * _hoverGrow;
    return 1 + by * (_hoverY.x - _bendFrom);
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _attachController();
  }

  void _detachController() {
    _controller.removeListener(_changed);
    _controller.detachAction(this);
    if (_ownsController) _controller.dispose();
  }

  void _attachController() {
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? DropletActionController();
    _controller.attachAction(this);
    _controller.configureReset(widget.resetAfter);
    _controller.addListener(_changed);
    _previous = _controller.value.phase;
    _prevJoined = _joined;
  }

  void _listenScene(ValueListenable<DropletSceneFrame?>? next) {
    if (identical(_sceneFrames, next)) return;
    _sceneFrames?.removeListener(_onSceneChanged);
    _sceneFrames = next;
    _sceneFrames?.addListener(_onSceneChanged);
  }

  void _onSceneChanged() {
    if (mounted) _frame.value++;
  }

  void _syncMotion() {
    _reduced =
        dropletSystemReducedMotion(context) ||
        !(widget.motion ?? DropletTheme.of(context).motion).enabled;
    _wake();
  }

  void _syncTint(Color nextTint) {
    if (_toTint == null) {
      _currentTint = _fromTint = _toTint = nextTint;
      _tintElapsed = 1.0;
      return;
    }
    if (_toTint == nextTint) return;
    if (_reduced) {
      _currentTint = _fromTint = _toTint = nextTint;
      _tintElapsed = 1.0;
      return;
    }
    _fromTint = _currentTint ?? _toTint;
    _toTint = nextTint;
    _tintElapsed = 0.0;
    _wake();
  }

  /// Resolves the active material tint and synchronizes the morph outside
  /// [build]. A theme change surfaces here via [didChangeDependencies], and a
  /// material override via [didUpdateWidget], so the ticker-driving tint state
  /// is never mutated during a build.
  void _syncThemeTint() {
    final theme = DropletTheme.of(context);
    final baseMaterial =
        widget.material ?? theme.buttonMaterial ?? theme.material;
    _syncTint(baseMaterial.tint);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listenScene(
      widget.source == null ? DropletSceneFrame.maybeOf(context) : null,
    );
    _syncMotion();
    _syncThemeTint();
  }

  @override
  void didUpdateWidget(DropletActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detachController();
      _attachController();
    } else {
      _controller.configureReset(widget.resetAfter);
    }
    if (oldWidget.resetKey != widget.resetKey) _controller.reset();
    _listenScene(
      widget.source == null ? DropletSceneFrame.maybeOf(context) : null,
    );
    if (!_enabled) {
      _pointer = null;
      _pullTracking.release();
    }
    _syncMotion();
    _syncThemeTint();
  }

  void _updateAim(Offset globalPosition) {
    final ro = _hostKey.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.attached && ro.hasSize) {
      final next =
          ro.globalToLocal(globalPosition) - ro.size.center(Offset.zero);
      if (next != _lightPoint) {
        _lightPoint = next;
        _wake();
      }
    }
  }

  void _triggerNod() {
    if (_reduced) return;
    if (_hovered && _enabled) {
      // PULSE_KICK, applied by glass-layer.tsx:747–749: a hovered glass is
      // pushed (growX.v += 24, growY.v += 20), not given a short nod.
      _hoverX.velocity += _pulseKick.dx;
      _hoverY.velocity += _pulseKick.dy;
    } else {
      _nodTimer = .16; // PULSE
    }
  }

  void _changed() {
    final phase = _controller.value.phase;
    if (phase == DropletActionPhase.completed && _previous != phase) {
      _successTime = _reduced ? 2 : 0;
      // A pulse plays on success: while hovered, the same kick as the nod.
      if (!_reduced && _hovered && _enabled) {
        _hoverX.velocity += _pulseKick.dx;
        _hoverY.velocity += _pulseKick.dy;
      }
    } else if (phase != DropletActionPhase.completed) {
      _successTime = 2;
    }
    _previous = phase;
    _pointer = null;
    _pullTracking.release();
    final joined = _joined;
    if (joined != _prevJoined) {
      _prevJoined = joined;
      _triggerNod();
    }
    setState(() {});
    _wake();
  }

  bool get _needsTick {
    if (_reduced) return false;
    final greeting = _greeting;
    final hov = (_hovered && _enabled) || greeting || _nodTimer > 0;
    final down = _pointer != null || greeting;
    final hoverGoal = hov ? 1.0 : 0.0;
    final pressGoal = down ? 1.0 : 0.0;
    final apartTarget = _target;
    final scaleGoal = _scaleGoal(hov, down);
    return _apart.x != apartTarget ||
        _apart.velocity != 0 ||
        _closing != 1 - apartTarget ||
        _hoverX.x != hoverGoal ||
        _hoverX.velocity != 0 ||
        _hoverY.x != hoverGoal ||
        _hoverY.velocity != 0 ||
        _press.x != pressGoal ||
        _press.velocity != 0 ||
        _scale.x != scaleGoal ||
        _scale.velocity != 0 ||
        _bend != 0 ||
        _bendFrom != hoverGoal ||
        _shiftProgress != (_joined ? 1.0 : 0.0) ||
        _hoverAimMix != _aimGoal ||
        _nodTimer > 0 ||
        _tintElapsed < 1.0 ||
        _pull.held ||
        _pull.x.x != 0 ||
        _pull.x.velocity != 0 ||
        _pull.y.x != 0 ||
        _pull.y.velocity != 0;
  }

  void _wake() {
    if (_reduced) {
      _ticker.stop();
      final apartTarget = _joined ? 0.0 : 1.0;
      _apart.snap(apartTarget);
      _hoverX.snap(0);
      _hoverY.snap(0);
      _press.snap(0);
      _scale.snap(1);
      _pull.reset();
      _pointer = null;
      _closing = 1 - apartTarget;
      _nodTimer = 0;
      _successTime = 2;
      _bend = 0;
      _bendFrom = 0;
      _shiftProgress = _joined ? 1.0 : 0.0;
      _hoverAimMix = 0;
      _tintElapsed = 1.0;
      _currentTint = _toTint;
      _frame.value++;
    } else if (!_ticker.isActive && _needsTick) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    // Pinned engine.ts:2801 caps the simulation step at 1/30 s.
    final dt = math.min(1 / 30, (elapsed - _last).inMicroseconds / 1000000);
    _last = elapsed;
    if (_nodTimer > 0) {
      _nodTimer = math.max(0.0, _nodTimer - dt);
    }
    final greeting = _greeting;
    final hov = (_hovered && _enabled) || greeting || _nodTimer > 0;
    final down = _pointer != null || greeting;
    final hoverGoal = hov ? 1.0 : 0.0;
    final pressGoal = down ? 1.0 : 0.0;
    final apartTarget = _joined || _pointer != null ? 0.0 : 1.0;
    final movingApart = _apart.step(
      apartTarget,
      apartTarget == 0 ? _in : _out,
      dt,
      absoluteVelocityThreshold: true,
    );
    final movingHx = _hoverX.step(hoverGoal, _hoverXSpec, dt);
    final movingHy = _hoverY.step(hoverGoal, _hoverYSpec, dt);
    final movingPress = _press.step(pressGoal, _pressSpec, dt);
    final movingScale = _scale.step(_scaleGoal(hov, down), _pressSpec, dt);
    final movingPull = _pull.step(dt);
    _closing = (_closing + (apartTarget == 0 ? 1 : -1) * dt * 12).clamp(
      0.0,
      1.0,
    );
    _successTime = math.min(2.0, _successTime + dt);
    // PULSE_BEND: in at 30/s, out at 5/s; bendFrom evens at 4/s and backs at 12/s.
    final bendTarget = greeting ? 1.0 : 0.0;
    _bend =
        (_bend + (bendTarget - _bend) * math.min(1, dt * (greeting ? 30 : 5)))
            .clamp(0.0, 1.0);
    if (!greeting && _bend < .004) _bend = 0;
    final bendFromGoal = hov ? 1.0 : 0.0;
    _bendFrom =
        (_bendFrom +
                (bendFromGoal - _bendFrom) *
                    math.min(1, dt * (bendFromGoal > _bendFrom ? 4 : 12)))
            .clamp(0.0, 1.0);
    if (_bend == 0) _bendFrom = bendFromGoal;
    // The icon translates in 300 ms with the quick ease when the state joins/splits.
    final shiftTarget = _joined ? 1.0 : 0.0;
    if (_shiftProgress != shiftTarget) {
      _shiftProgress = shiftTarget > _shiftProgress
          ? math.min(shiftTarget, _shiftProgress + dt / .30)
          : math.max(shiftTarget, _shiftProgress - dt / .30);
    }
    // Cursor-aimed rim light follows the pointer at the engine's 6/s.
    final aimGoal = _aimGoal;
    if ((aimGoal - _hoverAimMix).abs() <= .002) {
      _hoverAimMix = aimGoal;
    } else {
      _hoverAimMix += (aimGoal - _hoverAimMix) * math.min(1.0, dt * 6.0);
    }
    if (_tintElapsed < 1.0 && _fromTint != null && _toTint != null) {
      _tintElapsed = math.min(1.0, _tintElapsed + dt / 0.30);
      final eased = Curves.easeOutCubic.transform(_tintElapsed);
      _currentTint = Color.lerp(_fromTint, _toTint, eased);
    }
    final moving =
        movingApart ||
        movingHx ||
        movingHy ||
        movingPress ||
        movingScale ||
        movingPull;
    if (!moving && !_needsTick) _ticker.stop();
    _frame.value++;
  }

  void _activate() {
    if (!_enabled) return;
    _touched = true;
    final onPressed = widget.onPressed!;
    final sweep = widget.sweep;
    final onStarted = widget.onStarted;
    final onCompleted = widget.onCompleted;
    final onError = widget.onError;
    if (sweep != null) {
      final host = DropletPageOpticsHost.maybeOf(context, root: sweep.root);
      if (host != null) {
        unawaited(
          _controller.run(
            operation: () async {
              await host.sweepFrom(
                context,
                from: sweep.from,
                palette: sweep.palette,
                work: onPressed,
                change: () => sweep.onChange?.call(),
                keepOrigin: sweep.keepOrigin,
                keepRadius: 24,
              );
            },
            onStarted: onStarted,
            onCompleted: onCompleted,
            onError: onError,
          ),
        );
        return;
      }
      // No host mounted: run work followed by sweep.onChange directly.
      unawaited(
        _controller.run(
          operation: () async {
            await onPressed();
            await sweep.onChange?.call();
          },
          onStarted: onStarted,
          onCompleted: onCompleted,
          onError: onError,
        ),
      );
      return;
    }
    unawaited(
      _controller.run(
        operation: onPressed,
        onStarted: onStarted,
        onCompleted: onCompleted,
        onError: onError,
      ),
    );
  }

  DropletImageSource? _resolveSceneSource(Size outputSize) {
    final frame = _sceneFrames?.value;
    if (frame == null) return null;
    final ro = _hostKey.currentContext?.findRenderObject();
    if (ro is! RenderBox ||
        !ro.attached ||
        !ro.hasSize ||
        !frame.boundary.attached ||
        !frame.boundary.hasSize ||
        frame.boundary.size != frame.logicalSize ||
        frame.boundary.owner != ro.owner) {
      return null;
    }
    final topLeft = frame.boundary.globalToLocal(ro.localToGlobal(Offset.zero));
    final dx = (outputSize.width - ro.size.width) / 2;
    final dy = (outputSize.height - ro.size.height) / 2;
    final rect = Rect.fromLTWH(
      topLeft.dx - dx,
      topLeft.dy - dy,
      outputSize.width,
      outputSize.height,
    );
    final sx = frame.image.width / frame.logicalSize.width;
    final sy = frame.image.height / frame.logicalSize.height;
    final px = Rect.fromLTRB(
      (rect.left * sx).clamp(0.0, frame.image.width - 1.0),
      (rect.top * sy).clamp(0.0, frame.image.height - 1.0),
      (rect.right * sx).clamp(1.0, frame.image.width.toDouble()),
      (rect.bottom * sy).clamp(1.0, frame.image.height.toDouble()),
    );
    if (px.width < 1 || px.height < 1) return null;
    return DropletImageSource(frame.image, rect: px);
  }

  @override
  void dispose() {
    _pullTracking.dispose();
    _sceneFrames?.removeListener(_onSceneChanged);
    _detachController();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final baseMaterial =
        widget.material ?? theme.buttonMaterial ?? theme.material;
    final state = _controller.value;
    final phase = state.phase;
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final isTinted = !baseMaterial.isSolid && baseMaterial.tint.a > 0.7;
    final neutral = widget.source == null && _sceneFrames == null && isTinted
        ? (dark ? _darkSource : _lightSource)
        : null;

    final defaultLabel = switch (phase) {
      DropletActionPhase.idle => widget.child,
      DropletActionPhase.running => const Text('Working…'),
      DropletActionPhase.completed => const Text('Done'),
      DropletActionPhase.failed => const Text('Try again'),
    };
    final label =
        widget.contentBuilder?.call(context, state, defaultLabel) ??
        defaultLabel;
    final baseMotion = widget.motion ?? theme.motion;
    final quickMotion = DropletMotion(
      press: baseMotion.press,
      hoverX: baseMotion.hoverX,
      hoverY: baseMotion.hoverY,
      enabled: baseMotion.enabled,
      tempo: DropletTempo.quick,
    );
    final status = switch (phase) {
      DropletActionPhase.idle => null,
      DropletActionPhase.running => 'In progress',
      DropletActionPhase.completed => 'Succeeded',
      DropletActionPhase.failed => 'Failed, retry available',
    };
    final defaults = const DropletButtonStyle(
      shape: WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: WidgetStatePropertyAll(Size(120, 48)),
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      alignment: AlignmentDirectional.centerStart,
    );
    final style = (widget.style ?? const DropletButtonStyle())
        .merge(theme.buttonStyle)
        .merge(defaults)
        .copyWith(
          backgroundColor: const WidgetStatePropertyAll(Color(0x00000000)),
          overlayColor: const WidgetStatePropertyAll(Color(0x00000000)),
        );
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final explicitSource = widget.source;
    final optics = baseMaterial.optics;
    final opticsEligible =
        !baseMaterial.isSolid &&
        optics.bendMode == DropletBendMode.edge &&
        optics.reflection == 0 &&
        optics.pressLight == null;
    final hasAnySource =
        (explicitSource != null && explicitSource.isValid) ||
        _sceneFrames?.value != null ||
        neutral != null;
    final canRefract = opticsEligible && hasAnySource;
    final colors = DropletPalette.of(context);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    if (canRefract && !highContrast) {
      final frost = baseMaterial.blurSigma > .01;
      if (_preparedFrost != frost) {
        _preparedFrost = frost;
        _opticalPreparation = DropletCohesionSurface.precache(baseMaterial);
      }
    }
    final states = <WidgetState>{
      if (!_enabled) WidgetState.disabled,
      if (_focused) WidgetState.focused,
    };
    final foreground =
        style.iconColor?.resolve(states) ??
        style.foregroundColor?.resolve(states) ??
        (_enabled ? colors.primary : colors.onSurface.withValues(alpha: .38));
    final iconSize = style.iconSize?.resolve(states);
    // The reference Action Button defaults to its lg glyphs (18px) on the
    // 48px host; an explicit style or ambient IconTheme still wins.
    final glyphSize = iconSize ?? 18.0;

    final fixedWidth = style.fixedSize?.resolve(states)?.width;
    final animateContraction = fixedWidth == null && !_reduced;

    final iconKey = switch (phase) {
      DropletActionPhase.idle || DropletActionPhase.failed => 'idle',
      DropletActionPhase.running => 'pending',
      DropletActionPhase.completed => 'success',
    };
    final phaseIcon = switch (phase) {
      DropletActionPhase.idle || DropletActionPhase.failed =>
        widget.icon ?? _ActionArrow(size: glyphSize, color: foreground),
      DropletActionPhase.running => _ActionSpinner(
        size: glyphSize,
        color: foreground,
        still: _reduced,
      ),
      DropletActionPhase.completed => AnimatedBuilder(
        animation: _frame,
        builder: (context, _) {
          // Upstream glass-draw: .12s delay, .42s cubic-bezier(.65,0,.35,1).
          final raw = ((_successTime - 0.12) / 0.42).clamp(0.0, 1.0);
          final drawn = const Cubic(0.65, 0.0, 0.35, 1.0).transform(raw);
          return SizedBox.square(
            dimension: glyphSize,
            child: CustomPaint(
              painter: _ActionCheckPainter(
                drawn,
                foreground,
                strokeWidth: glyphSize * 2.5 / 24,
              ),
            ),
          );
        },
      ),
    };
    final icon = _ActionIconSwap(
      swapKey: iconKey,
      animate: _touched,
      reduced: _reduced,
      child: KeyedSubtree(
        key: ValueKey('action-icon-$iconKey'),
        child: phaseIcon,
      ),
    );

    final labelVisual = label is Text
        ? DropletContentSwap(motion: quickMotion, child: label)
        : _ActionIconSwap(
            swapKey: phase,
            animate: _touched,
            reduced: _reduced,
            child: label,
          );

    // The glass and the icon share a single contour per layout and tick.
    // A new build (including a direction change) starts with no cached shape.
    _ActionGeometry? lastShape;
    Size? lastSize;
    int? lastTick;
    _ActionGeometry geometry(Size size) {
      _layout = size;
      if (lastShape != null && lastSize == size && lastTick == _frame.value) {
        return lastShape!;
      }
      lastSize = size;
      lastTick = _frame.value;
      return lastShape = _ActionGeometry.solve(
        size: size,
        press: _press.x.clamp(-0.12, 1.15),
        scale: _scale.x,
        hoverX: _hoverX.x,
        hoverY: _hoverY.x,
        apart: _apart.x,
        closing: _closing,
        stretch: _pull.stretch,
        rtl: rtl,
      );
    }

    final shiftCurve = _shiftProgress <= 0
        ? 0.0
        : _transitionCurve.transform(_shiftProgress.clamp(0.0, 1.0));

    final button = MouseRegion(
      onEnter: (event) {
        _updateAim(event.position);
        if (_hovered) return;
        _hovered = true;
        _wake();
      },
      onHover: (event) => _updateAim(event.position),
      onExit: (_) {
        if (!_hovered) return;
        _hovered = false;
        _wake();
      },
      child: Listener(
        onPointerDown: (event) {
          if (_enabled) _updateAim(event.position);
          if (!_enabled ||
              _reduced ||
              _pointer != null ||
              event.buttons & kPrimaryButton == 0) {
            return;
          }
          _pointer = event.pointer;
          _pullTracking.begin(event.position);
          _wake();
        },
        onPointerMove: (event) {
          if (_pointer != event.pointer) return;
          _updateAim(event.position);
          _pullTracking.move(event.position);
          _wake();
        },
        onPointerUp: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          _pullTracking.release();
          _wake();
        },
        onPointerCancel: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          _pullTracking.release();
          _wake();
        },
        child: KeyedSubtree(
          key: _hostKey,
          child: Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: LayoutBuilder(
                      builder: (context, constraints) => AnimatedBuilder(
                        animation: _frame,
                        builder: (context, _) {
                          final size = constraints.biggest;
                          if (size.isEmpty || !size.isFinite) {
                            return const SizedBox.shrink();
                          }
                          final shape = geometry(size);
                          final outSize = shape.geometry.opticalFrame.size;
                          final animatedMaterial =
                              _currentTint != null &&
                                  _currentTint != baseMaterial.tint
                              ? baseMaterial.copyWith(tint: _currentTint)
                              : baseMaterial;
                          final fallback = animatedMaterial.isSolid
                              ? animatedMaterial.tint
                              : Color.alphaBlend(
                                  animatedMaterial.tint,
                                  colors.surfaceContainerHigh,
                                );
                          final resolvedSource =
                              (explicitSource != null && explicitSource.isValid)
                              ? explicitSource
                              : _resolveSceneSource(outSize) ?? neutral;
                          final showShadows =
                              !animatedMaterial.isSolid && !highContrast;
                          final body = Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.none,
                            children: [
                              // The reference canvas pads the union and paints
                              // the shared exterior shadow around every shape.
                              if (showShadows)
                                for (
                                  var i = 0;
                                  i < shape.geometry.shapes.length;
                                  i++
                                )
                                  Positioned.fromRect(
                                    key: ValueKey(
                                      i == 0
                                          ? 'action-shadow-body'
                                          : 'action-shadow-drop',
                                    ),
                                    rect: shape.geometry.shapes[i].bounds,
                                    child: IgnorePointer(
                                      child: ExcludeSemantics(
                                        child: DropletButtonShadow(
                                          shape: i == 0
                                              ? const StadiumBorder()
                                              : RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        shape
                                                                .geometry
                                                                .shapes[i]
                                                                .bounds
                                                                .width /
                                                            2,
                                                      ),
                                                ),
                                          restSize: Size(
                                            shape
                                                .geometry
                                                .shapes[i]
                                                .bounds
                                                .width,
                                            size.height,
                                          ),
                                          bodySize: shape
                                              .geometry
                                              .shapes[i]
                                              .bounds
                                              .size,
                                          press: _press.x,
                                          enabled: true,
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                    ),
                                  ),
                              if (opticsEligible &&
                                  resolvedSource != null &&
                                  !highContrast)
                                FutureBuilder<void>(
                                  future: _opticalPreparation,
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState ==
                                            ConnectionState.done &&
                                        !snapshot.hasError) {
                                      return DropletCohesionSurface(
                                        outputSize: outSize,
                                        geometry: shape.geometry,
                                        source: resolvedSource,
                                        material: animatedMaterial,
                                        quality:
                                            widget.quality ?? theme.quality,
                                        cursorDirection: _lightPoint,
                                        cursorMix: _hoverAimMix,
                                      );
                                    }
                                    return CustomPaint(
                                      key: const ValueKey('action-contour'),
                                      painter: _ActionContourPainter(
                                        shape,
                                        fallback,
                                        colors.outline.withValues(alpha: .35),
                                      ),
                                    );
                                  },
                                )
                              else
                                CustomPaint(
                                  key: const ValueKey('action-contour'),
                                  painter: _ActionContourPainter(
                                    shape,
                                    fallback,
                                    highContrast
                                        ? colors.onSurface
                                        : colors.outline.withValues(alpha: .35),
                                  ),
                                ),
                              if (_focused)
                                CustomPaint(
                                  painter: _ActionContourPainter(
                                    shape,
                                    const Color(0x00000000),
                                    const Color(0xFF3291FF),
                                    strokeWidth: 2,
                                  ),
                                ),
                            ],
                          );
                          return Transform.translate(
                            offset: _pull.offset,
                            child: OverflowBox(
                              minWidth: outSize.width,
                              maxWidth: outSize.width,
                              minHeight: outSize.height,
                              maxHeight: outSize.height,
                              child: body,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              DropletActionTarget(
                style: style,
                focusNode: widget.focusNode,
                autofocus: widget.autofocus,
                onFocusChange: (value) => setState(() => _focused = value),
                onPressed: _enabled ? _activate : null,
                child: Semantics(
                  label: widget.semanticLabel,
                  value: status,
                  liveRegion: phase != DropletActionPhase.idle,
                  excludeSemantics: widget.semanticLabel != null,
                  child: AnimatedBuilder(
                    animation: _frame,
                    builder: (context, child) {
                      // Host scale (hover 1.04 / press 1.08, capped at 12px
                      // of width) and the success bend multiply as upstream's
                      // CSS `scale` on the host and `--glass-bend` on content.
                      final sx = _scale.x * _pull.stretch.dx;
                      final sy = _scale.x * _pull.stretch.dy;
                      return Transform.translate(
                        offset: _pull.offset,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(
                            sx * _bendX,
                            sy * _bendY,
                            1.0,
                          ),
                          child: child,
                        ),
                      );
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: 24,
                            ),
                            child: animateContraction
                                ? AnimatedSize(
                                    duration: const Duration(milliseconds: 300),
                                    curve: _transitionCurve,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: labelVisual,
                                  )
                                : labelVisual,
                          ),
                        ),
                        // Upstream glass-action-button.tsx: the spacer spring
                        // closes from apart (78) to merged (42) over 300 ms.
                        AnimatedContainer(
                          duration: animateContraction
                              ? const Duration(milliseconds: 300)
                              : Duration.zero,
                          curve: _transitionCurve,
                          width: fixedWidth != null ? 56 : (_joined ? 42 : 78),
                          height: 48,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // The icon is the host's trailing 48px slot, scaled with the
              // host and shifted inward 3px over 300ms once merged.
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: LayoutBuilder(
                      builder: (context, constraints) => AnimatedBuilder(
                        animation: _frame,
                        child: IconTheme.merge(
                          data: IconThemeData(
                            color: foreground,
                            size: iconSize,
                          ),
                          child: Center(child: icon),
                        ),
                        builder: (context, child) {
                          final size = constraints.biggest;
                          if (size.isEmpty || !size.isFinite) {
                            return const SizedBox.shrink();
                          }
                          geometry(size);
                          final sx = _scale.x * _pull.stretch.dx;
                          final sy = _scale.x * _pull.stretch.dy;
                          final center =
                              size.center(Offset.zero) +
                              Offset(
                                (rtl ? -1 : 1) *
                                        (size.width / 2 - size.height / 2) *
                                        sx +
                                    (rtl ? 1 : -1) *
                                        _mergedShift *
                                        shiftCurve *
                                        sx,
                                0,
                              ) +
                              _pull.offset;
                          final slot = size.height;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fromRect(
                                rect: Rect.fromCenter(
                                  center: center,
                                  width: slot,
                                  height: slot,
                                ),
                                child: Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.diagonal3Values(
                                    sx * _bendX,
                                    sy * _bendY,
                                    1.0,
                                  ),
                                  child: child,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final sweep = widget.sweep;
    return sweep != null &&
            sweep.keepOrigin &&
            sweep.from == PageWaveFrom.center
        ? DropletSweepOrigin(resetKey: widget.resetKey, child: button)
        : button;
  }
}

double _smoothStep(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Exact upstream Action Button contour (glass-layer.tsx:835–908): separate
/// body and droplet when apart, one smooth-min body while melted, with the
/// host scale and pull stretch carried in screen pixels.
final class _ActionGeometry {
  _ActionGeometry._(this.geometry, this.iconCenter);

  factory _ActionGeometry.solve({
    required Size size,
    required double press,
    required double scale,
    required double hoverX,
    required double hoverY,
    required double apart,
    required double closing,
    required Offset stretch,
    required bool rtl,
  }) {
    final w = size.width.isFinite && size.width > 0 ? size.width : 120.0;
    final h = size.height.isFinite && size.height > 0 ? size.height : 48.0;
    final pressCap = math.min(.08, 12 / math.max(w, 1.0));
    final p = press.isFinite ? press.clamp(-0.12, 1.15) : 0.0;
    final pScale = 1 + pressCap * p;
    final grow = h * .08;
    final sx = stretch.dx.isFinite && stretch.dx > 0 ? stretch.dx : 1.0;
    final sy = stretch.dy.isFinite && stretch.dy > 0 ? stretch.dy : 1.0;
    final hx = hoverX.isFinite ? hoverX : 0.0;
    final hy = hoverY.isFinite ? hoverY : 0.0;
    final c = closing.isFinite ? closing.clamp(0.0, 1.0) : 0.0;
    final s = scale.isFinite && scale > 0 ? scale : 1.0;
    final t = apart.isFinite ? apart.clamp(0.0, 1.06) : 0.0;
    final pull = h * 1.25 * t; // DROPLET_GAP = .25
    var halfW = ((w / 2 - pull / 2) * pScale + grow * hx) * sx;
    if (!halfW.isFinite) halfW = w / 2;
    var halfH = ((h / 2) * pScale + grow * hy) * sy;
    if (!halfH.isFinite) halfH = h / 2;
    // Spring overshoots or a very narrow host can close the gap past zero;
    // keep both primitives nonempty instead of handing invalid shapes to
    // the cohesion surface during a contraction frame.
    halfW = math.max(halfW, .25);
    halfH = math.max(halfH, .25);
    final bodyCenter = Offset(
      rtl ? (pull / 2) * pScale * sx : -(pull / 2) * pScale * sx,
      0,
    );
    final bodyW = math.max(1.0, halfW * 2);
    final bodyH = math.max(1.0, halfH * 2);
    final dropRadius = math.max(.25, halfH);
    final dropSlope =
        (hx - hy) * (1 - _smoothStep(0, .15, t)) +
        (hx * .5) * _smoothStep(0, .15, t);
    var dropX = ((w / 2 - h / 2) * pScale + grow * dropSlope) * sx;
    if (!dropX.isFinite) dropX = 0;
    final dropCenter = Offset(rtl ? -dropX : dropX, 0);
    final hasDrop = t > .001;
    final bridge =
        h *
        .34 *
        sy *
        _smoothStep(0, .15, t) *
        (1 - _smoothStep(.8, 1, t)) *
        math.max(s, .5);
    final dip =
        math.sqrt(halfH * halfH + math.pow((pull * pScale * sx) / 2, 2)) -
        halfH;
    var softness = math.max(
      0.0,
      bridge + (math.min(bridge, 4 * dip) - bridge) * c,
    );
    if (!softness.isFinite) softness = 0;

    // Center the fixed output canvas on the host centre. It must contain the
    // whole union plus antialiasing room; shadow padding is painted outside.
    final left = math.min(
      -w / 2,
      math.min(
        bodyCenter.dx - bodyW / 2,
        hasDrop ? dropCenter.dx - dropRadius : double.infinity,
      ),
    );
    final right = math.max(
      w / 2,
      math.max(
        bodyCenter.dx + bodyW / 2,
        hasDrop ? dropCenter.dx + dropRadius : double.negativeInfinity,
      ),
    );
    final halfHeight = math.max(
      h / 2,
      math.max(bodyH / 2, hasDrop ? dropRadius : 0.0),
    );
    const margin = 4.0;
    final halfFrameW = math.max(right, -left) + margin;
    final halfFrameH = halfHeight + margin;
    final frame = Size(halfFrameW * 2, halfFrameH * 2);
    final center = frame.center(Offset.zero);
    final shapes = <DropletCohesionShape>[
      DropletCohesionShape.roundedRect(
        Rect.fromCenter(
          center: center + bodyCenter,
          width: bodyW,
          height: bodyH,
        ),
        corners: BorderRadius.circular(math.min(bodyH, bodyW) / 2),
      ),
      if (hasDrop)
        DropletCohesionShape.circle(
          center: center + dropCenter,
          radius: dropRadius,
        ),
    ];
    return _ActionGeometry._(
      DropletCohesionGeometry(
        shapes: shapes,
        smoothness: hasDrop ? softness : 0,
        opticalFrame: Offset.zero & frame,
      ),
      center + dropCenter,
    );
  }

  final DropletCohesionGeometry geometry;
  final Offset iconCenter;

  /// Bounded non-optical fallback: traces the same smooth-min zero contour
  /// as DropletActionGeometry, in the current optical frame's coordinates.
  Path contour(Size size) {
    final shapes = geometry.shapes;
    final centerY = size.height / 2;
    final k = geometry.smoothness;
    double distance(double x, double y) {
      double capsule(Rect r) {
        final radius = r.height / 2;
        final dx = math.max(
          0.0,
          (x - r.center.dx).abs() - r.width / 2 + radius,
        );
        final dy = y - r.center.dy;
        return math.sqrt(dx * dx + dy * dy) - radius;
      }

      final a = capsule(shapes.first.bounds);
      if (shapes.length == 1) return a;
      final b = capsule(shapes.last.bounds);
      if (k <= 0) return math.min(a, b);
      final t = (.5 + .5 * (b - a) / k).clamp(0.0, 1.0);
      return b * (1 - t) + a * t - k * t * (1 - t);
    }

    final path = Path();
    if (k == 0) {
      for (final shape in shapes) {
        path.addRRect(shape.corners.toRRect(shape.bounds));
      }
      return path;
    }
    final bounds = geometry.bounds;
    final left = math.max(0.0, bounds.left);
    final right = math.min(size.width, bounds.right);
    final top = math.min(centerY, bounds.height / 2);
    final samples = <double>{
      left,
      right,
      for (var i = 1; i < 128; i++) left + (right - left) * i / 128,
      for (final s in shapes) ...[
        s.bounds.left,
        s.bounds.center.dx,
        s.bounds.right,
      ],
      (shapes.first.bounds.center.dx + shapes.last.bounds.center.dx) / 2,
    }.where((x) => x >= left && x <= right).toList()..sort();
    final upper = <Offset>[];
    void flush() {
      if (upper.length < 2) {
        upper.clear();
        return;
      }
      path.moveTo(upper.first.dx, upper.first.dy);
      for (final p in upper.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      for (final p in upper.reversed) {
        path.lineTo(p.dx, 2 * centerY - p.dy);
      }
      path.close();
      upper.clear();
    }

    double edge(double a, double b) {
      final insideA = distance(a, 0) <= 0;
      for (var i = 0; i < 12; i++) {
        final mid = (a + b) / 2;
        if ((distance(mid, 0) <= 0) == insideA) {
          a = mid;
        } else {
          b = mid;
        }
      }
      return (a + b) / 2;
    }

    var prior = left;
    var wasInside = false;
    for (final x in samples) {
      final inside = distance(x, 0) <= 0;
      if (inside != wasInside) {
        upper.add(Offset(edge(prior, x), centerY));
        if (!inside) flush();
      }
      if (inside) {
        var lo = 0.0, hi = top;
        for (var i = 0; i < 12; i++) {
          final mid = (lo + hi) / 2;
          if (distance(x, mid) <= 0) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        upper.add(Offset(x, centerY - (lo + hi) / 2));
      }
      prior = x;
      wasInside = inside;
    }
    flush();
    return path;
  }
}

class _ActionContourPainter extends CustomPainter {
  const _ActionContourPainter(
    this.shape,
    this.fill,
    this.stroke, {
    this.strokeWidth = 1,
  });
  final _ActionGeometry shape;
  final Color fill, stroke;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.contour(size);
    if (fill.a > 0) canvas.drawPath(path, Paint()..color = fill);
    if (stroke.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
    }
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_ActionContourPainter oldDelegate) =>
      shape.geometry != oldDelegate.shape.geometry ||
      fill != oldDelegate.fill ||
      stroke != oldDelegate.stroke ||
      strokeWidth != oldDelegate.strokeWidth;
}

class _ActionArrow extends StatelessWidget {
  const _ActionArrow({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _ActionArrowPainter(color)),
  );
}

class _ActionArrowPainter extends CustomPainter {
  const _ActionArrowPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 24;
    canvas.scale(unit, unit);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // glass-action-button.tsx Arrow: M4 12h14 / m11 5 7 7-7 7.
    canvas.drawLine(const Offset(4, 12), const Offset(18, 12), paint);
    canvas.drawPath(
      Path()
        ..moveTo(11, 5)
        ..lineTo(18, 12)
        ..lineTo(11, 19),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ActionArrowPainter oldDelegate) =>
      color != oldDelegate.color;
}

class _ActionSpinner extends StatefulWidget {
  const _ActionSpinner({
    required this.size,
    required this.color,
    required this.still,
  });
  final double size;
  final Color color;
  final bool still;

  @override
  State<_ActionSpinner> createState() => _ActionSpinnerState();
}

class _ActionSpinnerState extends State<_ActionSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_ActionSpinner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.still != widget.still) _sync();
  }

  void _sync() {
    if (widget.still || !TickerMode.valuesOf(context).enabled) {
      _turn.stop();
      _turn.value = 0;
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _turn,
    builder: (context, child) => Transform.rotate(
      angle: widget.still ? 0 : _turn.value * math.pi * 2,
      child: child,
    ),
    child: SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(painter: _ActionSpinnerPainter(widget.color)),
    ),
  );
}

class _ActionSpinnerPainter extends CustomPainter {
  const _ActionSpinnerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 24;
    canvas.scale(unit, unit);
    // glass-action-button.tsx Spinner: M21 12a9 9 0 1 1-6.22-8.56.
    final arc = Path()
      ..arcTo(
        Rect.fromCircle(center: const Offset(12, 12), radius: 9),
        0,
        math.pi * 2 - 72 * math.pi / 180,
        true,
      );
    canvas.drawPath(
      arc,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ActionSpinnerPainter oldDelegate) =>
      color != oldDelegate.color;
}

class _ActionCheckPainter extends CustomPainter {
  const _ActionCheckPainter(this.progress, this.color, {this.strokeWidth = 2});
  final double progress;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final path = Path()
      ..moveTo(size.width * .1875, size.height * .53125)
      ..lineTo(size.width * .4375, size.height * .78125)
      ..lineTo(size.width * .8125, size.height * .21875);
    final metric = path.computeMetrics().single;
    canvas.drawPath(
      metric.extractPath(0, metric.length * progress),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ActionCheckPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      color != oldDelegate.color ||
      strokeWidth != oldDelegate.strokeWidth;
}

/// GlassSwap's icon/label change: rises 4px out of a 3px blur over 250ms
/// with the quick ease, and fades over 150ms under reduced motion.
class _ActionIconSwap extends StatefulWidget {
  const _ActionIconSwap({
    required this.swapKey,
    required this.animate,
    required this.reduced,
    required this.child,
  });
  final Object swapKey;
  final bool animate, reduced;
  final Widget child;

  @override
  State<_ActionIconSwap> createState() => _ActionIconSwapState();
}

class _ActionIconSwapState extends State<_ActionIconSwap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    value: 1,
  );
  bool _reduced = false;

  @override
  void didUpdateWidget(_ActionIconSwap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _reduced = widget.reduced;
    if (oldWidget.swapKey != widget.swapKey && widget.animate) {
      _enter.duration = Duration(milliseconds: widget.reduced ? 150 : 250);
      _enter.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_enter.value >= 1) return widget.child;
    return AnimatedBuilder(
      animation: _enter,
      builder: (context, child) {
        final t = _enter.value;
        if (widget.reduced || _reduced) {
          final opacity = Curves.easeOut.transform(t.clamp(0.0, 1.0));
          return Opacity(opacity: opacity, child: child);
        }
        final phase = const Cubic(
          .23,
          1,
          .32,
          1,
        ).transform(t.clamp(0.0, 1.0)).clamp(0.0, 1.0);
        final sigma = 3 * (1 - phase);
        Widget painted = Opacity(opacity: phase, child: child);
        if (sigma > .01) {
          painted = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: painted,
          );
        }
        return Transform.translate(
          offset: Offset(0, 4 * (1 - phase)),
          child: painted,
        );
      },
      child: widget.child,
    );
  }
}
