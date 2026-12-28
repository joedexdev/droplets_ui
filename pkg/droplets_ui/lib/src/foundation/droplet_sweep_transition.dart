import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_page_optics.dart';
import 'droplet_sweep_surface.dart';
import 'droplet_sweep_textures.dart';

/// Physical edges, or a radial reveal from a caller-provided origin.
enum DropletSweepFrom { top, bottom, left, right, center }

/// A controlled sweep reveal for a widget or an incoming Navigator route.
///
/// The animation is caller-owned: 0 hides [child], 1 reveals it completely.
/// Reversal and retargeting follow the supplied animation without capturing
/// snapshots, recreating the child or installing global input handlers.
/// The caller/Navigator retains and paints any outgoing content underneath.
///
/// The ordinary constructor is a **non-distorting band fallback**, not the upstream optical wave:
/// it reveals live child pixels behind a gradient crest. It does not bend,
/// blur, capture or refract arbitrary outgoing or incoming page content,
/// perform the preparatory page gather, or manage an async work/change step.
/// Use [DropletAnimatedSweep.optical] for the explicit, prepared post-turn
/// optical wave. Both constructors preserve the same route input contract.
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
///     DropletAnimatedSweep(animation: animation, child: child),
/// ```
class DropletAnimatedSweep extends StatelessWidget {
  const DropletAnimatedSweep({
    super.key,
    required this.animation,
    required this.child,
    this.from = DropletSweepFrom.top,
    this.origin = Alignment.center,
    this.bandWidth = 80,
    this.colors = const [
      Color(0xFF4537C7),
      Color(0xFF356BFF),
      Color(0xFF22CDEB),
      Color(0xFFD9FFFF),
    ],
    this.motion,
  }) : _field = null,
       _textures = null;

  /// Explicit optical post-turn reveal using the real prepared Sweep textures.
  ///
  /// The caller must keep [textures] live until this transition is removed
  /// or replaced, including while progress is at either endpoint. The
  /// renderer clones its own active handles and releases them independently.
  /// A rewind after the old-page release creates a fresh passive renderer
  /// from the still-owned lease; it does not capture another image.
  ///
  /// Use tight constraints matching [field]'s complete logical viewport.
  /// The new snapshot must represent [child]'s composited opaque content;
  /// the optional old snapshot must represent the actual outgoing content.
  /// Freshness is the caller's responsibility. Without an old snapshot the
  /// caller must paint outgoing content underneath. A missing, disposed,
  /// mismatched or unavailable lease/program uses the ordinary band reveal.
  ///
  /// This maps normalized progress onto the actual PageWaveField duration
  /// (3.12s edge / 3.93s radial), without driving PageSweepController's
  /// separate monotonic asynchronous work/turn state machine.
  DropletAnimatedSweep.optical({
    super.key,
    required this.animation,
    required this.child,
    required PageWaveField field,
    required this._textures,
    this.bandWidth = 80,
    this.colors = const [
      Color(0xFF4537C7),
      Color(0xFF356BFF),
      Color(0xFF22CDEB),
      Color(0xFFD9FFFF),
    ],
    this.motion,
  }) : _field = field,
       from = switch (field.from) {
         PageWaveFrom.top => DropletSweepFrom.top,
         PageWaveFrom.bottom => DropletSweepFrom.bottom,
         PageWaveFrom.left => DropletSweepFrom.left,
         PageWaveFrom.right => DropletSweepFrom.right,
         PageWaveFrom.center => DropletSweepFrom.center,
       },
       origin = Alignment(
         2 * field.origin.x / field.width - 1,
         2 * field.origin.y / field.height - 1,
       );

  final PageWaveField? _field;
  final PageSweepTextures? _textures;

  /// Load both existing runtime programs, without capturing or preparing
  /// any source images. Program loading alone is not a hardware guarantee.
  static Future<void> precache() async {
    await PageSweepTextures.precache();
    await DropletSweepSurface.precache();
  }

  /// Reference wave-only duration, excluding work, Gather and page turn.
  static Duration opticalDuration(PageWaveField field) =>
      Duration(microseconds: (field.duration * 1000000).round());

  final Animation<double> animation;
  final Widget child;
  final DropletSweepFrom from;

  /// Radial origin in the transition's own bounds. Directional alignments
  /// resolve against ambient text direction.
  final AlignmentGeometry origin;

  /// Crest width in logical pixels, capped to twice the larger output extent.
  /// Zero disables the decorative band. For the optical constructor this
  /// controls only the non-distorting fallback, not the pinned wave width.
  final double bandWidth;

  /// Four colors ordered from the back of the wake to the front. The
  /// optical constructor requires opaque sRGB palette colors.
  final List<Color> colors;
  final DropletMotion? motion;

  @override
  Widget build(BuildContext context) {
    if (!bandWidth.isFinite || bandWidth < 0 || colors.length != 4) {
      throw ArgumentError(
        'Sweep requires a finite nonnegative band width and four colors.',
      );
    }
    if (_field != null &&
        colors.any((c) => c.a != 1 || c.colorSpace != ui.ColorSpace.sRGB)) {
      throw ArgumentError('Optical Sweep requires four opaque sRGB colors.');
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
    final reduce =
        !(motion ?? DropletTheme.of(context).motion).enabled ||
        dropletSystemReducedMotion(context);
    if (_field != null) {
      return _OpticalSweepHost(
        transition: this,
        center: center,
        reduced: reduce,
      );
    }
    return _animated(center, reduce);
  }

  Widget _animated(Alignment center, bool reduce, {bool opticalReady = false}) {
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
        final wave = _wave(progress, opticalReady && !reduce);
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
                    clipper: wave == null
                        ? _SweepClipper(geometry)
                        : _OpticalSweepClipper(wave.field, wave.front),
                    child: child,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: ClipRect(
                    child: wave != null
                        ? DropletSweepSurface(
                            // Surface releases the old page irreversibly
                            // once cleared. Recreate ONLY the passive overlay
                            // when seeking across that boundary, using the
                            // caller's still-live prepared texture lease.
                            key: ValueKey((
                              wave.textures,
                              wave.front.hasCleared,
                            )),
                            field: wave.field,
                            textures: wave.textures,
                            elapsed: wave.elapsed,
                            palette: List<Color>.unmodifiable(colors),
                            motion: motion,
                            child: const SizedBox.expand(),
                          )
                        : CustomPaint(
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

  ({
    PageWaveField field,
    PageSweepTextures textures,
    Duration elapsed,
    PageWaveFront front,
  })?
  _wave(double progress, bool ready) {
    final field = _field;
    final textures = _textures;
    if (!ready ||
        progress <= 0 ||
        progress >= 1 ||
        field == null ||
        textures == null ||
        !textures.matches(field)) {
      return null;
    }
    final elapsed = Duration(
      microseconds: (progress * opticalDuration(field).inMicroseconds).round(),
    );
    return (
      field: field,
      textures: textures,
      elapsed: elapsed,
      front: field.at(elapsed),
    );
  }
}

/// Load readiness is separate from the caller-owned animation. Never
/// replace the foreground element when readiness, size or source changes.
class _OpticalSweepHost extends StatefulWidget {
  const _OpticalSweepHost({
    required this.transition,
    required this.center,
    required this.reduced,
  });

  final DropletAnimatedSweep transition;
  final Alignment center;
  final bool reduced;

  @override
  State<_OpticalSweepHost> createState() => _OpticalSweepHostState();
}

class _OpticalSweepHostState extends State<_OpticalSweepHost> {
  Future<void>? _program;

  void _prepare() {
    final transition = widget.transition;
    if (!widget.reduced &&
        (transition._textures?.matches(transition._field!) ?? false)) {
      _program ??= DropletSweepSurface.precache();
    }
  }

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(_OpticalSweepHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(
      oldWidget.transition._textures,
      widget.transition._textures,
    )) {
      _program = null;
    }
    _prepare();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final field = widget.transition._field!;
      final exact =
          constraints.isTight &&
          constraints.biggest == Size(field.width, field.height);
      return FutureBuilder<void>(
        future: _program,
        builder: (context, snapshot) => widget.transition._animated(
          widget.center,
          widget.reduced,
          opticalReady:
              exact &&
              snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError,
        ),
      );
    },
  );
}

/// Complement of the exact old-page cut painted by DropletSweepSurface.
/// Keeps incoming content hidden even before the passive shader's first
/// paint; it also works over caller-owned outgoing content for new-only
/// textures. No additional source image or approximate geometry.
class _OpticalSweepClipper extends CustomClipper<Path> {
  const _OpticalSweepClipper(this.field, this.front);
  final PageWaveField field;
  final PageWaveFront front;

  @override
  Path getClip(Size size) => Path.combine(
    PathOperation.difference,
    Path()..addRect(Offset.zero & size),
    pageSweepOldClip(field, front),
  );

  @override
  bool shouldReclip(_OpticalSweepClipper oldClipper) =>
      field != oldClipper.field || front != oldClipper.front;
}

typedef _SweepLine = ({Offset front, Offset direction, Rect rect});

@immutable
class _SweepGeometry {
  const _SweepGeometry(this.from, this.origin, this.progress);

  final DropletSweepFrom from;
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
