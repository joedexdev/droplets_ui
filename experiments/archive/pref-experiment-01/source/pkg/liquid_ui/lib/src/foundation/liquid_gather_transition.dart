import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';
import '../physics/liquid_accessible_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_gather_surface.dart';
import 'liquid_page_optics.dart';
import 'liquid_source.dart';

/// Explicit, caller-provided pixels and capture metadata for Gather.
///
/// The image region represents the complete logical viewport described by
/// [metadata]. Its pixel dimensions describe the backing image, not the
/// selected region. Supply a new capture identity when its content changes.
/// The caller guarantees freshness; this descriptor cannot inspect a page
/// or attest that the pixels match the live foreground.
@immutable
final class LiquidGatherTransitionSource {
  const LiquidGatherTransitionSource({
    required this.image,
    required this.metadata,
  });

  final LiquidImageSource image;
  final PageOpticalSource metadata;
}

/// A controlled, reversible optical Gather over one live foreground.
///
/// Animation progress selects a point on the pinned standalone Gather
/// timeline: 360ms lean followed by 220ms release and an overlapping
/// 1100ms ripple. Both endpoints show the unmodified child. The caller owns
/// the animation and can reverse or seek it without a second clock.
///
/// This is an explicit-source transition, not a route capture helper. A
/// null source, incompatible metadata/constraints, disabled motion, or
/// unavailable shader leaves the child unchanged. The child stays at one
/// element slot and remains interactive even while the passive overlay is
/// displayed. A route owner must manage focus, input and source freshness.
class LiquidGatherTransition extends StatefulWidget {
  const LiquidGatherTransition({
    super.key,
    required this.animation,
    required this.field,
    required this.source,
    required this.child,
    this.enabled = true,
    this.motion,
  });

  /// The upstream standalone Gather's complete reference duration.
  static const referenceDuration = Duration(milliseconds: 1460);

  final Animation<double> animation;
  final PageGatherField field;

  /// The caller keeps the supplied image alive until mounted/updated. The
  /// transition then retains a separate handle until replacement/removal.
  /// Pass null to remove the optical source without removing the child.
  final LiquidGatherTransitionSource? source;
  final Widget child;
  final bool enabled;
  final LiquidMotion? motion;

  /// Optional real shader asset preparation. A successful load is not
  /// hardware capability or rendered-pixel evidence. No live backdrop
  /// filter capability is required by this explicit sampler path.
  static Future<void> precache() => LiquidGatherSurface.precache();

  @override
  State<LiquidGatherTransition> createState() => _LiquidGatherTransitionState();
}

class _LiquidGatherTransitionState extends State<LiquidGatherTransition> {
  ui.Image? _retained;

  @override
  void initState() {
    super.initState();
    _replaceImage();
  }

  @override
  void didUpdateWidget(LiquidGatherTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.source?.image.image, widget.source?.image.image)) {
      _replaceImage();
    }
  }

  void _replaceImage() {
    final next = widget.source?.image.image.clone();
    final previous = _retained;
    _retained = next;
    if (previous != null) {
      // The preceding frame's GatherSurface may still be using its source.
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    _retained?.dispose();
    super.dispose();
  }

  LiquidImageSource? _compatibleSource() {
    final supplied = widget.source;
    final image = _retained;
    if (supplied == null || image == null) return null;
    final metadata = supplied.metadata;
    final field = widget.field;
    if (metadata.logicalWidth != field.viewportWidth ||
        metadata.logicalHeight != field.viewportHeight ||
        metadata.pixelWidth != image.width ||
        metadata.pixelHeight != image.height ||
        field.bounds == null) {
      return null;
    }
    final retained = LiquidImageSource(image, rect: supplied.image.rect);
    return retained.isValid ? retained : null;
  }

  PageGatherFrame? _frame(bool reduced) {
    if (!widget.enabled || reduced) return null;
    final progress = widget.animation.value;
    if (!progress.isFinite) {
      throw ArgumentError.value(progress, 'animation', 'Nonfinite progress');
    }
    if (progress <= 0 || progress >= 1) return null;
    return PageGatherFrame.at(
      Duration(
        microseconds:
            (progress * LiquidGatherTransition.referenceDuration.inMicroseconds)
                .round(),
      ),
      widget.field.reach,
    );
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final size = Size(field.viewportWidth, field.viewportHeight);
    final source = _compatibleSource();
    final motion = widget.motion ?? LiquidTheme.of(context).motion;
    final reduced =
        !motion.enabled ||
        liquidSystemReducedMotion(context);
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: ExcludeFocus(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (source == null || constraints.biggest != size) {
                        return const SizedBox.expand();
                      }
                      return AnimatedBuilder(
                        animation: widget.animation,
                        builder: (context, child) => LiquidGatherSurface(
                          field: field,
                          frame: _frame(reduced),
                          source: source,
                          motion: motion,
                          child: const SizedBox.expand(),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
