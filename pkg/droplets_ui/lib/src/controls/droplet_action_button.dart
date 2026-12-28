import 'droplet_glyph.dart';

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_merged_surface.dart';
import '../foundation/droplet_page_optics.dart';
import '../foundation/droplet_page_optics_host.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_sweep_origin.dart';
import '../physics/droplet_motion.dart';
import '../physics/droplet_pull.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_action_geometry.dart';
import 'droplet_progress_indicator.dart';
import 'droplet_async_action.dart';
import 'droplet_content_swap.dart';
import 'droplet_action_target.dart';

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

  final _apart = DropletSpringState(1);
  final _hoverX = DropletSpringState(0);
  final _hoverY = DropletSpringState(0);
  final _press = DropletSpringState(0);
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
  int? _pointer;
  double _closing = 0;
  double _successTime = 2;
  double _nodTimer = 0;
  double _prevTarget = 1;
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

  double get _target => _joined || _pointer != null ? 0 : 1;
  bool get _enabled => widget.onPressed != null && _controller.canStart;
  bool get _pulsing => !_reduced && _successTime < 1.14;
  double get _hoverGoal =>
      (_hovered && _enabled) || _pulsing || _nodTimer > 0 ? 1.0 : 0.0;
  double get _pressGoal => _pointer != null || _pulsing ? 1.0 : 0.0;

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

  void _triggerNod() {
    if (_reduced) return;
    if (_hovered) {
      // Upstream PULSE_KICK when already hovered during droplet merge/split.
      _hoverX.velocity += 24 * 0.08;
      _hoverY.velocity += 20 * 0.08;
    } else {
      _nodTimer = 0.16;
    }
  }

  void _changed() {
    final phase = _controller.value.phase;
    if (phase == DropletActionPhase.completed && _previous != phase) {
      _successTime = _reduced ? 2 : 0;
      if (!_reduced) {
        _hoverX.velocity += 1.6;
        _hoverY.velocity += 1.2;
      }
    } else if (phase != DropletActionPhase.completed) {
      _successTime = 2;
    }
    _previous = phase;
    _pointer = null;
    _pullTracking.release();
    final nextTarget = _target;
    if (nextTarget != _prevTarget) {
      _prevTarget = nextTarget;
      _triggerNod();
    }
    setState(() {});
    _wake();
  }

  bool get _needsTick =>
      _apart.x != _target ||
      _apart.velocity != 0 ||
      _closing != 1 - _target ||
      _hoverX.x != _hoverGoal ||
      _hoverX.velocity != 0 ||
      _hoverY.x != _hoverGoal ||
      _hoverY.velocity != 0 ||
      _press.x != _pressGoal ||
      _press.velocity != 0 ||
      _pull.held ||
      _pull.x.x != 0 ||
      _pull.x.velocity != 0 ||
      _pull.y.x != 0 ||
      _pull.y.velocity != 0 ||
      _nodTimer > 0 ||
      _tintElapsed < 1.0 ||
      _successTime < 1.48;

  void _wake() {
    if (_reduced) {
      _ticker.stop();
      _apart.snap(_target);
      _hoverX.snap(0);
      _hoverY.snap(0);
      _press.snap(0);
      _pull.reset();
      _closing = 1 - _target;
      _nodTimer = 0;
      _successTime = 2;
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
    final movingApart = _apart.step(
      _target,
      _target == 0 ? _in : _out,
      dt,
      absoluteVelocityThreshold: true,
    );
    final movingHx = _hoverX.step(_hoverGoal, _hoverXSpec, dt);
    final movingHy = _hoverY.step(_hoverGoal, _hoverYSpec, dt);
    final movingPress = _press.step(_pressGoal, _pressSpec, dt);
    final movingPull = _pull.step(dt);
    _closing = (_closing + (_target == 0 ? 1 : -1) * dt * 12).clamp(0.0, 1.0);
    _successTime = math.min(2.0, _successTime + dt);
    if (_tintElapsed < 1.0 && _fromTint != null && _toTint != null) {
      _tintElapsed = math.min(1.0, _tintElapsed + dt / 0.30);
      final eased = Curves.easeOutCubic.transform(_tintElapsed);
      _currentTint = Color.lerp(_fromTint, _toTint, eased);
    }
    if (!movingApart &&
        !movingHx &&
        !movingHy &&
        !movingPress &&
        !movingPull &&
        _nodTimer <= 0 &&
        _tintElapsed >= 1.0 &&
        _closing == 1 - _target &&
        _successTime >= 1.48) {
      _ticker.stop();
    }
    _frame.value++;
  }

  double get _swell {
    if (_successTime >= 1.48) return 0;
    final t = (_successTime / .25).clamp(0.0, 1.0);
    final rise = 1 - math.pow(1 - t, 3).toDouble();
    // Hold until the .54s check entrance and .6s dwell have elapsed.
    final leave = ((_successTime - 1.14) / .34).clamp(0.0, 1.0);
    return rise * (1 - leave * leave * (3 - 2 * leave));
  }

  void _activate() {
    if (!_enabled) return;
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
    final icon = switch (phase) {
      DropletActionPhase.idle || DropletActionPhase.failed => KeyedSubtree(
        key: const ValueKey('action-icon-idle'),
        child: widget.icon ?? const DropletSymbol(DropletGlyph.forward),
      ),
      DropletActionPhase.running => KeyedSubtree(
        key: const ValueKey('action-icon-pending'),
        child: _reduced
            ? const DropletSymbol(DropletGlyph.pending)
            : SizedBox.square(
                dimension: 18,
                child: Builder(
                  builder: (context) => DropletCircularProgressIndicator(
                    color: IconTheme.of(context).color,
                    strokeWidth: 2,
                  ),
                ),
              ),
      ),
      DropletActionPhase.completed => KeyedSubtree(
        key: const ValueKey('action-icon-success'),
        child: AnimatedBuilder(
          animation: _frame,
          builder: (context, _) {
            // Upstream glass-draw: 0.12s delay, 0.42s cubic-bezier(.65, 0, .35, 1)
            final raw = ((_successTime - 0.12) / 0.42).clamp(0.0, 1.0);
            final drawn = const Cubic(0.65, 0.0, 0.35, 1.0).transform(raw);
            return SizedBox.square(
              dimension: 20,
              child: CustomPaint(
                painter: _ActionCheckPainter(
                  drawn,
                  IconTheme.of(context).color ??
                      DropletPalette.of(context).onSurface,
                ),
              ),
            );
          },
        ),
      ),
    };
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

    final fixedWidth = style.fixedSize?.resolve(states)?.width;
    final animateContraction = fixedWidth == null && !_reduced;

    // The glass and the icon share a single contour per layout and tick.
    // A new build (including a direction change) starts with no cached shape.
    DropletActionGeometry? lastShape;
    Size? lastSize;
    int? lastTick;
    DropletActionGeometry geometry(Size size, double press) {
      if (lastShape != null && lastSize == size && lastTick == _frame.value) {
        return lastShape!;
      }
      final w = size.width, h = size.height;
      final grow = math.min(h * .08, 6.0) * 2;
      final scale = 1 + math.min(.08, 12 / math.max(w, 1.0)) * press;
      lastSize = size;
      lastTick = _frame.value;
      return lastShape = DropletActionGeometry(
        size: Size(
          math.max(w * .9, (w * scale + grow * _hoverX.x) * _pull.stretch.dx),
          math.max(h * .9, (h * scale + grow * _hoverY.x) * _pull.stretch.dy),
        ),
        apart: _apart.x,
        closing: _closing,
        rtl: rtl,
        swell: _swell,
      );
    }

    final button = MouseRegion(
      onEnter: (_) {
        if (_hovered) return;
        _hovered = true;
        _wake();
      },
      onExit: (_) {
        if (!_hovered) return;
        _hovered = false;
        _wake();
      },
      child: Listener(
        onPointerDown: (event) {
          if (!_enabled || _pointer != null) return;
          _pointer = event.pointer;
          final ro = _hostKey.currentContext?.findRenderObject();
          if (ro is RenderBox && ro.hasSize) {
            _pullTracking.begin(event.position);
          }
          final nextTarget = _target;
          if (nextTarget != _prevTarget) {
            _prevTarget = nextTarget;
            _triggerNod();
          }
          _wake();
        },
        onPointerMove: (event) {
          if (_pointer != event.pointer) return;
          final ro = _hostKey.currentContext?.findRenderObject();
          if (ro is RenderBox && ro.hasSize) {
            _pullTracking.move(event.position);
            _wake();
          }
        },
        onPointerUp: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          _pullTracking.release();
          final nextTarget = _target;
          if (nextTarget != _prevTarget) {
            _prevTarget = nextTarget;
            _triggerNod();
          }
          _wake();
        },
        onPointerCancel: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          _pullTracking.release();
          final nextTarget = _target;
          if (nextTarget != _prevTarget) {
            _prevTarget = nextTarget;
            _triggerNod();
          }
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
                          final press = _press.x.clamp(-0.12, 1.15);
                          final shape = geometry(size, press);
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
                          final pc = press.clamp(0.0, 1.0);
                          final shadow = animatedMaterial.isSolid
                              ? DropletMergedShadow.none
                              : DropletMergedShadow(
                                  opacity: 0.12 * (0.55 + 0.45 * pc),
                                  softness: 34 * (0.6 + 0.4 * pc),
                                  offset: 22 * (0.5 + 0.5 * pc),
                                );
                          final body = Stack(
                            fit: StackFit.expand,
                            children: [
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
                                        shadow: shadow,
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
                      final press = _press.x.clamp(-0.12, 1.15);
                      final scale = 1 + 0.04 * press + 0.025 * _swell;
                      final bendX = _pulsing
                          ? 1 + 0.04 * (_hoverX.x - 1).clamp(-0.6, 0.8)
                          : 1.0;
                      final bendY = _pulsing
                          ? 1 + 0.06 * (_hoverY.x - 1).clamp(-0.6, 0.8)
                          : 1.0;
                      return Transform.translate(
                        offset: _pull.offset,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(
                            scale * bendX * _pull.stretch.dx,
                            scale * bendY * _pull.stretch.dy,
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
                                    curve: const Cubic(0.2, 0.8, 0.2, 1.0),
                                    alignment: AlignmentDirectional.centerStart,
                                    child: DropletContentSwap(
                                      motion: quickMotion,
                                      child: label,
                                    ),
                                  )
                                : DropletContentSwap(
                                    motion: quickMotion,
                                    child: label,
                                  ),
                          ),
                        ),
                        // Upstream glass-action-button.tsx: contracts trailing
                        // spacer from apart (78) to merged (42) as droplet joins.
                        AnimatedContainer(
                          duration: animateContraction
                              ? const Duration(milliseconds: 300)
                              : Duration.zero,
                          curve: const Cubic(0.2, 0.8, 0.2, 1.0),
                          width: fixedWidth != null ? 56 : (_joined ? 42 : 78),
                          height: 48,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Place the real icon at the droplet's actual center with the
              // upstream 3px inward shift on joining and smooth icon swap.
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: LayoutBuilder(
                      builder: (context, constraints) => AnimatedBuilder(
                        animation: _frame,
                        child: IconTheme.merge(
                          data: IconThemeData(
                            color: foreground,
                            size: style.iconSize?.resolve(states),
                          ),
                          child: Center(
                            child: DropletContentSwap(
                              motion: quickMotion,
                              child: icon,
                            ),
                          ),
                        ),
                        builder: (context, child) {
                          final size = constraints.biggest;
                          if (size.isEmpty || !size.isFinite) {
                            return const SizedBox.shrink();
                          }
                          final press = _press.x.clamp(-0.12, 1.15);
                          final shape = geometry(size, press);
                          final outSize = shape.geometry.opticalFrame.size;
                          final dx = (outSize.width - size.width) / 2;
                          final dy = (outSize.height - size.height) / 2;
                          final center =
                              shape.iconCenter -
                              Offset(dx, dy) +
                              _pull.offset +
                              Offset(
                                (rtl ? 1 : -1) *
                                    3 *
                                    (1 - _apart.x.clamp(0.0, 1.0)),
                                0,
                              );
                          final diameter =
                              shape.geometry.shapes.first.bounds.height;
                          final iconScale = 1 + 0.04 * press + 0.025 * _swell;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fromRect(
                                rect: Rect.fromCenter(
                                  center: center,
                                  width: diameter,
                                  height: diameter,
                                ),
                                child: Transform.scale(
                                  scale: iconScale,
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

class _ActionContourPainter extends CustomPainter {
  const _ActionContourPainter(
    this.shape,
    this.fill,
    this.stroke, {
    this.strokeWidth = 1,
  });
  final DropletActionGeometry shape;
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

class _ActionCheckPainter extends CustomPainter {
  const _ActionCheckPainter(this.progress, this.color);
  final double progress;
  final Color color;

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
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ActionCheckPainter oldDelegate) =>
      progress != oldDelegate.progress || color != oldDelegate.color;
}
