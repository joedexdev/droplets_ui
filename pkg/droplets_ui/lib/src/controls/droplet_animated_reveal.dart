import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';

/// Reveals and hides [child] by animating its extent and opacity.
///
/// When [visible] becomes true the child grows from zero extent along [axis]
/// while fading in; when it becomes false the child collapses and fades out.
/// The default alignment is [AlignmentDirectional.topStart] for vertical
/// reveals and [AlignmentDirectional.centerStart] for horizontal reveals, so a
/// horizontal reveal expands from the reading direction's start edge and flips
/// correctly under RTL.
///
/// While fully hidden the child is removed from hit testing, focus and
/// semantics. With [maintainState] false the child is also unmounted once the
/// collapse finishes, discarding its state; with [maintainState] true the child
/// stays mounted and offstage, retaining its state with tickers muted.
///
/// Follows the implicit-animation shape: [duration], [curve] and [onEnd] are
/// honoured, a rapid toggle retargets the in-flight animation, a zero
/// [duration] snaps, and system reduced motion, the theme's motion policy and
/// [TickerMode] snap the child into its target state without animating.
class DropletAnimatedReveal extends StatefulWidget {
  const DropletAnimatedReveal({
    super.key,
    required this.visible,
    required this.child,
    this.maintainState = false,
    this.duration = const Duration(milliseconds: 280),
    this.curve = Curves.easeOutCubic,
    this.onEnd,
    this.axis = Axis.vertical,
    this.alignment,
  });

  /// Whether the child is revealed.
  final bool visible;

  /// The child to reveal or hide.
  final Widget child;

  /// Keep the child mounted and offstage while hidden, preserving its state.
  final bool maintainState;

  /// Total duration of a single reveal or hide.
  final Duration duration;

  /// Easing for the extent and opacity.
  final Curve curve;

  /// Called once each time a reveal or hide completes.
  final VoidCallback? onEnd;

  /// The axis along which the extent is animated.
  final Axis axis;

  /// Alignment of the child within the clipping region. Defaults to
  /// [AlignmentDirectional.topStart] for vertical and
  /// [AlignmentDirectional.centerStart] for horizontal.
  final AlignmentGeometry? alignment;

  @override
  State<DropletAnimatedReveal> createState() => _DropletAnimatedRevealState();
}

class _DropletAnimatedRevealState extends State<DropletAnimatedReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final CurvedAnimation _curved;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: widget.visible ? 1 : 0,
    )..addStatusListener(_onStatus);
    _curved = CurvedAnimation(parent: _controller, curve: widget.curve);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      widget.onEnd?.call();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        dropletReducedMotion(context) || !TickerMode.valuesOf(context).enabled;
    if (_reduced) {
      _controller.stop();
      _controller.value = widget.visible ? 1 : 0;
    }
  }

  @override
  void didUpdateWidget(DropletAnimatedReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.curve != widget.curve) _curved.curve = widget.curve;
    if (oldWidget.duration != widget.duration) {
      _controller.duration = widget.duration;
    }
    if (oldWidget.visible == widget.visible) return;
    if (_reduced || widget.duration == Duration.zero) {
      _controller.value = widget.visible ? 1 : 0;
      return;
    }
    if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curved,
    builder: (context, child) {
      final value = _curved.value.clamp(0.0, 1.0);
      final hidden = _controller.isDismissed && !widget.visible;
      if (hidden && !widget.maintainState) return const SizedBox.shrink();
      // Keep the same element ancestry through both endpoints. Switching
      // between Offstage and Align would recreate the caller's State.
      final vertical = widget.axis == Axis.vertical;
      return Offstage(
        offstage: hidden,
        child: TickerMode(
          enabled: !hidden,
          child: ExcludeFocus(
            excluding: !widget.visible,
            child: ExcludeSemantics(
              excluding: !widget.visible,
              child: IgnorePointer(
                ignoring: !widget.visible,
                child: ClipRect(
                  child: Align(
                    alignment:
                        widget.alignment ??
                        (vertical
                            ? AlignmentDirectional.topStart
                            : AlignmentDirectional.centerStart),
                    widthFactor: vertical ? 1 : value,
                    heightFactor: vertical ? value : 1,
                    child: Opacity(opacity: value, child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
    child: widget.child,
  );
}
