import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';

/// Thick glass on a carousel's two ends, with the source numbers of
/// upstream `CAROUSEL.bend` (glass-carousel.tsx at 64e81488, MIT).
///
/// A slide passing under an end is pushed towards the middle more along its
/// middle line than at its top and bottom, its height swells, and its colours
/// split as through a lens rim. Values are shares of a slide's length; [depth]
/// is in [reach]es, where the bend falls to exactly nothing. The glass never
/// extends past the slide in the middle: a window with less room gets a
/// shallower glass of the same shape.
@immutable
class DropletCarouselBend {
  const DropletCarouselBend({
    this.push = 2,
    this.reach = 2,
    this.swell = 0.095,
    this.swellReach = 0.89,
    this.bow = 0.31,
    this.depth = 3.15,
    this.split = 1.255,
    this.meet = 0.4,
  }) : assert(reach > 0),
       assert(depth > 0),
       assert(meet > 0 && meet < 1);

  /// The kit's tuned glass, identical to `CAROUSEL.bend`.
  static const DropletCarouselBend standard = DropletCarouselBend();

  final double push;
  final double reach;
  final double swell;
  final double swellReach;
  final double bow;
  final double depth;
  final double split;

  /// Share of the glass depth over which it fades into the slides themselves.
  final double meet;

  @override
  bool operator ==(Object other) =>
      other is DropletCarouselBend &&
      other.push == push &&
      other.reach == reach &&
      other.swell == swell &&
      other.swellReach == swellReach &&
      other.bow == bow &&
      other.depth == depth &&
      other.split == split &&
      other.meet == meet;

  @override
  int get hashCode =>
      Object.hash(push, reach, swell, swellReach, bow, depth, split, meet);
}

/// Source falloff used by `CAROUSEL.bend`: zero at [depth], one at an edge.
double carouselEdgeFall(double distance, double reach, double depth) {
  if (reach <= 0) return 0;
  final e = math.exp(-depth / reach);
  final value = (math.exp(-distance / reach) - e) / (1 - e);
  return value < 0 ? 0 : value;
}

/// Source push at one point of an end, before scaling by slide length and the
/// bent/full ratio. [along] and [across] are local coordinates; [windowAlong]
/// and [windowAcross] are the viewport extents in that orientation.
double carouselEdgePush({
  required double along,
  required double across,
  required double windowAlong,
  required double windowAcross,
  required DropletCarouselBend bend,
  required double amplitude,
  required double reachScale,
  required double depth,
}) {
  final mid = windowAcross * 0.5;
  final yn = ((across - mid) / (mid * 1.3)).clamp(-1.0, 1.0);
  return amplitude *
      (1 + bend.bow * (1 - yn * yn)) *
      (carouselEdgeFall(along, reachScale, depth) -
          carouselEdgeFall(windowAlong - along, reachScale, depth));
}

/// Derived glass geometry for one viewport, mirroring the source `paint`.
@immutable
class DropletCarouselEdgeGeometry {
  const DropletCarouselEdgeGeometry({
    required this.along,
    required this.across,
    required this.slideLength,
    required this.full,
    required this.thick,
    required this.glass,
    required this.bent,
    required this.meet,
    required this.push,
    required this.reach,
    required this.swell,
    required this.swellReach,
    required this.bow,
    required this.split,
    required this.depth,
  });

  factory DropletCarouselEdgeGeometry.resolve({
    required Size size,
    required Axis axis,
    required double viewportFraction,
    required DropletCarouselBend bend,
    double slideGap = 0,
  }) {
    final horizontal = axis == Axis.horizontal;
    final along = horizontal ? size.width : size.height;
    final across = horizontal ? size.height : size.width;
    final pageExtent = along * viewportFraction;
    final length = math.max(0.0, pageExtent - slideGap);
    if (!along.isFinite ||
        !across.isFinite ||
        along <= 0 ||
        across <= 0 ||
        length <= 0) {
      return DropletCarouselEdgeGeometry(
        along: math.max(0.0, along),
        across: math.max(0.0, across),
        slideLength: length,
        full: 1,
        thick: 0,
        glass: 0,
        bent: 0,
        meet: 0,
        push: 0,
        reach: 1,
        swell: 0,
        swellReach: 1,
        bow: 0,
        split: 0,
        depth: 1,
      );
    }
    // Source: full = max(1, reach * reaches * length); room is the space beside
    // the middle slide; thick = min(round(full), room); glass needs >= 8 px.
    final full = math.max(1.0, bend.reach * bend.depth * length);
    final room = math.max(0.0, ((along - length) / 2).floorToDouble());
    final thick = math.min(full.roundToDouble(), room);
    final glass = thick >= 8 ? thick : 0.0;
    final bent = (glass * (1 - bend.meet)).roundToDouble();
    final by = bent / full;
    return DropletCarouselEdgeGeometry(
      along: along,
      across: across,
      slideLength: length,
      full: full,
      thick: thick,
      glass: glass,
      bent: bent,
      meet: glass,
      push: glass > 0 ? bend.push * length * by : 0,
      reach: glass > 0 ? bend.reach * length * by : 1,
      swell: glass > 0 ? bend.swell : 0,
      swellReach: glass > 0 ? bend.swellReach * length * by : 1,
      bow: bend.bow,
      split: glass > 0 ? bend.split : 0,
      depth: glass > 0 ? bent : 1,
    );
  }

  final double along;
  final double across;
  final double slideLength;

  /// Space beside the middle slide, in logical pixels.
  double get room => math.max(0.0, ((along - slideLength) / 2).floorToDouble());
  final double full;
  final double thick;
  final double glass;
  final double bent;
  final double meet;
  final double push;
  final double reach;
  final double swell;
  final double swellReach;
  final double bow;
  final double split;
  final double depth;

  bool get active => glass >= 8;
}

@immutable
class _PaintedSource {
  const _PaintedSource({
    required this.image,
    required this.pixelsAlong,
    required this.slideLength,
    required this.viewport,
    required this.ratio,
    required this.signature,
    required this.controller,
    required this.rtl,
  });

  final ui.Image image;
  final double pixelsAlong;
  final double slideLength;
  final Size viewport;
  final double ratio;
  final Object signature;
  final PageController controller;
  final bool rtl;
}

/// Source mask stops: transparent at the edge through [bent], ramping in over
/// [meet], opaque in the middle, and symmetric on the trailing edge.
const List<Color> _maskColors = [
  Color(0x00000000),
  Color(0x00000000),
  Color(0xFFFFFFFF),
  Color(0xFFFFFFFF),
  Color(0x00000000),
  Color(0x00000000),
];

@visibleForTesting
List<double> carouselEdgeMaskStops(double bent, double meet) => [
  0.0,
  bent,
  meet,
  1 - meet,
  1 - bent,
  1.0,
];

@visibleForTesting
const List<Color> carouselEdgeMaskColors = _maskColors;

/// Signed source shift for a horizontal scroll delta; RTL reverses travel.
@visibleForTesting
double carouselEdgeShift(double pixelsDelta, {required bool rtl}) =>
    rtl ? -pixelsDelta : pixelsDelta;

/// Captures the painted slides once per settled layout/content state and paints
/// the two ends in one pass from that cache. No backdrop filters and no
/// per-frame widget capture are used; during a drag the cached picture is
/// translated by the live scroll offset so the glass still follows the slides.
class DropletCarouselEdge extends StatefulWidget {
  const DropletCarouselEdge({
    super.key,
    required this.bend,
    required this.axis,
    required this.slideGap,
    required this.controller,
    required this.itemCount,
    required this.child,
  });

  static const String asset = 'packages/droplets_ui/shaders/carousel_edge.frag';

  /// Upper bounds for one cached snapshot; wider/high-DPR carousels scale the
  /// capture ratio down or fall back to live slides instead of blocking UI.
  static const int maxSnapshotPixels = 1000000;
  static const double maxSnapshotDimension = 4096;

  /// Counts successful cached-source captures (permanent test/benchmark hook).
  @visibleForTesting
  static int debugCaptureCount = 0;

  final DropletCarouselBend bend;
  final Axis axis;
  final double slideGap;
  final PageController controller;
  final int itemCount;
  final Widget child;

  @override
  State<DropletCarouselEdge> createState() => _DropletCarouselEdgeState();
}

// Programs are immutable and process scoped; a missing or rejected asset is
// remembered once so carousels fall back to plain slides without retry churn.
final Map<String, Future<ui.FragmentProgram?>> _carouselPrograms = {};
final Map<String, ui.FragmentProgram> _resolvedCarouselPrograms = {};

Future<ui.FragmentProgram?> _loadCarouselProgram() =>
    _carouselPrograms.putIfAbsent(DropletCarouselEdge.asset, () async {
      try {
        final program = await ui.FragmentProgram.fromAsset(
          DropletCarouselEdge.asset,
        );
        _resolvedCarouselPrograms[DropletCarouselEdge.asset] = program;
        return program;
      } catch (_) {
        return null;
      }
    });

class _DropletCarouselEdgeState extends State<DropletCarouselEdge> {
  final GlobalKey _boundaryKey = GlobalKey();
  ui.FragmentShader? _shader;
  _PaintedSource? _source;
  final ValueNotifier<double> _shift = ValueNotifier<double>(0);
  bool _captureScheduled = false;
  bool _loaded = false;
  int _captureEpoch = 0;
  Object? _signature;
  bool _rtl = false;

  Object _readSignature(BuildContext context) {
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    final data = DropletTheme.of(context);
    return Object.hash(
      math.min(2.0, dpr.isFinite && dpr > 0 ? dpr : 1.0),
      MediaQuery.maybePlatformBrightnessOf(context),
      DropletTheme.brightnessOf(context),
      data.material,
      data.buttonMaterial,
      MediaQuery.maybeTextScalerOf(context),
      Directionality.maybeOf(context),
    );
  }

  void _invalidateCache({bool deferShiftReset = false}) {
    final old = _source;
    if (old == null) return;
    _source = null;
    if (deferShiftReset) {
      if (_shift.value != 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _source == null && _shift.value != 0) {
            _shift.value = 0;
          }
        });
      }
    } else {
      _shift.value = 0;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => old.image.dispose());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final signature = _readSignature(context);
    final rtl = Directionality.maybeOf(context) == TextDirection.rtl;
    if (_signature != null && (signature != _signature || rtl != _rtl)) {
      _invalidateCache(deferShiftReset: true);
      _scheduleCapture();
    }
    _signature = signature;
    _rtl = rtl;
  }

  @override
  void initState() {
    super.initState();
    final cached = _resolvedCarouselPrograms[DropletCarouselEdge.asset];
    if (cached != null) {
      // Programs already loaded by another carousel are synchronous: no
      // fallback frame and no async capture hop on later carousels.
      _shader = cached.fragmentShader();
      _loaded = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleCapture());
    } else {
      _loadProgram();
    }
    widget.controller.addListener(_handleController);
  }

  @override
  void didUpdateWidget(DropletCarouselEdge oldWidget) {
    super.didUpdateWidget(oldWidget);
    var invalidate = false;
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleController);
      widget.controller.addListener(_handleController);
      invalidate = true;
      _invalidateCache();
    }
    if (oldWidget.bend != widget.bend ||
        oldWidget.axis != widget.axis ||
        oldWidget.slideGap != widget.slideGap ||
        oldWidget.itemCount != widget.itemCount) {
      invalidate = true;
      _invalidateCache();
    }
    if (invalidate) _scheduleCapture();
  }

  Future<void> _loadProgram() async {
    final program = await _loadCarouselProgram();
    if (!mounted || program == null) return;
    setState(() {
      _shader = program.fragmentShader();
      _loaded = true;
    });
    _scheduleCapture();
  }

  void _handleController() {
    final controller = widget.controller;
    final source = _source;
    if (!controller.hasClients || controller.positions.length != 1) return;
    if (source == null || !identical(source.controller, controller)) return;
    final delta = controller.position.pixels - source.pixelsAlong;
    // Horizontal RTL reverses the visual travel: increasing pixels moves the
    // slides right, so the cached source sample must move the other way.
    _shift.value = widget.axis == Axis.horizontal
        ? carouselEdgeShift(delta, rtl: _rtl)
        : delta;
  }

  void _scheduleCapture() {
    if (!_loaded || _captureScheduled || !mounted) return;
    _captureScheduled = true;
    final epoch = ++_captureEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _captureScheduled = false;
      if (!mounted || !_loaded || epoch != _captureEpoch) return;
      _capture();
    });
  }

  void _capture() {
    if (!mounted || _shader == null) return;
    final signature = _signature ?? _readSignature(context);
    final render = _boundaryKey.currentContext?.findRenderObject();
    if (render is! RenderRepaintBoundary ||
        !render.attached ||
        !render.hasSize) {
      return;
    }
    if (render.size.isEmpty || render.debugNeedsPaint) return;
    final viewport = render.size;
    final area = viewport.width * viewport.height;
    if (!area.isFinite || area <= 0) return;
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    var ratio = math.min(2.0, dpr.isFinite && dpr > 0 ? dpr : 1.0);
    // Pixel budget and texture dimension caps, so wide/DPR carousels never
    // block the UI thread with an oversized synchronous snapshot.
    if (area > DropletCarouselEdge.maxSnapshotPixels) return;
    ratio = math.min(
      ratio,
      math.sqrt(DropletCarouselEdge.maxSnapshotPixels / area),
    );
    final longest = math.max(viewport.width, viewport.height);
    ratio = math.min(ratio, DropletCarouselEdge.maxSnapshotDimension / longest);
    if (!ratio.isFinite || ratio <= 0.01) return;
    ui.Image? image;
    try {
      image = render.toImageSync(pixelRatio: ratio);
    } catch (_) {
      image = null;
    }
    if (image == null) return;
    final controller = widget.controller;
    final horizontal = widget.axis == Axis.horizontal;
    final along = horizontal ? viewport.width : viewport.height;
    final length = math.max(
      0.0,
      along * controller.viewportFraction - widget.slideGap,
    );
    final pixels = controller.hasClients && controller.positions.length == 1
        ? controller.position.pixels
        : 0.0;
    final old = _source;
    setState(() {
      _source = _PaintedSource(
        image: image!,
        pixelsAlong: pixels,
        slideLength: length,
        viewport: viewport,
        ratio: ratio,
        signature: signature,
        controller: controller,
        rtl: _rtl,
      );
      _shift.value = 0;
      DropletCarouselEdge.debugCaptureCount++;
    });
    // Retire post-frame: the previous painter may still reference this image
    // until the next frame has rebuilt with the new source.
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.image.dispose());
    }
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollEndNotification ||
        notification is UserScrollNotification &&
            notification.direction == ScrollDirection.idle) {
      _scheduleCapture();
    }
    return false;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleController);
    _shift.dispose();
    _shader?.dispose();
    _source?.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final geometry = DropletCarouselEdgeGeometry.resolve(
          size: size,
          axis: widget.axis,
          viewportFraction: controller.viewportFraction,
          bend: widget.bend,
          slideGap: widget.slideGap,
        );
        final signature = _signature ?? _readSignature(context);
        final shader = _shader;
        var source = _source;
        if (source != null &&
            (!identical(source.controller, controller) ||
                source.viewport != size ||
                (source.slideLength - geometry.slideLength).abs() > 0.01)) {
          _invalidateCache(deferShiftReset: true);
          source = null;
          _scheduleCapture();
        }
        if (_loaded && geometry.active && source == null) {
          _scheduleCapture();
        }
        final sourceImage = source?.image;
        final bleedLimit =
            geometry.push * (1 + geometry.bow) * 0.85 +
            (widget.bend.swell * geometry.across * 0.5);
        return ValueListenableBuilder<double>(
          valueListenable: _shift,
          builder: (context, shift, _) {
            // While scrolling farther than the glass bleed can cover, fall
            // back to the live slides underneath instead of masking holes from
            // a stale viewport snapshot. Zero per-frame captures.
            final active =
                _loaded &&
                shader != null &&
                sourceImage != null &&
                geometry.active &&
                source!.signature == signature &&
                shift.abs() <= bleedLimit;
            final child = RepaintBoundary(
              key: _boundaryKey,
              child: NotificationListener<ScrollNotification>(
                onNotification: _handleScroll,
                child: widget.child,
              ),
            );
            Widget slides = child;
            if (active) {
              slides = _edgeMask(
                child: child,
                geometry: geometry,
                axis: widget.axis,
              );
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                slides,
                if (active)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          painter: _CarouselEdgePainter(
                            shader: shader,
                            source: sourceImage,
                            geometry: geometry,
                            axis: widget.axis,
                            shift: shift,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _edgeMask({
    required Widget child,
    required DropletCarouselEdgeGeometry geometry,
    required Axis axis,
  }) {
    final along = geometry.along;
    if (along <= 0) return child;
    final bent = (geometry.bent / along).clamp(0.0, 0.5);
    final meet = (geometry.meet / along).clamp(0.0, 0.5);
    if (meet <= bent) return child;
    final horizontal = axis == Axis.horizontal;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => ui.Gradient.linear(
        horizontal ? bounds.centerLeft : bounds.topCenter,
        horizontal ? bounds.centerRight : bounds.bottomCenter,
        _maskColors,
        carouselEdgeMaskStops(bent, meet),
      ),
      child: child,
    );
  }
}

class _CarouselEdgePainter extends CustomPainter {
  const _CarouselEdgePainter({
    required this.shader,
    required this.source,
    required this.geometry,
    required this.axis,
    required this.shift,
  });

  final ui.FragmentShader shader;
  final ui.Image source;
  final DropletCarouselEdgeGeometry geometry;
  final Axis axis;
  final double shift;

  @override
  void paint(Canvas canvas, Size size) {
    final horizontal = axis == Axis.horizontal;
    final along = horizontal ? size.width : size.height;
    final across = horizontal ? size.height : size.width;
    final depth = geometry.meet.clamp(0.0, along * 0.5);
    if (depth <= 0 || across <= 0) return;
    final turn = horizontal ? 0.0 : 1.0;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, turn)
      ..setFloat(3, shift)
      ..setFloat(4, geometry.depth)
      ..setFloat(5, geometry.meet)
      ..setFloat(6, geometry.push)
      ..setFloat(7, geometry.reach)
      ..setFloat(8, geometry.swell)
      ..setFloat(9, geometry.swellReach)
      ..setFloat(10, geometry.bow)
      ..setFloat(11, geometry.split)
      ..setImageSampler(0, source, filterQuality: FilterQuality.low);
    final paint = Paint()..shader = shader;
    canvas.save();
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    if (horizontal) {
      canvas.drawRect(Rect.fromLTWH(0, 0, depth, size.height), paint);
      canvas.drawRect(
        Rect.fromLTWH(size.width - depth, 0, depth, size.height),
        paint,
      );
    } else {
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, depth), paint);
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - depth, size.width, depth),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CarouselEdgePainter oldDelegate) =>
      !identical(shader, oldDelegate.shader) ||
      !identical(source, oldDelegate.source) ||
      geometry != oldDelegate.geometry ||
      axis != oldDelegate.axis ||
      shift != oldDelegate.shift;
}
