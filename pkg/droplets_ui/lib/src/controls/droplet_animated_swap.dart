import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';

/// Which visual treatment an incoming child receives during a swap.
enum _SwapKind { text, icon, other }

/// Cross-fades and blurs one [child] into the next when the child changes.
///
/// The incoming child paints through a brief blur-and-fade that mirrors the
/// internal text/icon swap, while the outgoing child fades out beneath it.
/// The outgoing child is wrapped in [IgnorePointer] and [ExcludeSemantics] so
/// only the current child can be tapped or announced. Children are compared
/// with [Widget.canUpdate]: a same-keyed, same-typed rebuild does not animate,
/// while a keyed replacement does, and a rapid replacement retargets the
/// in-flight transition without leaving stale content behind.
///
/// Follows the implicit-animation shape: [duration], [curve] and [onEnd] are
/// honoured, and system reduced motion, the theme's motion policy and
/// [TickerMode] snap the new child into place without animating.
class DropletAnimatedSwap extends StatefulWidget {
  const DropletAnimatedSwap({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
    this.onEnd,
  });

  /// The current child. When this child is replaced by one with a different
  /// key or type, the change is animated.
  final Widget child;

  /// Total duration of a single swap.
  final Duration duration;

  /// Easing for the cross-fade and blur.
  final Curve curve;

  /// Called once each time a swap completes.
  final VoidCallback? onEnd;

  @override
  State<DropletAnimatedSwap> createState() => _DropletAnimatedSwapState();
}

class _DropletAnimatedSwapState extends State<DropletAnimatedSwap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curved;
  late final Animation<double> _outgoingOpacity;
  Widget? _outgoing;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1,
    )..addStatusListener(_onStatus);
    _curved = CurvedAnimation(parent: _controller, curve: widget.curve);
    _outgoingOpacity = Tween<double>(begin: 1, end: 0).animate(_curved);
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_outgoing != null) setState(() => _outgoing = null);
    widget.onEnd?.call();
  }

  void _snap() {
    _controller.stop();
    _controller.value = 1;
    if (_outgoing != null) setState(() => _outgoing = null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        dropletReducedMotion(context) || !TickerMode.valuesOf(context).enabled;
    if (_reduced && (_controller.isAnimating || _outgoing != null)) _snap();
  }

  @override
  void didUpdateWidget(DropletAnimatedSwap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.curve != widget.curve) _curved.curve = widget.curve;
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (Widget.canUpdate(oldWidget.child, widget.child)) return;
    if (_reduced || widget.duration == Duration.zero) {
      _snap();
      return;
    }
    _outgoing = oldWidget.child;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    _curved.dispose();
    super.dispose();
  }

  _SwapKind _kindOf(Widget child) {
    if (child is Text || child is RichText) return _SwapKind.text;
    if (child is Icon) return _SwapKind.icon;
    return _SwapKind.other;
  }

  @override
  Widget build(BuildContext context) {
    final kind = _kindOf(widget.child);
    final blur = switch (kind) {
      _SwapKind.text => 10.0,
      _SwapKind.icon => 3.0,
      _SwapKind.other => 6.0,
    };
    final shift = switch (kind) {
      _SwapKind.text => 0.0,
      _SwapKind.icon => 4.0,
      _SwapKind.other => 2.0,
    };
    return Stack(
      alignment: AlignmentDirectional.centerStart,
      children: [
        if (_outgoing != null)
          IgnorePointer(
            ignoring: true,
            child: ExcludeSemantics(
              child: FadeTransition(
                opacity: _outgoingOpacity,
                child: ExcludeFocus(child: _outgoing!),
              ),
            ),
          ),
        _SwapIn(
          animation: _curved,
          blur: blur,
          shift: shift,
          reduced: _reduced,
          child: widget.child,
        ),
      ],
    );
  }
}

/// Use composited layers so a nested RepaintBoundary participates in the
/// transition. A canvas saveLayer cannot contain separately painted children.
class _SwapIn extends StatelessWidget {
  const _SwapIn({
    required this.animation,
    required this.blur,
    required this.shift,
    required this.reduced,
    required this.child,
  });

  final Animation<double> animation;
  final double blur, shift;
  final bool reduced;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final opacity = reduced ? 1.0 : animation.value.clamp(0.0, 1.0);
      final sigma = blur * (1 - opacity);
      return Opacity(
        opacity: opacity,
        alwaysIncludeSemantics: true,
        child: Transform.translate(
          offset: Offset(0, shift * (1 - opacity)),
          child: ImageFiltered(
            enabled: sigma > .001,
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: child,
          ),
        ),
      );
    },
  );
}
