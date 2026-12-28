import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';

/// Internal Tabs-only lens. The sole live radio row is painted once, with
/// its resting highlight in a different layer. Capture actual label/icon
/// pixels, composite against the known local track and theme surface, then
/// use that explicit image ABOVE the live row while the lens travels.
///
/// No arbitrary backdrop or duplicate stateful children. Independently
/// animated descendants behind their own repaint boundaries are not a
/// guaranteed continuously fresh source. A snapshot is refreshed on source
/// paint/layout/config changes, not on each geometry tick. If capture or
/// shader preparation is unavailable, use a flat highlight.
class DropletTabsOpticalLens extends StatefulWidget {
  const DropletTabsOpticalLens({
    super.key,
    required this.target,
    required this.selectedTarget,
    required this.trackColor,
    required this.surfaceColor,
    required this.restingColor,
    required this.child,
    this.material,
    this.motion,
    this.pressed = false,
    this.dragging = false,
    this.apart = false,
    this.snap = false,
  });

  final Rect? target, selectedTarget;
  final Color trackColor, surfaceColor, restingColor;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final bool pressed, dragging, apart, snap;
  final Widget child;

  @override
  State<DropletTabsOpticalLens> createState() => _DropletTabsOpticalLensState();
}

class _DropletTabsOpticalLensState extends State<DropletTabsOpticalLens>
    with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  final _x = DropletSpringState(0), _y = DropletSpringState(0);
  final _w = DropletSpringState(0), _h = DropletSpringState(0);
  final _open = DropletSpringState(0), _bud = DropletSpringState(1);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _initialized = false, _reduced = false, _active = false;
  bool _leaving = false;
  bool _captureScheduled = false, _capturing = false;
  Timer? _captureCooldown;
  int _revision = 0, _attempted = -1;
  _TabsSnapshot? _snapshot;
  DropletMotion _motion = DropletMotion.elastic;
  late DropletMaterial _material;
  double _ratio = 1;
  bool _highContrast = false;
  bool _dependenciesReady = false;

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(IntProperty('captureRevision', _revision));
  }

  bool get _canCapture => !_reduced && !_highContrast && !_material.isSolid;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = DropletTheme.of(context);
    final motion = widget.motion ?? theme.motion;
    final reduced =
        !motion.enabled ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final ratio =
        (MediaQuery.maybeDevicePixelRatioOf(context) ??
                View.of(context).devicePixelRatio)
            .clamp(1.0, 2.0);
    final material = widget.material ?? theme.material;
    final needsCapture =
        !_dependenciesReady ||
        material != _material ||
        ratio != _ratio ||
        reduced != _reduced ||
        highContrast != _highContrast;
    _dependenciesReady = true;
    _motion = motion;
    _reduced = reduced;
    _highContrast = highContrast;
    _ratio = ratio;
    _material = material;
    // Snapshot content changes repaint the foreground boundary and invalidate
    // through _painted(); unrelated inherited rebuilds (e.g. MediaQuery padding)
    // must not allocate a fresh raster snapshot.
    if (needsCapture) _invalidate();
    _sync();
  }

  @override
  void didUpdateWidget(DropletTabsOpticalLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    final theme = DropletTheme.of(context);
    final previous = _material;
    final wasReduced = _reduced;
    _motion = widget.motion ?? theme.motion;
    _reduced =
        !_motion.enabled ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    _material = widget.material ?? theme.material;
    if (previous != _material ||
        wasReduced != _reduced ||
        oldWidget.trackColor != widget.trackColor ||
        oldWidget.surfaceColor != widget.surfaceColor) {
      _invalidate();
    }
    if (_leaving &&
        (widget.selectedTarget != oldWidget.selectedTarget || widget.pressed)) {
      _leaving = false;
      if (widget.pressed && widget.selectedTarget != null) {
        _place(widget.selectedTarget!);
        _open.snap(0);
        _bud.snap(1);
        _active = false;
      }
    }
    // An apart lens that chose nothing shrinks where it appeared. The
    // controlled flat highlight returns underneath it. A committed
    // selection instead keeps the lens and settles to the new target.
    if (oldWidget.apart &&
        !widget.apart &&
        oldWidget.selectedTarget == widget.selectedTarget &&
        !widget.pressed &&
        _active &&
        !_reduced &&
        widget.target != null) {
      _leaving = true;
    }
    if (widget.apart &&
        !oldWidget.apart &&
        !_reduced &&
        !_active &&
        widget.target != null) {
      _place(widget.target!);
      _open.snap(1);
      _bud.snap(0);
      _active = true;
    }
    _sync();
  }

  void _place(Rect target) {
    _x.snap(target.center.dx);
    _y.snap(target.center.dy);
    _w.snap(target.width);
    _h.snap(target.height);
    _initialized = true;
  }

  void _sync() {
    final target = widget.target;
    if (target == null || !_canCapture || widget.snap) {
      _ticker.stop();
      if (target != null) _place(target);
      _open.snap(0);
      _bud.snap(1);
      _active = false;
      _leaving = false;
      if (target == null) _initialized = false;
      return;
    }
    if (!_initialized) _place(target);
    if (_x.x != target.center.dx ||
        _y.x != target.center.dy ||
        _w.x != target.width ||
        _h.x != target.height ||
        widget.pressed ||
        widget.dragging ||
        _active) {
      _active = true;
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
      }
    }
  }

  void _tick(Duration elapsed) {
    final target = widget.target;
    if (target == null) {
      _ticker.stop();
      return;
    }
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    if (_leaving) {
      _bud.step(0, _motion.press, dt);
      if (_bud.x < .02) {
        _place(target);
        _open.snap(0);
        _bud.snap(1);
        _active = _leaving = false;
        _ticker.stop();
      }
      setState(() {});
      return;
    }
    final spec = widget.dragging
        ? DropletSpringSpec.drag
        : DropletSpringSpec.slide;
    final a = _x.step(target.center.dx, spec, dt);
    final b = _y.step(target.center.dy, spec, dt);
    final c = _w.step(target.width, spec, dt);
    final d = _h.step(target.height, spec, dt);
    final travel =
        !widget.dragging &&
        (Offset(_x.x, _y.x) - target.center).distance > target.width * .06;
    final open = widget.pressed || widget.dragging || travel || widget.apart;
    final e = _open.step(open ? 1 : 0, _motion.press, dt);
    final f = _bud.step(1, _motion.press, dt);
    if (!(a || b || c || d || e || f)) {
      // A stationary held lens remains visible, not continuously ticking.
      if (!open) _active = false;
      _ticker.stop();
    }
    setState(() {});
  }

  // Repaint notification comes from the real foreground boundary, not
  // from the animated lens. Never call setState during paint.
  void _painted() {
    if (!_canCapture) return;
    _revision++;
    _scheduleCapture();
  }

  void _invalidate() {
    _revision++;
    if (!_canCapture) {
      _captureCooldown?.cancel();
      _captureCooldown = null;
      _snapshot?.dispose();
      _snapshot = null;
      return;
    }
    _scheduleCapture();
  }

  void _scheduleCapture() {
    if (_captureScheduled ||
        _capturing ||
        _captureCooldown != null ||
        !_canCapture) {
      return;
    }
    _captureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _captureScheduled = false;
      if (mounted) _capture();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _capture() async {
    if (_capturing || !_canCapture || _attempted == _revision) return;
    final box = _key.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.attached || !box.hasSize) return;
    final size = box.size;
    if (size.isEmpty || !size.isFinite || size.height <= 16) return;
    final revision = _revision;
    _attempted = revision;
    // Generous horizontal pad for +12% swell and spring overshoot on edge tabs,
    // plus vertical room for +35% lens swell.
    final padX = math.max(28.0, size.height * .65);
    final padY = (size.height * .3 + 6).ceilToDouble();
    final ratio = _ratio;
    final w = ((size.width + padX * 2) * ratio).ceil();
    final h = ((size.height + padY * 2) * ratio).ceil();
    final fw = (size.width * ratio).ceil();
    final fh = (size.height * ratio).ceil();
    // Count the retained previous composite as well as the two new
    // allocations. Engine raster scratch is not included in this bound.
    final old = _snapshot?.image;
    final retainedPixels = old == null ? 0 : old.width * old.height;
    if (w > 4096 || h > 4096 || retainedPixels + w * h + fw * fh > 1000000) {
      if (_snapshot != null) {
        setState(() {
          _snapshot?.dispose();
          _snapshot = null;
        });
      }
      return;
    }
    _capturing = true;
    final track = widget.trackColor, surface = widget.surfaceColor;
    final material = _material;
    ui.Image? foreground, result;
    try {
      foreground = await box.toImage(pixelRatio: ratio);
      if (!mounted || revision != _revision || !_canCapture) return;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(surface, BlendMode.src);
      canvas.scale(ratio);
      final trackRect = Rect.fromLTWH(padX, padY, size.width, size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            trackRect.left,
            trackRect.top + 8,
            trackRect.right,
            trackRect.bottom - 8,
          ),
          const Radius.circular(100),
        ),
        Paint()..color = track,
      );
      canvas.drawImageRect(
        foreground,
        Rect.fromLTWH(
          0,
          0,
          foreground.width.toDouble(),
          foreground.height.toDouble(),
        ),
        trackRect,
        Paint()..filterQuality = FilterQuality.low,
      );
      final picture = recorder.endRecording();
      try {
        result = await picture.toImage(w, h);
      } finally {
        picture.dispose();
      }
      await DropletSurface.precache(material, explicitSource: true);
      if (!mounted || revision != _revision || !_canCapture) return;
      final next = _TabsSnapshot(result, size, ratio, Offset(padX, padY));
      result = null;
      final previous = _snapshot;
      setState(() {
        _snapshot = next;
      });
      previous?.dispose();
    } catch (_) {
      // Unsupported runtime capture or shader: no fake moving glass.
      // Retry only after a real source invalidation.
      if (mounted && revision == _revision) {
        setState(() {
          _snapshot?.dispose();
          _snapshot = null;
        });
      }
    } finally {
      foreground?.dispose();
      result?.dispose();
      _capturing = false;
      // Source changes can be animated independently. Coalesce them and
      // cap actual raster preparation frequency; geometry never schedules
      // another capture. A continually changing source may fall back.
      if (mounted && _canCapture) {
        _captureCooldown = Timer(const Duration(milliseconds: 80), () {
          _captureCooldown = null;
          if (mounted && _attempted != _revision) _scheduleCapture();
        });
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _captureCooldown?.cancel();
    _snapshot?.dispose();
    _snapshot = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final snapshot = _snapshot;
    final p = _open.x.clamp(0.0, 1.15);
    final bud = _bud.x.clamp(0.0, 1.15);
    // Pinned glass-lens.tsx:299–343. Geometry is actual lens bounds,
    // not a scaled image of the original selection.
    final rect = Rect.fromCenter(
      center: Offset(_x.x, _y.x),
      width: math.max(.01, _w.x * (1 + .12 * p) * bud),
      height: math.max(.01, _h.x * (1 + .35 * p) * bud),
    );
    final region = snapshot?.region(rect);
    // Keep rendering the last valid snapshot across tap selection repaints and
    // cooldown windows so tap-to-tab droplet swipes never drop out mid-flight.
    final optical =
        target != null &&
        _active &&
        _canCapture &&
        snapshot != null &&
        region != null &&
        bud >= .02;
    // Keep the fallback anchored to the controlled/preview target, not a
    // fake translucent moving plate. The real foreground remains visible.
    final resting = _leaving || (widget.apart && bud < .02)
        ? widget.selectedTarget
        : target;
    final optics = _material.optics;
    final pc = p.clamp(0.0, 1.0);
    // glass-lens.tsx:392–423: OPTION_UNITS=80, OPTICS=1.35*80/120=0.9.
    // Convert the 80-unit tabs optics to the shader's 120-unit height basis
    // and keep the swell separate, as the reference does.
    final swell = math.max(1 + .35 * p, .05);
    final designRefraction = (6 + 31 * pc) * .9 * (.06 + .94 * pc);
    final travelRefraction = designRefraction * 1.5 / (44 * swell);
    final bevelDesign = 33.6 + 22.2 * pc;
    final lodAdjustment = math.log(1.5 / swell) / math.ln2;
    final travelMaterial = _material.copyWith(
      optics: optics.copyWith(
        refraction: (optics.refraction * travelRefraction).clamp(0.0, 4.0),
        magnify: math.max(optics.magnify, .12 * pc),
        dispersion: optics.dispersion * pc,
        light: (optics.light * pc).clamp(0.0, 2.0),
        thickness: (bevelDesign * rect.height / (80 * swell)).clamp(0.0, 128.0),
        bendDepth: (bevelDesign / (33.6 * swell)).clamp(0.05, 4.0),
        clearBlur: (.35 + lodAdjustment).clamp(0.0, 8.0),
        clearBlurEdge: (2.2 + lodAdjustment).clamp(0.0, 8.0),
      ),
    );
    final shadowAlpha = .12 * (.55 + .45 * pc) * pc;
    final shadowUnit = rect.height / (swell * 80);
    final shadowSoftness = 34 * .9 * shadowUnit * (.6 + .4 * pc);
    final shadowOffset = 22 * .9 * shadowUnit * (.5 + .5 * pc);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          top: 8,
          bottom: 8,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.trackColor,
                borderRadius: BorderRadius.circular(100),
              ),
            ),
          ),
        ),
        if (resting != null && (!optical || _leaving))
          Positioned.fromRect(
            rect: resting,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: _leaving ? (1 - bud).clamp(0.0, 1.0) : 1,
                  child: DropletSurface(
                    material: DropletMaterial.solid(widget.restingColor),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        _TabsCaptureBoundary(
          key: _key,
          onPainted: _painted,
          child: widget.child,
        ),
        if (optical)
          Positioned.fromRect(
            rect: rect,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(rect.height),
                    boxShadow: shadowAlpha > 0
                        ? [
                            BoxShadow(
                              color: const Color(0xFF000000)
                                  .withValues(alpha: shadowAlpha),
                              blurRadius: shadowSoftness,
                              offset: Offset(0, shadowOffset),
                            ),
                          ]
                        : const [],
                  ),
                  child: DropletSurface(
                    material: travelMaterial,
                    source: DropletImageSource(snapshot.image, rect: region),
                    renderer: DropletRenderMode.explicit,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

final class _TabsSnapshot {
  _TabsSnapshot(this.image, this.size, this.ratio, this.padding);
  final ui.Image image;
  final Size size;
  final double ratio;
  final Offset padding;
  Rect? region(Rect rect) {
    final r = Rect.fromLTRB(
      (rect.left + padding.dx) * ratio,
      (rect.top + padding.dy) * ratio,
      (rect.right + padding.dx) * ratio,
      (rect.bottom + padding.dy) * ratio,
    );
    return r.left >= 0 &&
            r.top >= 0 &&
            r.right <= image.width &&
            r.bottom <= image.height &&
            !r.isEmpty
        ? r
        : null;
  }

  void dispose() => image.dispose();
}

class _TabsCaptureBoundary extends SingleChildRenderObjectWidget {
  const _TabsCaptureBoundary({
    super.key,
    required this.onPainted,
    required super.child,
  });
  final VoidCallback onPainted;
  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _RenderTabsCaptureBoundary(onPainted);
  @override
  void updateRenderObject(
    BuildContext context,
    _RenderTabsCaptureBoundary renderObject,
  ) {
    renderObject.onPainted = onPainted;
  }
}

class _RenderTabsCaptureBoundary extends RenderRepaintBoundary {
  _RenderTabsCaptureBoundary(this.onPainted);
  VoidCallback onPainted;
  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPainted();
  }
}
