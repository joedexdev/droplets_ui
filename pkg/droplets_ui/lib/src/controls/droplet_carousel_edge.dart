import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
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

/// Wrap a scroll delta to the shortest equivalent offset on a cyclic track.
/// Rotation recentering can shift the reduced logical coordinate by a whole
/// number of page periods; folding it here keeps the cached edge snapshot
/// attached to the same visible slides across the recenter.
@visibleForTesting
double carouselEdgeCyclicDelta(double delta, double period) {
  if (!delta.isFinite || !period.isFinite || period <= 0) return delta;
  final half = period / 2;
  return ((delta + half) % period) - half;
}

/// Opt-in progressive fade and blur at a carousel's two ends, matching the
/// source `fade` prop on `GlassCarouselSlides` (glass-carousel.tsx at
/// 64e81488). Off by default; the pinned demos use `bend` only.
///
/// The end width is [edgeFraction] of the carousel's width (or height for a
/// vertical carousel), capped at [maxEdge] logical pixels, matching the
/// source `min(20cqw, 240px)`. [blur] is the blur at the very edge; the
/// progressive layers use `blur / 2^(layers - 1 - i)` in outer bands, as the
/// source's four backdrop-filter layers. Below the source `sm` breakpoint
/// ([blurBreakpoint], matching Tailwind's 640 px) only the fade mask is drawn,
/// as the source hides its backdrop-filter layers on phones.
@immutable
class DropletCarouselFade {
  const DropletCarouselFade({
    this.edgeFraction = 0.20,
    this.maxEdge = 240,
    this.blur = 16,
    this.layers = 4,
  }) : assert(edgeFraction > 0 && edgeFraction <= 0.5),
       assert(maxEdge > 0),
       assert(blur >= 0),
       assert(layers >= 1 && layers <= 8);

  static const standard = DropletCarouselFade();
  static const double blurBreakpoint = 640;

  final double edgeFraction;
  final double maxEdge;
  final double blur;
  final int layers;

  double edgeFor(double extent) => math.min(extent * edgeFraction, maxEdge);

  @override
  bool operator ==(Object other) =>
      other is DropletCarouselFade &&
      other.edgeFraction == edgeFraction &&
      other.maxEdge == maxEdge &&
      other.blur == blur &&
      other.layers == layers;

  @override
  int get hashCode => Object.hash(edgeFraction, maxEdge, blur, layers);
}

const List<Color> _fadeMaskColors = [
  Color(0x00000000),
  Color(0xFFFFFFFF),
  Color(0xFFFFFFFF),
  Color(0x00000000),
];

@visibleForTesting
List<double> carouselFadeMaskStops(double edgeFraction) => [
  0.0,
  edgeFraction,
  1 - edgeFraction,
  1.0,
];

@visibleForTesting
const List<Color> carouselFadeMaskColors = _fadeMaskColors;

@visibleForTesting
List<double> carouselFadeLayerStops(int layer, int layers) => [
  0.0,
  layer / layers,
  (layer + 1) / layers,
  1.0,
];

@visibleForTesting
const List<Color> carouselFadeLayerColors = [
  Color(0x00000000),
  Color(0x00000000),
  Color(0xFFFFFFFF),
  Color(0xFFFFFFFF),
];

@visibleForTesting
double carouselFadeLayerSigma(double blur, int layers, int layer) =>
    blur / math.pow(2, layers - 1 - layer);

/// Source frame room (`glass-carousel.tsx:689-702,1088-1094`): the glass swell
/// asks for `max(16, ceil(across * swell / 2) + 2)`, a fade blur asks for
/// `ceil(blur * 2.5)`, and the frame takes the larger as negative cross-axis
/// margin plus equal padding so the viewport keeps its layout position.
@visibleForTesting
double carouselFadeRoom({
  required bool bend,
  required bool glassActive,
  required double across,
  required double swell,
  required bool fade,
  required double blur,
}) {
  final tall = glassActive
      ? math.max(16.0, (across * swell / 2).ceilToDouble() + 2)
      : 16.0;
  final pad = bend ? tall : 16.0;
  return fade && blur > 0 ? math.max(pad, (blur * 2.5).ceilToDouble()) : pad;
}

/// Captures the painted slides once per settled layout/content state and paints
/// the two ends in one pass from that cache. No backdrop filters and no
/// per-frame widget capture are used; during a drag the cached picture is
/// translated by the live scroll offset so the glass still follows the slides.
class DropletCarouselEdge extends StatefulWidget {
  const DropletCarouselEdge({
    super.key,
    this.bend,
    required this.axis,
    required this.slideGap,
    required this.controller,
    required this.itemCount,
    required this.child,
    this.fade,
    this.contentRevision,
    this.visualOffset,
    this.scrollNotificationsSuppressed,
  });

  static const String asset = 'packages/droplets_ui/shaders/carousel_edge.frag';

  /// Upper bounds for one cached snapshot; wider/high-DPR carousels scale the
  /// capture ratio down or fall back to live slides instead of blocking UI.
  static const int maxSnapshotPixels = 1000000;
  static const double maxSnapshotDimension = 4096;

  /// Counts successful cached-source captures (permanent test/benchmark hook).
  @visibleForTesting
  static int debugCaptureCount = 0;

  final DropletCarouselBend? bend;
  final DropletCarouselFade? fade;
  final Axis axis;
  final double slideGap;
  final PageController controller;
  final int itemCount;
  final Widget child;

  /// Optional page-content repaint signal owned by the carousel builder.
  final ValueListenable<int>? contentRevision;

  /// Optional cyclic visual scroll offset in pixels. Rotation recentering
  /// leaves this coordinate invariant, so the cached snapshot is not shifted
  /// by an internal physical-page jump.
  final double Function()? visualOffset;

  /// Optional predicate for internal jump notifications that must not be
  /// treated as user scrolls/capture boundaries by the edge cache.
  final bool Function()? scrollNotificationsSuppressed;

  /// Current cached-source shift for tests.
  @visibleForTesting
  static double debugShiftOf(Element element) {
    if (element is StatefulElement) {
      final state = element.state;
      if (state is _DropletCarouselEdgeState) return state._shift.value;
    }
    return double.nan;
  }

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

enum _CaptureOutcome { captured, skipped, retry }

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
  bool _scrollActive = false;
  Timer? _contentTimer;
  int _captureRetryAttempts = 0;
  // A throttle, not a debounce: the first content paint opens a window and
  // later paints within it coalesce into the one capture at its close. A
  // continuously ticking video/painter therefore keeps refreshing the edge
  // snapshot at a bounded rate instead of pushing the trailing capture out
  // forever until the animation stops.
  static const _contentSettle = Duration(milliseconds: 32);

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
    if (widget.bend == null) {
      _loaded = true;
    } else {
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
    }
    widget.controller.addListener(_handleController);
    widget.contentRevision?.addListener(_handleContentPaint);
  }

  @override
  void didUpdateWidget(DropletCarouselEdge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contentRevision != widget.contentRevision) {
      oldWidget.contentRevision?.removeListener(_handleContentPaint);
      widget.contentRevision?.addListener(_handleContentPaint);
    }
    var invalidate = false;
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleController);
      widget.controller.addListener(_handleController);
      _scrollActive = false;
      _contentTimer?.cancel();
      _contentTimer = null;
      invalidate = true;
      _invalidateCache();
    }
    if (oldWidget.bend != widget.bend) {
      if (widget.bend == null) {
        _shader?.dispose();
        _shader = null;
        _loaded = true;
        _invalidateCache();
      } else if (oldWidget.bend == null) {
        _loaded = false;
        final cached = _resolvedCarouselPrograms[DropletCarouselEdge.asset];
        if (cached != null) {
          _shader = cached.fragmentShader();
          _loaded = true;
          _scheduleCapture();
        } else {
          _loadProgram();
        }
      } else {
        invalidate = true;
        _invalidateCache();
      }
    }
    if (oldWidget.axis != widget.axis ||
        oldWidget.slideGap != widget.slideGap ||
        oldWidget.itemCount != widget.itemCount) {
      if (oldWidget.itemCount != widget.itemCount) {
        _scrollActive = false;
        _contentTimer?.cancel();
        _contentTimer = null;
      }
      invalidate = true;
      if (widget.bend != null) _invalidateCache();
    }
    if (invalidate) _scheduleCapture();
  }

  Future<void> _loadProgram() async {
    if (widget.bend == null) return;
    final program = await _loadCarouselProgram();
    if (!mounted || program == null || widget.bend == null) return;
    setState(() {
      _shader = program.fragmentShader();
      _loaded = true;
    });
    _scheduleCapture();
  }

  bool get _isScrolling {
    final controller = widget.controller;
    return controller.hasClients &&
        controller.positions.length == 1 &&
        controller.position.isScrollingNotifier.value;
  }

  void _handleController() {
    final controller = widget.controller;
    final source = _source;
    if (!controller.hasClients || controller.positions.length != 1) return;
    if (source == null || !identical(source.controller, controller)) return;
    final visualPixels =
        widget.visualOffset?.call() ?? controller.position.pixels;
    var delta = visualPixels - source.pixelsAlong;
    if (widget.visualOffset != null) {
      final position = controller.position;
      final period =
          position.viewportDimension *
          controller.viewportFraction *
          widget.itemCount;
      delta = carouselEdgeCyclicDelta(delta, period);
    }
    // Horizontal RTL reverses the visual travel: increasing pixels moves the
    // slides right, so the cached source sample must move the other way.
    _shift.value = widget.axis == Axis.horizontal
        ? carouselEdgeShift(delta, rtl: _rtl)
        : delta;
  }

  void _scheduleCapture() {
    if (widget.bend == null || !_loaded || !mounted) return;
    // A scheduled immediate capture renders the latest content, so any
    // pending throttled content capture is absorbed into it.
    _contentTimer?.cancel();
    _contentTimer = null;
    if (_captureScheduled) return;
    _captureRetryAttempts = 0;
    _captureScheduled = true;
    final epoch = ++_captureEpoch;
    _scheduleCaptureFrame(epoch);
  }

  void _scheduleCaptureFrame(int epoch) {
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _captureScheduled = false;
      if (!mounted || !_loaded || epoch != _captureEpoch) return;
      final outcome = _capture();
      if (outcome == _CaptureOutcome.retry && _captureRetryAttempts < 2) {
        _captureRetryAttempts++;
        _captureScheduled = true;
        _scheduleCaptureFrame(epoch);
      }
    });
  }

  _CaptureOutcome _capture() {
    if (!mounted || _shader == null || widget.bend == null) {
      return _CaptureOutcome.skipped;
    }
    if (_scrollActive || _isScrolling) return _CaptureOutcome.skipped;
    final signature = _signature ?? _readSignature(context);
    final render = _boundaryKey.currentContext?.findRenderObject();
    if (render is! RenderRepaintBoundary ||
        !render.attached ||
        !render.hasSize) {
      return _CaptureOutcome.retry;
    }
    if (render.size.isEmpty || render.debugNeedsPaint) {
      // A dirty boundary became paint-clean after the next frame; retry once
      // rather than dropping the requested refresh entirely.
      return _CaptureOutcome.retry;
    }
    final viewport = render.size;
    final area = viewport.width * viewport.height;
    if (!area.isFinite || area <= 0) return _CaptureOutcome.skipped;
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    var ratio = math.min(2.0, dpr.isFinite && dpr > 0 ? dpr : 1.0);
    // Pixel budget and texture dimension caps, so wide/DPR carousels never
    // block the UI thread with an oversized synchronous snapshot.
    if (area > DropletCarouselEdge.maxSnapshotPixels) {
      return _CaptureOutcome.skipped;
    }
    ratio = math.min(
      ratio,
      math.sqrt(DropletCarouselEdge.maxSnapshotPixels / area),
    );
    final longest = math.max(viewport.width, viewport.height);
    ratio = math.min(ratio, DropletCarouselEdge.maxSnapshotDimension / longest);
    if (!ratio.isFinite || ratio <= 0.01) return _CaptureOutcome.skipped;
    ui.Image? image;
    try {
      image = render.toImageSync(pixelRatio: ratio);
    } catch (_) {
      image = null;
    }
    if (image == null) return _CaptureOutcome.retry;
    final controller = widget.controller;
    final horizontal = widget.axis == Axis.horizontal;
    final along = horizontal ? viewport.width : viewport.height;
    final length = math.max(
      0.0,
      along * controller.viewportFraction - widget.slideGap,
    );
    final pixels = controller.hasClients && controller.positions.length == 1
        ? (widget.visualOffset?.call() ?? controller.position.pixels)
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
    return _CaptureOutcome.captured;
  }

  void _handleContentPaint() {
    if (!mounted || _scrollActive || _isScrolling || _source == null) return;
    // A capture already scheduled for this frame renders the latest state.
    if (_captureScheduled || _contentTimer != null) return;
    _contentTimer = Timer(_contentSettle, () {
      _contentTimer = null;
      if (!mounted || _scrollActive || _isScrolling || _source == null) return;
      _scheduleCapture();
    });
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (widget.scrollNotificationsSuppressed?.call() ?? false) return false;
    if (notification is ScrollStartNotification) {
      _scrollActive = true;
      _contentTimer?.cancel();
      _contentTimer = null;
    } else if (notification is ScrollEndNotification) {
      // UserScrollNotification(idle) is emitted when a drag hands off to a
      // ballistic fling, before the scroll actually stops. Only the real
      // ScrollEnd ends suppression; the post-frame capture sees the settled
      // non-scrolling position.
      _scrollActive = false;
      _contentTimer?.cancel();
      _contentTimer = null;
      _scheduleCapture();
    }
    return false;
  }

  @override
  void dispose() {
    _contentTimer?.cancel();
    widget.contentRevision?.removeListener(_handleContentPaint);
    widget.controller.removeListener(_handleController);
    _shift.dispose();
    _shader?.dispose();
    _source?.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final bend = widget.bend;
    final fade = widget.fade;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final geometry = bend == null
            ? null
            : DropletCarouselEdgeGeometry.resolve(
                size: size,
                axis: widget.axis,
                viewportFraction: controller.viewportFraction,
                bend: bend,
                slideGap: widget.slideGap,
              );
        final signature = _signature ?? _readSignature(context);
        final shader = _shader;
        var source = _source;
        if (source != null &&
            (bend == null ||
                geometry == null ||
                !identical(source.controller, controller) ||
                source.viewport != size ||
                (source.slideLength - geometry.slideLength).abs() > 0.01)) {
          _invalidateCache(deferShiftReset: true);
          source = null;
          _scheduleCapture();
        }
        if (geometry != null && _loaded && geometry.active && source == null) {
          _scheduleCapture();
        }
        final sourceImage = source?.image;
        final bleedLimit = geometry == null
            ? 0.0
            : geometry.push * (1 + geometry.bow) * 0.85 +
                  (bend!.swell * geometry.across * 0.5);
        final horizontal = widget.axis == Axis.horizontal;
        final across = horizontal ? size.height : size.width;
        final fadeEdge = fade == null
            ? 0.0
            : fade.edgeFor(horizontal ? size.width : size.height);
        final viewportWidth = MediaQuery.maybeSizeOf(context)?.width ?? 800;
        final showFadeBlur =
            fade != null &&
            fade.blur > 0 &&
            fadeEdge > 0 &&
            viewportWidth >= DropletCarouselFade.blurBreakpoint;
        final room = carouselFadeRoom(
          bend: bend != null,
          glassActive: geometry?.active ?? false,
          across: across,
          swell: bend?.swell ?? 0,
          fade: fade != null,
          blur: fade?.blur ?? 0,
        );
        final padCross = room;
        final frameSize = horizontal
            ? Size(size.width, size.height + 2 * padCross)
            : Size(size.width + 2 * padCross, size.height);
        return ValueListenableBuilder<double>(
          valueListenable: _shift,
          builder: (context, shift, _) {
            // While scrolling farther than the glass bleed can cover, fall
            // back to the live slides underneath instead of masking holes from
            // a stale viewport snapshot. Zero per-frame captures.
            final active =
                bend != null &&
                geometry != null &&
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
            final viewport = SizedBox(
              width: size.width,
              height: size.height,
              child: Stack(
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
              ),
            );
            Widget content = SizedBox(
              width: frameSize.width,
              height: frameSize.height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: horizontal ? 0 : padCross,
                    top: horizontal ? padCross : 0,
                    width: size.width,
                    height: size.height,
                    child: viewport,
                  ),
                  if (showFadeBlur)
                    ..._fadeBlurLayers(
                      frameSize: frameSize,
                      fade: fade,
                      edge: fadeEdge,
                      horizontal: horizontal,
                    ),
                ],
              ),
            );
            if (fade != null && fadeEdge > 0) {
              content = _fadeMask(
                child: content,
                extent: horizontal ? size.width : size.height,
                edge: fadeEdge,
                horizontal: horizontal,
              );
            }
            return OverflowBox(
              minWidth: frameSize.width,
              maxWidth: frameSize.width,
              minHeight: frameSize.height,
              maxHeight: frameSize.height,
              alignment: Alignment.center,
              child: content,
            );
          },
        );
      },
    );
  }

  Widget _fadeMask({
    required Widget child,
    required double extent,
    required double edge,
    required bool horizontal,
  }) {
    if (extent <= 0 || edge <= 0) return child;
    final fraction = (edge / extent).clamp(0.0, 0.5);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => ui.Gradient.linear(
        horizontal ? bounds.centerLeft : bounds.topCenter,
        horizontal ? bounds.centerRight : bounds.bottomCenter,
        _fadeMaskColors,
        carouselFadeMaskStops(fraction),
      ),
      child: child,
    );
  }

  List<Widget> _fadeBlurLayers({
    required Size frameSize,
    required DropletCarouselFade fade,
    required double edge,
    required bool horizontal,
  }) {
    final layers = <Widget>[];
    for (var end = 0; end < 2; end++) {
      final leading = end == 0;
      for (var i = 0; i < fade.layers; i++) {
        final sigma = carouselFadeLayerSigma(fade.blur, fade.layers, i);
        final stops = carouselFadeLayerStops(i, fade.layers);
        final inner = horizontal
            ? Offset(
                leading ? edge : frameSize.width - edge,
                frameSize.height / 2,
              )
            : Offset(
                frameSize.width / 2,
                leading ? edge : frameSize.height - edge,
              );
        final outer = horizontal
            ? Offset(leading ? 0 : frameSize.width, frameSize.height / 2)
            : Offset(frameSize.width / 2, leading ? 0 : frameSize.height);
        final band = Positioned(
          left: horizontal ? (leading ? 0 : frameSize.width - edge) : 0,
          top: horizontal ? 0 : (leading ? 0 : frameSize.height - edge),
          width: horizontal ? edge : frameSize.width,
          height: horizontal ? frameSize.height : edge,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: ClipRect(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (_) => ui.Gradient.linear(
                    inner,
                    outer,
                    carouselFadeLayerColors,
                    stops,
                  ),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: sigma,
                      sigmaY: sigma,
                      tileMode: TileMode.clamp,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
        layers.add(band);
      }
    }
    return layers;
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
