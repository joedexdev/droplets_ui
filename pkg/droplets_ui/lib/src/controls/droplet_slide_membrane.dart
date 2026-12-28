// Local optical slide-to-confirm renderer, based on the pinned
// glass-slide-to-confirm.tsx at 54339a38f2c8df4fd52243ece1e813cc4eeeaa86 (MIT).
// The confirmation state machine remains entirely in DropletSlideToConfirm.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';

double _mix(double a, double b, double t) => a + (b - a) * t;
double _sat(double x) => x.clamp(0.0, 1.0);

/// Immutable visual input; neither these springs nor the outline can commit.
@immutable
class SlideMembraneMotion {
  const SlideMembraneMotion({
    required this.progress,
    required this.tail,
    required this.press,
    required this.membrane,
    required this.collapse,
    required this.velocity,
    required this.thumb,
    required this.inset,
    required this.rtl,
    required this.locked,
    required this.reduced,
  });

  final double progress,
      tail,
      press,
      membrane,
      collapse,
      velocity,
      thumb,
      inset;
  final bool rtl, locked, reduced;

  double get pc => _sat(press);
  double get labelFade => locked ? 1 : 1 - .7 * _sat(progress);
  Offset get labelShift =>
      Offset(locked ? 0 : (rtl ? -1 : 1) * 12 * _sat(progress), 0);

  @override
  bool operator ==(Object other) =>
      other is SlideMembraneMotion &&
      progress == other.progress &&
      tail == other.tail &&
      press == other.press &&
      membrane == other.membrane &&
      collapse == other.collapse &&
      velocity == other.velocity &&
      thumb == other.thumb &&
      inset == other.inset &&
      rtl == other.rtl &&
      locked == other.locked &&
      reduced == other.reduced;
  @override
  int get hashCode => Object.hash(
    progress,
    tail,
    press,
    membrane,
    collapse,
    velocity,
    thumb,
    inset,
    rtl,
    locked,
    reduced,
  );
}

/// Reference bell-shaped track and narrowing trailing membrane. The cubic
/// neck is part of ONE fill path, not two overlapping translucent pills.
/// Its pixels (including the clipped copy of the instruction) are sampled
/// through the actual thumb shader.
class SlideMembraneGeometry {
  SlideMembraneGeometry(this.size, this.motion);

  final Size size;
  final SlideMembraneMotion motion;
  double get travel =>
      math.max(0.0, size.width - 2 * motion.inset - motion.thumb);
  double get speed => motion.thumb > 0
      ? _sat((motion.velocity * travel).abs() / (22 * motion.thumb))
      : 0;
  double get head => _sat(motion.progress) * travel;
  double get tail => _sat(motion.tail) * travel;
  double get off => _sat(motion.collapse) * travel;
  double get amplitude => motion.reduced
      ? 0
      : math.max(0.0, motion.membrane) * .043 * size.height * (1 + .8 * speed);
  double get reach => math.max(1.0, 1.35 * motion.thumb / 2);
  double get center => motion.inset + motion.thumb / 2 + head;
  double get fillOpacity =>
      _mix(motion.pc, 1, _sat((math.max(head, tail) - off - .5) / 6));

  Rect get lens {
    final d = motion.thumb;
    final p = motion.reduced ? 0.0 : motion.press.clamp(-.12, 1.15);
    final grow = 1 + .12 * p;
    final sx = motion.reduced ? 1.0 : 1 + .2 * speed;
    final sy = motion.reduced ? 1.0 : 1 - .12 * speed;
    return Rect.fromCenter(
      center: Offset(
        motion.rtl ? size.width - center : center,
        size.height / 2,
      ),
      width: d * grow * sx,
      height: d * grow * sy,
    );
  }

  double _rise(double x, double amp) =>
      amp * math.exp(-math.pow((x - center) / reach, 2));

  Path _physical(Path path) => motion.rtl
      ? path.transform(
          Float64List.fromList([
            -1,
            0,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            0,
            1,
            0,
            size.width,
            0,
            0,
            1,
          ]),
        )
      : path;

  // Elliptic ends preserve the same smooth silhouette as the SVG arcs.
  // The sampled long edges match the reference's approximately 6px steps.
  Path _outline({
    required double left,
    required double right,
    required double height,
    required double amp,
    double? neckStart,
    double? neckEnd,
  }) {
    final width = right - left;
    if (width <= 0 || height <= 0) return Path();
    final r = math.min(width / 2, height / 2);
    final half = height / 2;
    final cy = size.height / 2;
    // A circular/elliptic outline has no straight edge. Computing its two
    // endpoints independently can invert the interval by one ULP when the
    // animated offset is fractional (notably during collapse and reset).
    // Use the same midpoint in that case; retain the capsule's straight
    // edge when it has positive length.
    final start = left + r;
    final end = width <= height ? start : math.max(start, right - r);
    final a = (neckStart ?? end).clamp(start, end);
    final b = (neckEnd ?? end).clamp(a, end);
    final gap = b - a;
    final waist = math.min(.2 * gap, .74 * half);
    double top(double x) => cy - half - _rise(x, amp);
    double bottom(double x) => cy + half + _rise(x, amp);
    final path = Path()..moveTo(start, top(start));
    void line(double from, double to, double Function(double) y) {
      final n = ((to - from).abs() / 6).round().clamp(1, 128).toInt();
      for (var i = 1; i <= n; i++) {
        final x = _mix(from, to, i / n);
        path.lineTo(x, y(x));
      }
    }

    line(start, a, top);
    if (gap > .5) {
      final mid = (a + b) / 2;
      path.cubicTo(mid, cy - half + waist, mid, cy - half + waist, b, top(b));
    } else {
      path.lineTo(b, top(b));
    }
    line(b, end, top);
    path.arcToPoint(
      Offset(end, bottom(end)),
      radius: Radius.elliptical(r, half + _rise(end, amp)),
      clockwise: true,
    );
    line(end, b, bottom);
    if (gap > .5) {
      final mid = (a + b) / 2;
      path.cubicTo(
        mid,
        cy + half - waist,
        mid,
        cy + half - waist,
        a,
        bottom(a),
      );
    } else {
      path.lineTo(a, bottom(a));
    }
    line(a, start, bottom);
    path.arcToPoint(
      Offset(start, top(start)),
      radius: Radius.elliptical(r, half + _rise(start, amp)),
      clockwise: true,
    );
    return _physical(path..close());
  }

  Path get trackPath => _outline(
    left: off,
    right: size.width,
    height: size.height,
    amp: amplitude,
  );

  Path get fillPath {
    final d = motion.thumb;
    final a = motion.inset + d / 2 + math.max(tail, off);
    final b = motion.inset + d / 2 + math.max(head, off);
    return _outline(
      left: motion.inset + off,
      right: math.min(size.width, math.max(a, b) + d / 2),
      height: d,
      amp: amplitude * .8,
      neckStart: b - a > .5 ? a : null,
      neckEnd: b - a > .5 ? b : null,
    );
  }
}

class _SlideLayerPainter extends CustomPainter {
  const _SlideLayerPainter({
    required this.motion,
    required this.track,
    required this.fill,
    required this.ink,
    required this.label,
    required this.labelSize,
    required this.paintBed,
    required this.paintFill,
    required this.copyLabel,
  });

  final SlideMembraneMotion motion;
  final Color track, fill, ink;
  final ui.Image? label;
  final Size? labelSize;
  final bool paintBed, paintFill, copyLabel;

  void drawLabel(Canvas canvas, Size size, {bool recolor = false}) {
    final image = label, logical = labelSize;
    if (image == null || logical == null || logical.isEmpty) return;
    final dst = Rect.fromCenter(
      center: size.center(Offset.zero) + motion.labelShift,
      width: logical.width,
      height: logical.height,
    );
    final paint = Paint()
      ..filterQuality = FilterQuality.low
      ..color = const Color(0xFFFFFFFF).withValues(alpha: motion.labelFade);
    if (recolor) paint.colorFilter = ColorFilter.mode(ink, BlendMode.srcIn);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dst,
      paint,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = SlideMembraneGeometry(size, motion);
    if (paintBed) canvas.drawPath(g.trackPath, Paint()..color = track);
    if (paintFill && g.fillOpacity > .001) {
      final path = g.fillPath;
      canvas.drawPath(
        path,
        Paint()..color = fill.withValues(alpha: fill.a * g.fillOpacity),
      );
      if (copyLabel && !motion.locked && label != null) {
        canvas.save();
        try {
          canvas.clipPath(path);
          // The filled copy is the same captured glyph raster, with the
          // fill's contrast ink; not a second widget or accessibility node.
          canvas.saveLayer(
            path.getBounds(),
            Paint()
              ..color = const Color(0xFFFFFFFF)
                  .withValues(alpha: g.fillOpacity),
          );
          try {
            drawLabel(canvas, size, recolor: true);
          } finally {
            canvas.restore();
          }
        } finally {
          canvas.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(_SlideLayerPainter old) =>
      old.motion != motion ||
      old.track != track ||
      old.fill != fill ||
      old.ink != ink ||
      old.label != label ||
      old.labelSize != labelSize ||
      old.paintBed != paintBed ||
      old.paintFill != paintFill ||
      old.copyLabel != copyLabel;
}

/// A bounded local capture of the actual caller instruction. It is painted
/// normally once (and retains its own semantics). No ancestor/screen capture.
/// Only the optical source and the colored fill copy use its raster.
/// Repaints of independently animated arbitrary children are not tracked;
/// callers supplying those widgets keep a crisp live label (capture is
/// restricted to the static Text instructions/status used by the reference).
class SlideMembraneVisual extends StatefulWidget {
  const SlideMembraneVisual({
    super.key,
    required this.motion,
    required this.track,
    required this.fill,
    required this.ink,
    required this.surface,
    required this.material,
    required this.captureToken,
    required this.captureLabel,
    required this.child,
    required this.success,
    this.paintTravelFill = true,
    this.mirror = false,
    this.shimmerProgress,
  });

  final SlideMembraneMotion motion;
  final Color track, fill, ink, surface;
  final DropletMaterial? material;
  final Object captureToken;
  final bool captureLabel, success;
  final bool paintTravelFill, mirror;
  final double? shimmerProgress;
  final Widget child;

  @override
  State<SlideMembraneVisual> createState() => _SlideMembraneVisualState();
}

class _SlideMembraneVisualState extends State<SlideMembraneVisual> {
  final _labelKey = GlobalKey();
  ui.Image? _labelImage, _sourceImage;
  Size? _labelSize;
  Object? _sourceKey;
  Object? _labelEnvironment;
  bool _scheduled = false, _attempted = false, _shaderWarmed = false;
  double? _labelDpr;
  ValueListenable<DropletSceneFrame?>? _frames;
  Listenable? _geometryChanges;
  ui.Image? _neighborImage;
  ui.Image? _neighborOriginal;
  Rect? _neighborRect;
  Size? _mappedSize;
  bool _mappingScheduled = false;

  // The scene is the real captured surrounding layer, not the slide itself.
  // Keep a lease across frames; map its logical coordinates into the existing
  // bounded local track texture so the same shader samples label and neighbor.
  void _listenToScene() {
    final next = widget.mirror ? DropletSceneFrame.maybeOf(context) : null;
    if (!identical(next, _frames)) {
      _frames?.removeListener(_scheduleMapping);
      _geometryChanges?.removeListener(_scheduleMapping);
      _geometryChanges = null;
      _frames = next;
      _frames?.addListener(_scheduleMapping);
    }
    if (next == null) {
      _releaseNeighbor();
    } else {
      _scheduleMapping();
    }
  }

  void _releaseNeighbor() {
    _neighborImage?.dispose();
    _neighborImage = _neighborOriginal = null;
    _neighborRect = null;
    _mappedSize = null;
  }

  void _scheduleMapping() {
    if (_mappingScheduled || !mounted || _frames == null) return;
    _mappingScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mappingScheduled = false;
      if (mounted) _measureNeighbor();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _measureNeighbor() {
    final frame = _frames?.value;
    final signal = frame?.geometryChanges;
    if (!identical(signal, _geometryChanges)) {
      _geometryChanges?.removeListener(_scheduleMapping);
      _geometryChanges = signal;
      _geometryChanges?.addListener(_scheduleMapping);
    }
    final box = context.findRenderObject();
    Rect? destination;
    Size? size;
    if (frame != null &&
        box is RenderBox &&
        box.attached &&
        box.hasSize &&
        box.size.isFinite &&
        !box.size.isEmpty &&
        frame.boundary.attached &&
        frame.boundary.hasSize &&
        frame.boundary.size == frame.logicalSize &&
        frame.image.width * frame.image.height <= 4000000) {
      try {
        final transform = box.getTransformTo(frame.boundary);
        final origin = MatrixUtils.transformPoint(transform, Offset.zero);
        final dx =
            MatrixUtils.transformPoint(transform, const Offset(1, 0)) - origin;
        final dy =
            MatrixUtils.transformPoint(transform, const Offset(0, 1)) - origin;
        // Translation-only: no misrepresented rotation, perspective or scale.
        if (origin.isFinite &&
            (dx - const Offset(1, 0)).distance < 1e-5 &&
            (dy - const Offset(0, 1)).distance < 1e-5 &&
            transform.entry(3, 0).abs() < 1e-9 &&
            transform.entry(3, 1).abs() < 1e-9) {
          final track = origin & box.size;
          final scene = Offset.zero & frame.logicalSize;
          if (track.left >= -.01 &&
              track.top >= -.01 &&
              track.right <= scene.right + .01 &&
              track.bottom <= scene.bottom + .01) {
            destination = -origin & frame.logicalSize;
            size = box.size;
          }
        }
      } catch (_) {
        // Detached or unrelated coordinate spaces retain ordinary local optics.
      }
    }
    if (destination == null) {
      if (_neighborImage != null) setState(_releaseNeighbor);
      return;
    }
    final original = frame!.image;
    if (identical(original, _neighborOriginal) &&
        destination == _neighborRect &&
        size == _mappedSize) {
      return;
    }
    final previous = _neighborImage;
    ui.Image? next;
    try {
      next = identical(original, _neighborOriginal)
          ? previous
          : original.clone();
    } catch (_) {
      // Never sample an invalidated source handle.
    }
    setState(() {
      _neighborImage = next;
      _neighborOriginal = next == null ? null : original;
      _neighborRect = next == null ? null : destination;
      _mappedSize = next == null ? null : size;
    });
    if (!identical(previous, next)) previous?.dispose();
  }

  bool get _canCapture =>
      widget.captureLabel &&
      widget.material?.isSolid != true &&
      !(MediaQuery.maybeHighContrastOf(context) ?? false);

  void _invalidateLabel() {
    _labelImage?.dispose();
    _labelImage = null;
    _labelSize = null;
    _attempted = false;
    _sourceKey = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _listenToScene();
    // Only dependencies that affect the instruction raster (or capture
    // eligibility) invalidate it. A rebuilt Theme/MediaQuery or a lens-only
    // optics change is not by itself a new glyph texture.
    final text = DefaultTextStyle.of(context);
    final environment = (
      MediaQuery.maybeTextScalerOf(context),
      MediaQuery.maybeBoldTextOf(context),
      MediaQuery.maybeHighContrastOf(context),
      Directionality.maybeOf(context),
      Localizations.maybeLocaleOf(context),
      text.style,
      text.textAlign,
      text.softWrap,
      text.overflow,
      text.maxLines,
      text.textWidthBasis,
      text.textHeightBehavior,
    );
    if (_labelEnvironment != environment) {
      _labelEnvironment = environment;
      _invalidateLabel();
    }
  }

  @override
  void didUpdateWidget(SlideMembraneVisual oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mirror != widget.mirror) _listenToScene();
    if (oldWidget.captureToken != widget.captureToken ||
        oldWidget.captureLabel != widget.captureLabel ||
        (oldWidget.material?.isSolid == true) !=
            (widget.material?.isSolid == true)) {
      _invalidateLabel();
    }
  }

  void _scheduleLabel() {
    if (!_canCapture || _scheduled || _attempted) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !_canCapture || _attempted) return;
      final box = _labelKey.currentContext?.findRenderObject();
      if (box is! RenderRepaintBoundary || !box.hasSize || box.size.isEmpty) {
        return;
      }
      final size = box.size;
      final ratio = math.min(
        _labelDpr ?? 1,
        math.sqrt(131072 / (size.width * size.height)),
      );
      if (!ratio.isFinite ||
          ratio <= 0 ||
          size.width * ratio > 2048 ||
          size.height * ratio > 2048) {
        return;
      }
      late final ui.Image next;
      try {
        // Capture ONLY the rendered instruction boundary after paint.
        // Do NOT latch _attempted before toImageSync succeeds: offscreen sliver
        // cache extents throw on the first frame before painting onscreen, and
        // must retry once painted or dragged so the very first drag is liquid.
        next = box.toImageSync(pixelRatio: ratio);
      } catch (_) {
        return;
      }
      _attempted = true;
      if (!mounted) {
        next.dispose();
        return;
      }
      setState(() {
        _labelImage?.dispose();
        _labelImage = next;
        _labelSize = size;
        _sourceKey = null;
      });
    });
  }

  _SlideLayerPainter _painter({
    required bool bed,
    required bool fill,
    bool copy = false,
  }) => _SlideLayerPainter(
    motion: widget.motion,
    track: widget.track,
    fill: widget.fill,
    ink: widget.ink,
    label: _labelImage,
    labelSize: _labelSize,
    paintBed: bed,
    paintFill: fill && widget.paintTravelFill,
    copyLabel: copy,
  );

  DropletImageSource? _source(Size size, Rect lens, double dpr) {
    if (_labelImage == null || !size.isFinite || size.isEmpty || lens.isEmpty) {
      return null;
    }
    final pad = math.max(64.0, widget.motion.thumb * 1.5);
    final extent = (Offset.zero & size).inflate(pad);
    final ratio = math.min(
      dpr.clamp(1.0, 3.0),
      math.sqrt(262144 / (extent.width * extent.height)),
    );
    if (!ratio.isFinite || ratio <= 0) return null;
    final w = math.max(1, (extent.width * ratio).floor());
    final h = math.max(1, (extent.height * ratio).floor());
    if (w > 4096 || h > 4096 || w * h > 262144) return null;
    final key = (
      size,
      widget.motion,
      widget.track,
      widget.fill,
      widget.ink,
      widget.surface,
      widget.paintTravelFill,
      widget.mirror ? _neighborImage : null,
      _neighborRect,
      _mappedSize,
      _labelImage,
      _labelSize,
      w,
      h,
    );
    if (_sourceKey != key || _sourceImage == null) {
      _sourceImage?.dispose();
      _sourceImage = null;
      _sourceKey = null;
      final recorder = ui.PictureRecorder();
      final canvas =
          Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()))
            ..scale(w / extent.width, h / extent.height)
            ..translate(-extent.left, -extent.top);
      canvas.drawRect(extent, Paint()..color = widget.surface);
      final neighbor = _neighborImage;
      final destination = _neighborRect;
      if (widget.mirror &&
          neighbor != null &&
          destination != null &&
          size == _mappedSize) {
        canvas.drawImageRect(
          neighbor,
          Rect.fromLTWH(
            0,
            0,
            neighbor.width.toDouble(),
            neighbor.height.toDouble(),
          ),
          destination,
          Paint()..filterQuality = FilterQuality.low,
        );
      }
      if (widget.motion.locked) {
        _painter(bed: true, fill: true).paint(canvas, size);
        _painter(bed: false, fill: false).drawLabel(canvas, size);
      } else {
        _painter(bed: true, fill: false).paint(canvas, size);
        _painter(bed: false, fill: false).drawLabel(canvas, size);
        _painter(bed: false, fill: true, copy: true).paint(canvas, size);
      }
      final picture = recorder.endRecording();
      try {
        _sourceImage = picture.toImageSync(w, h);
        _sourceKey = key;
      } catch (_) {
        return null;
      } finally {
        picture.dispose();
      }
    }
    final image = _sourceImage!;
    final sx = w / extent.width, sy = h / extent.height;
    final result = DropletImageSource(
      image,
      rect: Rect.fromLTWH(
        (lens.left - extent.left) * sx,
        (lens.top - extent.top) * sy,
        lens.width * sx,
        lens.height * sy,
      ),
    );
    return result.isValid ? result : null;
  }

  DropletMaterial _lensMaterial(Rect lens, {required bool hasNeighbor}) {
    final pc = widget.motion.pc;
    final custom = widget.material;
    if (custom != null) {
      final result = DropletMaterial.lerp(
        const DropletMaterial.solid(Color(0xFFFFFFFF)),
        custom,
        pc,
      ).copyWith(isSolid: custom.isSolid);
      // Do not override the caller's chosen optical profile or combine the
      // mutually exclusive press-light and reflection programs.
      return hasNeighbor &&
              !result.isSolid &&
              result.optics.bendMode == DropletBendMode.edge &&
              result.optics.pressLight == null
          ? result.copyWith(
              optics: result.optics.copyWith(
                reflection: pc,
                reflectionReach: (widget.motion.thumb * .55).clamp(24.0, 96.0),
              ),
            )
          : result;
    }
    const optics = .9; // (80 * 1.35) / 120
    final unit = widget.motion.thumb / 80;
    final actual = math.max(.001, lens.height / 120);
    final bend = _mix(6, 37, pc) * optics * _mix(.06, 1, pc) * unit;
    final bevel = _mix(80 * .42, 62 * optics, pc) * unit;
    final lod = math.log(unit / actual) / math.ln2;
    return DropletMaterial(
      tint: const Color(0xFFFFFFFF).withValues(alpha: 1 - pc),
      optics: DropletOptics(
        refraction: (bend / (44 * actual)).clamp(0.0, 4.0),
        dispersion: .12 * pc,
        magnify: .12 * pc,
        thickness: bevel.clamp(0.0, 128.0),
        bendDepth: (bevel / (50.4 * actual)).clamp(.05, 4.0),
        clearBlur: (_mix(4, .35, pc) + lod).clamp(0.0, 8.0),
        clearBlurEdge: (_mix(4, 2.2, pc) + lod).clamp(0.0, 8.0),
        light: 1,
        reflection: hasNeighbor ? pc : 0,
        reflectionReach: hasNeighbor
            ? (widget.motion.thumb * .55).clamp(24.0, 96.0)
            : 0,
      ),
    );
  }

  Widget _thumb(Size size, double dpr) {
    final g = SlideMembraneGeometry(size, widget.motion);
    final lens = g.lens;
    if (lens.isEmpty || !lens.isFinite) return const SizedBox.shrink();
    final pc = widget.motion.pc;
    final hasNeighbor =
        widget.mirror &&
        _neighborImage != null &&
        _mappedSize == size &&
        !widget.motion.reduced;
    final material = _lensMaterial(lens, hasNeighbor: hasNeighbor);
    final source =
        (pc > 0 || (widget.material == null && !widget.motion.reduced)) &&
            !widget.success &&
            !material.isSolid &&
            !(MediaQuery.maybeHighContrastOf(context) ?? false)
        ? _source(size, lens, dpr)
        : null;
    if (source == null) {
      _sourceImage?.dispose();
      _sourceImage = null;
      _sourceKey = null;
    }
    final radius = BorderRadius.circular(lens.shortestSide / 2);
    final rest = widget.success
        ? widget.fill
        : widget.material?.isSolid == true
        ? widget.material!.tint
        : const Color(0xFFFFFFFF);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: lens,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: source == null ? rest : null,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF000000)
                      .withValues(alpha: .12 * _mix(.55, 1, pc)),
                  blurRadius:
                      34 * .9 * widget.motion.thumb / 80 * _mix(.6, 1, pc),
                  offset: Offset(
                    0,
                    22 * .9 * widget.motion.thumb / 80 * _mix(.5, 1, pc),
                  ),
                ),
              ],
            ),
            child: source == null
                ? null
                : DropletSurface(
                    source: source,
                    renderer: DropletRenderMode.explicit,
                    material: material,
                    shape: RoundedRectangleBorder(borderRadius: radius),
                    child: const SizedBox.expand(),
                  ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dpr =
        (MediaQuery.maybeDevicePixelRatioOf(context) ??
                View.of(context).devicePixelRatio)
            .clamp(1.0, 3.0);
    if (_labelDpr != dpr) {
      _labelDpr = dpr;
      _invalidateLabel();
    }
    if (!_shaderWarmed &&
        !widget.motion.reduced &&
        widget.material?.isSolid != true) {
      _shaderWarmed = true;
      final warmMat = _lensMaterial(
        Rect.fromLTWH(0, 0, widget.motion.thumb, widget.motion.thumb),
        hasNeighbor: widget.mirror,
      );
      DropletSurface.precache(warmMat, explicitSource: true);
    }
    _scheduleLabel();
    if (widget.mirror) _scheduleMapping();
    final copied =
        widget.paintTravelFill && _labelImage != null && !widget.motion.locked;
    final shimmerT = widget.shimmerProgress;
    Widget instruction = RepaintBoundary(key: _labelKey, child: widget.child);
    if (shimmerT != null &&
        shimmerT > 0 &&
        shimmerT < 1 &&
        !widget.motion.reduced &&
        !widget.motion.locked &&
        !widget.success) {
      final rtl = widget.motion.rtl;
      final center = rtl ? (1.35 - 1.7 * shimmerT) : (-0.35 + 1.7 * shimmerT);
      instruction = ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          stops: [
            (center - 0.24).clamp(0.0, 1.0),
            center.clamp(0.0, 1.0),
            (center + 0.24).clamp(0.0, 1.0),
          ],
          colors: const [
            Color(0x00FFFFFF),
            Color(0xD9FFFFFF),
            Color(0x00FFFFFF),
          ],
        ).createShader(bounds),
        child: instruction,
      );
    }
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _painter(bed: true, fill: !copied)),
          ),
        ),
        Transform.translate(
          offset: widget.motion.labelShift,
          child: Opacity(
            opacity: widget.motion.labelFade,
            alwaysIncludeSemantics: true,
            child: instruction,
          ),
        ),
        if (copied)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _painter(bed: false, fill: true, copy: true),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) =>
                    _thumb(constraints.biggest, dpr),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _frames?.removeListener(_scheduleMapping);
    _geometryChanges?.removeListener(_scheduleMapping);
    _releaseNeighbor();
    _labelImage?.dispose();
    _sourceImage?.dispose();
    super.dispose();
  }
}
