import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';

/// Physical edges, or a radial reveal from a caller-provided origin.
enum LiquidSweepFrom { top, bottom, left, right, center }

/// A controlled sweep reveal for a widget or an incoming Navigator route.
///
/// The animation is caller-owned: 0 hides [child], 1 reveals it completely.
/// Reversal and retargeting follow the supplied animation without capturing
/// snapshots, recreating the child or installing global input handlers.
/// The caller/Navigator retains and paints any outgoing content underneath.
///
/// This is a **non-distorting band fallback**, not the upstream optical wave:
/// it reveals live child pixels behind a gradient crest. It does not bend,
/// blur, capture or refract arbitrary outgoing or incoming page content,
/// perform the preparatory page gather, or manage an async work/change step.
///
/// During a partial reveal the incoming child is excluded from hit testing,
/// focus and semantics. The band is always passive. A Navigator manages its
/// own barriers and outgoing route input; for a manual Stack the caller
/// controls outgoing content/input ownership. Reduced motion removes the
/// band and immediately shows the child at any nonzero progress.
///
/// For a route, use a normal PageRouteBuilder's transitionsBuilder:
/// ```dart
/// transitionsBuilder: (context, animation, secondaryAnimation, child) =>
///     LiquidSweepTransition(animation: animation, child: child),
/// ```
class LiquidSweepTransition extends StatelessWidget {
  const LiquidSweepTransition({
    super.key,
    required this.animation,
    required this.child,
    this.from = LiquidSweepFrom.top,
    this.origin = Alignment.center,
    this.bandWidth = 80,
    this.colors = const [
      Color(0xFF4537C7),
      Color(0xFF356BFF),
      Color(0xFF22CDEB),
      Color(0xFFD9FFFF),
    ],
    this.motion,
  });

  final Animation<double> animation;
  final Widget child;
  final LiquidSweepFrom from;

  /// Radial origin in the transition's own bounds. Directional alignments
  /// resolve against ambient text direction.
  final AlignmentGeometry origin;

  /// Crest width in logical pixels, capped to twice the larger output extent.
  /// Zero disables the decorative band.
  final double bandWidth;

  /// Four colors ordered from the back of the wake to the front.
  final List<Color> colors;
  final LiquidMotion? motion;

  @override
  Widget build(BuildContext context) {
    if (!bandWidth.isFinite || bandWidth < 0 || colors.length != 4) {
      throw ArgumentError(
        'Sweep requires a finite nonnegative band width and four colors.',
      );
    }
    final center = origin.resolve(Directionality.maybeOf(context));
    if (!center.x.isFinite ||
        !center.y.isFinite ||
        center.x.abs() > 1 ||
        center.y.abs() > 1) {
      throw ArgumentError.value(
        origin,
        'origin',
        'Expected an origin within the output.',
      );
    }
    final media = MediaQuery.maybeOf(context);
    final reduce =
        !(motion ?? LiquidTheme.of(context).motion).enabled ||
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final value = animation.value;
        if (!value.isFinite) throw ArgumentError.value(value, 'animation');
        final progress = reduce
            ? (value > 0 ? 1.0 : 0.0)
            : value.clamp(0.0, 1.0);
        final geometry = _SweepGeometry(from, center, progress);
        final revealed = progress == 1;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            IgnorePointer(
              ignoring: !revealed,
              child: ExcludeFocus(
                excluding: !revealed,
                child: ExcludeSemantics(
                  excluding: !revealed,
                  child: ClipPath(
                    clipper: _SweepClipper(geometry),
                    child: child,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: ClipRect(
                    child: CustomPaint(
                      painter: _SweepBand(
                        geometry,
                        reduce ? 0 : bandWidth,
                        List<Color>.unmodifiable(colors),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

typedef _SweepLine = ({Offset front, Offset direction, Rect rect});

@immutable
class _SweepGeometry {
  const _SweepGeometry(this.from, this.origin, this.progress);

  final LiquidSweepFrom from;
  final Alignment origin;
  final double progress;

  Offset center(Size size) => origin.alongSize(size);
  double radius(Size size) {
    final c = center(size);
    final x = math.max(c.dx, size.width - c.dx);
    final y = math.max(c.dy, size.height - c.dy);
    return Offset(x, y).distance * progress;
  }

  _SweepLine line(Size size) {
    final x = size.width * progress;
    final y = size.height * progress;
    return switch (from) {
      .top => (
        front: Offset(0, y),
        direction: const Offset(0, 1),
        rect: Rect.fromLTWH(0, 0, size.width, y),
      ),
      .bottom => (
        front: Offset(0, size.height - y),
        direction: const Offset(0, -1),
        rect: Rect.fromLTWH(0, size.height - y, size.width, y),
      ),
      .left => (
        front: Offset(x, 0),
        direction: const Offset(1, 0),
        rect: Rect.fromLTWH(0, 0, x, size.height),
      ),
      .right => (
        front: Offset(size.width - x, 0),
        direction: const Offset(-1, 0),
        rect: Rect.fromLTWH(size.width - x, 0, x, size.height),
      ),
      .center => throw StateError('A radial sweep has no line front.'),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is _SweepGeometry &&
      other.from == from &&
      other.origin == origin &&
      other.progress == progress;

  @override
  int get hashCode => Object.hash(from, origin, progress);
}

class _SweepClipper extends CustomClipper<Path> {
  const _SweepClipper(this.geometry);

  final _SweepGeometry geometry;

  @override
  Path getClip(Size size) {
    final path = Path();
    if (geometry.progress <= 0 || size.isEmpty) return path;
    if (geometry.progress >= 1) return path..addRect(Offset.zero & size);
    if (geometry.from == .center) {
      return path..addOval(
        Rect.fromCircle(
          center: geometry.center(size),
          radius: geometry.radius(size),
        ),
      );
    }
    return path..addRect(geometry.line(size).rect);
  }

  @override
  bool shouldReclip(_SweepClipper oldClipper) =>
      geometry != oldClipper.geometry;
}

class _SweepBand extends CustomPainter {
  const _SweepBand(this.geometry, this.width, this.colors);

  final _SweepGeometry geometry;
  final double width;
  final List<Color> colors;

  static const _stops = <double>[0, .18, .42, .66, .82, 1];

  @override
  void paint(Canvas canvas, Size size) {
    final p = geometry.progress;
    if (width == 0 || p <= 0 || p >= 1 || size.isEmpty) return;
    final extent = math.min(width, math.max(size.width, size.height) * 2);
    // Fade the decorative crest at either endpoint. No offscreen image or
    // per-pixel readback is needed; only one bounded gradient is painted.
    final alpha = math.min(1.0, math.min(p, 1 - p) * 10);
    final palette = [
      colors.first.withValues(alpha: 0),
      for (final color in colors) color.withValues(alpha: color.a * alpha),
      colors.last.withValues(alpha: 0),
    ];
    if (geometry.from == .center) {
      final radius = geometry.radius(size);
      final inner = math.max(0.0, radius - extent / 2);
      final outer = radius + extent / 2;
      final center = geometry.center(size);
      final shader = ui.Gradient.radial(center, outer, palette, [
        for (final stop in _stops) (inner + (outer - inner) * stop) / outer,
      ]);
      canvas.drawCircle(
        center,
        (inner + outer) / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = outer - inner
          ..shader = shader,
      );
    } else {
      final line = geometry.line(size);
      final a = line.front - line.direction * (extent / 2);
      final b = line.front + line.direction * (extent / 2);
      final horizontal = line.direction.dx != 0;
      final rect = horizontal
          ? Rect.fromLTRB(
              math.min(a.dx, b.dx),
              0,
              math.max(a.dx, b.dx),
              size.height,
            )
          : Rect.fromLTRB(
              0,
              math.min(a.dy, b.dy),
              size.width,
              math.max(a.dy, b.dy),
            );
      final clipped = rect.intersect(Offset.zero & size);
      if (!clipped.isEmpty) {
        canvas.drawRect(
          clipped,
          Paint()..shader = ui.Gradient.linear(a, b, palette, _stops),
        );
      }
    }
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_SweepBand oldDelegate) =>
      geometry != oldDelegate.geometry ||
      width != oldDelegate.width ||
      !listEquals(colors, oldDelegate.colors);
}
