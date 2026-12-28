import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';
import 'droplet_validation_motion.dart';

bool dropletInputReduced(BuildContext context) =>
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
    (MediaQuery.maybeAccessibleNavigationOf(context) ?? false) ||
    !DropletTheme.of(context).motion.enabled;

/// The native error slot retains its text and semantics even after the
/// decorative pill has faded. Independent native motion rests at an identical
/// appearance, adapts reading time and respects reduced motion.
class DropletInputErrorPill extends StatefulWidget {
  const DropletInputErrorPill(
    this.message, {
    super.key,
    this.rejections,
    this.style,
    this.maxLines,
    this.onDismissed,
  });

  final String message;
  final Listenable? rejections;
  final TextStyle? style;
  final int? maxLines;

  /// Runs after the exit finishes. A repeated rejection restarts the dwell.
  final VoidCallback? onDismissed;

  @override
  State<DropletInputErrorPill> createState() => _DropletInputErrorPillState();
}

class _DropletInputErrorPillState extends State<DropletInputErrorPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: ValidationMotion.arrivalDuration,
  );
  Timer? _hide;
  bool _leaving = false, _reduced = false;
  ValidationPose _from = ValidationMotion.arrivalStart;
  int _generation = 0;

  ValidationPose get _pose => _reduced
      ? (_leaving ? ValidationMotion.dismissEnd : ValidationMotion.rest)
      : ValidationMotion.between(
          _from,
          _leaving ? ValidationMotion.dismissEnd : ValidationMotion.rest,
          _clock.value,
        );

  @override
  void initState() {
    super.initState();
    widget.rejections?.addListener(_restart);
    _clock.forward();
    _scheduleHide();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = dropletInputReduced(context);
    if (reduced && !_reduced) {
      _clock.stop();
      _clock.value = 1;
      if (_leaving) {
        final generation = _generation;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _leaving && _generation == generation) {
            widget.onDismissed?.call();
          }
        });
      }
    }
    _reduced = reduced;
  }

  @override
  void didUpdateWidget(DropletInputErrorPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rejections != widget.rejections) {
      oldWidget.rejections?.removeListener(_restart);
      widget.rejections?.addListener(_restart);
    }
    if (oldWidget.message != widget.message) _restart();
  }

  void _scheduleHide() {
    _hide?.cancel();
    final delay =
        ValidationMotion.dwellDuration(widget.message.runes.length) +
        (_reduced ? Duration.zero : ValidationMotion.arrivalDuration);
    _hide = Timer(delay, _dismiss);
  }

  void _dismiss() {
    if (!mounted) return;
    final current = _pose;
    final generation = ++_generation;
    setState(() {
      _from = current;
      _leaving = true;
    });
    if (_reduced) {
      _clock.value = 1;
      widget.onDismissed?.call();
      return;
    }
    _clock.duration = ValidationMotion.dismissDuration;
    _clock.forward(from: 0).then((_) {
      if (mounted && _leaving && _generation == generation) {
        widget.onDismissed?.call();
      }
    });
  }

  void _restart() {
    if (!mounted) return;
    final current = _pose;
    _generation++;
    setState(() {
      _from = current.opacity == 0 ? ValidationMotion.arrivalStart : current;
      _leaving = false;
    });
    _clock.duration = ValidationMotion.arrivalDuration;
    if (_reduced) {
      _clock.value = 1;
    } else {
      _clock.forward(from: 0);
    }
    _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    widget.rejections?.removeListener(_restart);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    return Semantics(
      liveRegion: true,
      child: AnimatedBuilder(
        animation: _clock,
        child: Align(
          alignment: Alignment.center,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(100),
                  color: dark
                      ? const Color(0x29FF5C6C)
                      : const Color(0x1FCE2C3C),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  child: Text(
                    widget.message,
                    maxLines: widget.maxLines,
                    style: TextStyle(
                      color: dark
                          ? const Color(0xFFFFA3AC)
                          : const Color(0xFFA12D39),
                      fontSize: 14,
                      height: 20 / 14,
                      letterSpacing: .28,
                    ).merge(widget.style),
                  ),
                ),
              ),
            ),
          ),
        ),
        builder: (context, child) {
          final pose = _pose;
          return Opacity(
            opacity: pose.opacity.clamp(0.0, 1.0),
            alwaysIncludeSemantics: true,
            child: Transform.translate(
              offset: Offset(0, _reduced ? 0 : pose.dy),
              child: Transform.scale(
                scale: _reduced ? 1 : pose.scale,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}
