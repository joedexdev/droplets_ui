import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_async_action.dart';

/// An asynchronous action with a native button's focus, keyboard and semantics.
/// The idle optical body and droplet spring into a single body while pending or
/// successful. They are ordinary non-overlapping optical surfaces, not a
/// continuous SDF neck: the latter requires an explicit source and composition
/// boundary. Foreground widgets stay crisp.
///
/// Only a completed [onPressed] Future can produce success. A failure shows
/// [errorBuilder], [error] or "Try again" and permits retry. [onError] receives
/// the original error and stack once for a live, non-discarded request. Without
/// an error callback the failure is handled by the retry UI.
///
/// Success stays locked until [resetKey] changes or a positive [resetAfter]
/// elapses. A reset during a request discards its eventual result but keeps
/// the button pending until the Future settles. It never cancels the Future.
/// Removing or disabling the button likewise does not cancel user work.
/// The duplicate guard is per mounted instance, not a replacement for
/// application-side idempotency across routes or remounts.
class LiquidActionButton extends StatefulWidget {
  const LiquidActionButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.pending,
    this.success,
    this.error,
    this.errorBuilder,
    this.onError,
    this.resetKey,
    this.resetAfter,
    this.icon,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.material,
    this.motion,
  }) : assert(error == null || errorBuilder == null);

  final Future<void> Function()? onPressed;
  final Widget child;
  final Widget? pending, success, error, icon;
  final Widget Function(BuildContext, Object, StackTrace)? errorBuilder;
  final void Function(Object, StackTrace)? onError;
  final Object? resetKey;
  final Duration? resetAfter;

  /// Native button styling; background is always transparent so that the
  /// signature optical bodies are visible. The optical geometry stays pill
  /// shaped even if a custom style supplies a different native focus shape.
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;
  final LiquidMaterial? material;
  final LiquidMotion? motion;

  @override
  State<LiquidActionButton> createState() => _LiquidActionButtonState();
}

class _LiquidActionButtonState extends State<LiquidActionButton>
    with SingleTickerProviderStateMixin {
  final _action = LiquidAsyncAction();
  final _join = LiquidSpringState(0);
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _reduced = false;

  bool get _joined =>
      _action.phase == LiquidAsyncPhase.pending ||
      _action.phase == LiquidAsyncPhase.success;
  double get _target => _joined ? 1 : 0;
  bool get _enabled => widget.onPressed != null && _action.canStart;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _action.configureReset(widget.resetAfter);
    _action.addListener(_changed);
  }

  void _syncMotion() {
    _reduced =
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
        !(widget.motion ?? LiquidTheme.of(context).motion).enabled;
    _wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(LiquidActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _action.configureReset(widget.resetAfter);
    if (oldWidget.resetKey != widget.resetKey) _action.reset();
    _syncMotion();
  }

  void _changed() {
    setState(() {});
    _wake();
  }

  void _wake() {
    if (_reduced) {
      _ticker.stop();
      _join.snap(_target);
      _frame.value++;
    } else if (!_ticker.isActive &&
        (_join.x != _target || _join.velocity != 0)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    if (!_join.step(
      _target,
      LiquidSpringSpec.slide,
      dt,
      absoluteVelocityThreshold: true,
    )) {
      _ticker.stop();
    }
    _frame.value++;
  }

  void _activate() {
    if (_enabled) {
      unawaited(_action.run(widget.onPressed, widget.onError));
    }
  }

  @override
  void dispose() {
    _action.removeListener(_changed);
    _action.dispose();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = LiquidTheme.of(context);
    final material = widget.material ?? theme.buttonMaterial ?? theme.material;
    final phase = _action.phase;
    final label = switch (phase) {
      LiquidAsyncPhase.idle => widget.child,
      LiquidAsyncPhase.pending => widget.pending ?? const Text('Working…'),
      LiquidAsyncPhase.success => widget.success ?? const Text('Done'),
      LiquidAsyncPhase.error =>
        widget.errorBuilder?.call(
              context,
              _action.error!,
              _action.stackTrace!,
            ) ??
            widget.error ??
            const Text('Try again'),
    };
    final icon = switch (phase) {
      LiquidAsyncPhase.idle ||
      LiquidAsyncPhase.error => widget.icon ?? const Icon(Icons.arrow_forward),
      LiquidAsyncPhase.pending =>
        _reduced
            ? const Icon(Icons.hourglass_empty)
            : const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
      LiquidAsyncPhase.success => const Icon(Icons.check),
    };
    final status = switch (phase) {
      LiquidAsyncPhase.idle => null,
      LiquidAsyncPhase.pending => 'In progress',
      LiquidAsyncPhase.success => 'Succeeded',
      LiquidAsyncPhase.error => 'Failed, retry available',
    };
    final defaults = const ButtonStyle(
      shape: WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: WidgetStatePropertyAll(Size(120, 48)),
      padding: WidgetStatePropertyAll(EdgeInsets.zero),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final style = (widget.style ?? const ButtonStyle())
        .merge(theme.buttonStyle)
        .merge(defaults)
        .copyWith(
          backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        );
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(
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
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    final t = _join.x.clamp(0.0, 1.0);
                    final diameter = math.min(48.0, math.min(h, w * .4));
                    final drop = diameter * (1 - t);
                    final gap = math.min(8.0, w * .08) * (1 - t);
                    final bodyWidth = w - drop - gap;
                    final body = Rect.fromLTWH(
                      rtl ? drop + gap : 0,
                      0,
                      bodyWidth,
                      h,
                    );
                    return Stack(
                      children: [
                        if (body.width > 0 && body.height > 0)
                          Positioned.fromRect(
                            rect: body,
                            child: LiquidSurface(
                              key: const ValueKey('action-body'),
                              material: material,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        if (drop > .5)
                          Positioned.fromRect(
                            rect: Rect.fromLTWH(
                              rtl ? 0 : w - drop,
                              (h - drop) / 2,
                              drop,
                              drop,
                            ),
                            child: LiquidSurface(
                              key: const ValueKey('action-droplet'),
                              material: material,
                              child: const SizedBox.expand(),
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
        TextButton(
          style: style,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          onPressed: _enabled ? _activate : null,
          child: Semantics(
            label: widget.semanticLabel,
            value: status,
            liveRegion: phase != LiquidAsyncPhase.idle,
            excludeSemantics: widget.semanticLabel != null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      end: 8,
                    ),
                    child: label,
                  ),
                ),
                ExcludeSemantics(
                  child: SizedBox(
                    width: 56,
                    height: 48,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: SizedBox.square(
                        dimension: 48,
                        child: Center(child: icon),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
