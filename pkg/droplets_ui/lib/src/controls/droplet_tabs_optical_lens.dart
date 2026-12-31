import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_shader_programs.dart';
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
    this.settle = false,
    this.snap = false,
    this.axis = Axis.horizontal,
    this.cornerRadius,
    this.paintTrack = true,
    this.trackInset = const EdgeInsets.symmetric(vertical: 8),
    this.trackRadius = 100,
  }) : assert(cornerRadius == null || cornerRadius >= 0),
       assert(trackRadius >= 0);

  /// Source-relative counts for cache/CPU regression tests. Capture count
  /// rises only when the foreground actually repaints or config changes;
  /// tick count rises only while the lens ticker is live.
  static int debugCaptureCount = 0;
  static int debugTickCount = 0;

  static void resetDebugCounters() {
    debugCaptureCount = 0;
    debugTickCount = 0;
  }

  final Rect? target, selectedTarget;
  final Color trackColor, surfaceColor, restingColor;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final bool pressed, dragging, apart;

  /// True for the frame a dragged-back press releases onto the already
  /// selected option: the apart glass settles onto the selection instead of
  /// shrinking away (upstream onUp sets `apart = false` without leave()).
  final bool settle;
  final bool snap;

  /// Travel threshold axis (GlassLens: vertical uses target.height, horizontal
  /// uses target.width for the 6% arrival band).
  final Axis axis;

  /// Null is a pill (StadiumBorder), as source `r: null`. Otherwise the
  /// corner radius springs with the lens and grows with the swell.
  final double? cornerRadius;

  /// False when an outer glass surface already paints the track (the vertical
  /// tabs demo); the foreground snapshot still composites [trackColor].
  final bool paintTrack;
  final EdgeInsets trackInset;
  final double trackRadius;
  final Widget child;

  @override
  State<DropletTabsOpticalLens> createState() => _DropletTabsOpticalLensState();
}

class _DropletTabsOpticalLensState extends State<DropletTabsOpticalLens>
    with SingleTickerProviderStateMixin {
  final _key = GlobalKey();
  final _x = DropletSpringState(0), _y = DropletSpringState(0);
  final _w = DropletSpringState(0), _h = DropletSpringState(0);
  final _r = DropletSpringState(0);
  final _open = DropletSpringState(0), _bud = DropletSpringState(1);
  // Geometry ticks notify only the two thin lens layers below/above the
  // foreground boundary. The foreground subtree, capture boundary and track
  // are never rebuilt by a spring frame.
  final _frame = ValueNotifier<int>(0);
  // While the lens is in flight the static layer is empty. Invalidating it
  // would repaint the entire surrounding track on every animation tick.
  final _highlightFrame = ValueNotifier<int>(0);
  // Highlight fade opacity: 1 shown, 0 hidden. Both directions use a fresh
  // 140 ms Curves.easeOut segment from the current opacity (source fade /
  // fade.reverse()), independent of the bud spring.
  double _fade = 1;
  double _fadeFrom = 1;
  double _fadeTarget = 1;
  double _fadeElapsed = 0;
  bool _fadeAnimating = false;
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
  DropletMaterial? _precachedMaterial;
  double _ratio = 1;
  bool _highContrast = false;
  bool _dependenciesReady = false;
  double _devicePixelRatio = 1;
  final _landing = _TabLanding();
  bool _traveling = false;

  // This specialization handles the source's clear pill on a separate hybrid
  // track. Custom optics, shaped corners and inset tracks use DropletSurface.
  bool get _hybrid =>
      !widget.paintTrack &&
      widget.trackInset == EdgeInsets.zero &&
      widget.cornerRadius == null &&
      widget.trackColor.a == 1 &&
      widget.surfaceColor.a == 1 &&
      _material == DropletMaterial.clear;

  bool get _direct => _hybrid && _snapshot?.lens != null && _canCapture;
  static const _asset = 'packages/droplets_ui/shaders/tabs_lens.frag';

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(IntProperty('captureRevision', _revision));
    properties.add(
      DiagnosticsProperty<Size?>(
        'labelPixels',
        _snapshot?.lens == null
            ? null
            : Size(
                _snapshot!.image.width.toDouble(),
                _snapshot!.image.height.toDouble(),
              ),
      ),
    );
    properties.add(DoubleProperty('landingGlow', _landing.amount));
    properties.add(DoubleProperty('lensY', _y.x));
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
    _devicePixelRatio =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    final ratio = _devicePixelRatio.clamp(1.0, 2.0);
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
        oldWidget.paintTrack != widget.paintTrack ||
        oldWidget.cornerRadius != widget.cornerRadius ||
        oldWidget.trackInset != widget.trackInset ||
        // A hybrid snapshot holds only ink. Its background and radius are
        // live uniforms. The generic surface bakes them into the picture.
        (!_direct &&
            (oldWidget.trackColor != widget.trackColor ||
                oldWidget.surfaceColor != widget.surfaceColor ||
                oldWidget.trackRadius != widget.trackRadius))) {
      _invalidate();
    }
    if (_leaving &&
        (widget.selectedTarget != oldWidget.selectedTarget ||
            widget.pressed ||
            oldWidget.axis != widget.axis ||
            oldWidget.cornerRadius != widget.cornerRadius)) {
      _leaving = false;
      _fade = 1;
      _fadeFrom = 1;
      _fadeTarget = 1;
      _fadeAnimating = false;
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
      if (widget.settle) {
        // Drag-back release onto the selected option: keep the lens and let
        // it settle on the target rather than shrinking it out of existence.
        _leaving = false;
        _fade = 1;
        _fadeFrom = 1;
        _fadeTarget = 1;
        _fadeAnimating = false;
      } else {
        // Cancelled or grace expired with no selection: fade.reverse() the
        // highlight back toward visible while bud shrinks on the press spring.
        _leaving = true;
      }
    } else if (oldWidget.apart && !widget.apart && !_leaving) {
      // A committed selection cancels the fade and restores the highlight.
      _fade = 1;
      _fadeFrom = 1;
      _fadeTarget = 1;
      _fadeAnimating = false;
    }
    if (widget.apart &&
        !oldWidget.apart &&
        !_reduced &&
        !_active &&
        widget.target != null) {
      // Glass apart grows from the press point on the press spring (bud 0->1)
      // already clear: _open is 1 so only _bud scales the lens.
      _place(widget.target!);
      _open.snap(1);
      _bud.snap(0);
      _active = true;
    }
    _sync();
  }

  double _radiusFor(Rect rect) => math.min(
    widget.cornerRadius ?? rect.shortestSide / 2,
    rect.shortestSide / 2,
  );

  void _place(Rect target) {
    _x.snap(target.center.dx);
    _y.snap(target.center.dy);
    _w.snap(target.width);
    _h.snap(target.height);
    _r.snap(_radiusFor(target));
    _initialized = true;
  }

  void _sync() {
    final target = widget.target;
    if (target == null || !_canCapture || widget.snap) {
      _ticker.stop();
      _traveling = false;
      _landing.reset();
      if (target != null) _place(target);
      _open.snap(0);
      _bud.snap(1);
      _fade = 1;
      _fadeFrom = 1;
      _fadeTarget = 1;
      _fadeAnimating = false;
      _active = false;
      _leaving = false;
      if (target == null) _initialized = false;
      return;
    }
    if (!_initialized) {
      _place(target);
    } else if (widget.apart &&
        !_ticker.isActive &&
        _bud.x == 1 &&
        _open.x == 0) {
      _place(target);
    }
    if (_x.x != target.center.dx ||
        _y.x != target.center.dy ||
        _w.x != target.width ||
        _h.x != target.height ||
        _r.x != _radiusFor(target) ||
        widget.pressed ||
        widget.dragging ||
        _active ||
        _fadeAnimating ||
        (_fade - ((widget.apart && !_leaving) ? 0.0 : 1.0)).abs() > 1e-4) {
      _active = true;
      if (!_ticker.isActive) {
        _last = Duration.zero;
        _ticker.start();
        // A quick selection is first observed during build. Upstream advances
        // by 1/60 on that first frame instead of painting the old position.
        if (_direct &&
            !widget.pressed &&
            !widget.dragging &&
            !widget.apart &&
            !_leaving &&
            (_x.x != target.center.dx || _y.x != target.center.dy)) {
          _advance(target, 1 / 60);
        }
      }
    }
  }

  void _startFade(double target) {
    _fadeFrom = _fade.clamp(0.0, 1.0);
    _fadeTarget = target;
    _fadeElapsed = 0;
    _fadeAnimating = (_fadeFrom - target).abs() > 1e-4;
    if (!_fadeAnimating) _fade = target;
  }

  /// Advances the 140 ms highlight opacity ease-out segment. Returns true
  /// while it still needs frames.
  bool _stepFade(double dt) {
    final target = (widget.apart && !_leaving) ? 0.0 : 1.0;
    if (!_fadeAnimating) {
      if ((_fade - target).abs() > 1e-4) _startFade(target);
    } else if (_fadeTarget != target) {
      _startFade(target);
    }
    if (!_fadeAnimating) return false;
    _fadeElapsed += dt;
    final t = (_fadeElapsed / 0.14).clamp(0.0, 1.0);
    _fade = _fadeFrom + (_fadeTarget - _fadeFrom) * Curves.easeOut.transform(t);
    if (t >= 1) {
      _fade = _fadeTarget;
      _fadeAnimating = false;
    }
    return true;
  }

  void _tick(Duration elapsed) {
    final target = widget.target;
    if (target == null) {
      _ticker.stop();
      return;
    }
    DropletTabsOpticalLens.debugTickCount++;
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final wasVisible = _lensVisible;
    final opacity = _fade;
    _advance(target, _direct ? math.min(dt, 1 / 30) : dt);
    if (_direct && (wasVisible != _lensVisible || opacity != _fade)) {
      _highlightFrame.value++;
    }
    _frame.value++;
  }

  void _advance(Rect target, double dt) {
    final h = _stepFade(dt);
    if (_leaving) {
      _bud.step(0, _motion.press, dt);
      if (_bud.x < .02) {
        _place(target);
        _open.snap(0);
        _bud.snap(1);
        _fade = 1;
        _fadeFrom = 1;
        _fadeTarget = 1;
        _fadeAnimating = false;
        _active = _leaving = false;
        _ticker.stop();
      }
      _traveling = false;
      _landing.reset();
      return;
    }
    final spec = widget.dragging
        ? DropletSpringSpec.drag
        : DropletSpringSpec.slide;
    final a = _x.step(target.center.dx, spec, dt);
    final b = _y.step(target.center.dy, spec, dt);
    final c = _w.step(target.width, spec, dt);
    final d = _h.step(target.height, spec, dt);
    final g = _r.step(_radiusFor(target), spec, dt);
    // GlassLens: the lens stays clear until within 6 % of an option's size
    // along its travel axis.
    final travel =
        !widget.dragging &&
        (Offset(_x.x, _y.x) - target.center).distance >
            (widget.axis == Axis.vertical ? target.height : target.width) * .06;
    final open = widget.pressed || widget.dragging || travel || widget.apart;
    if (_direct && _traveling && !open) _landing.start();
    _traveling = travel;
    final lit = _direct && _landing.step(dt);
    final e = _open.step(open ? 1 : 0, _motion.press, dt);
    final f = _bud.step(1, _motion.press, dt);
    if (!(a || b || c || d || g || e || f || h || lit || _fadeAnimating)) {
      // A stationary held lens remains visible, not continuously ticking.
      if (!open) {
        _active = false;
        _fade = 1;
        _fadeTarget = 1;
        _fadeAnimating = false;
      }
      _ticker.stop();
    }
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
    if (!_canCapture || (_snapshot?.lens != null && !_hybrid)) {
      _captureCooldown?.cancel();
      _captureCooldown = null;
      _snapshot?.dispose();
      _snapshot = null;
      _landing.reset();
      _traveling = false;
      if (!_canCapture) return;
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

  // Metal still builds a sampled runtime pipeline on the first actual draw.
  // Let the ready snapshot paint immediately. If selection wins the race,
  // the real draw warms the pipeline and the post-frame callback has nothing to do.
  static ui.FragmentProgram? _prepared;

  void _scheduleFirstDraw(ui.FragmentProgram program) {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.macOS ||
        identical(_prepared, program)) {
      return;
    }
    // Installing the snapshot already requested a frame. Do not schedule
    // a separate task that can spin while a continuous ticker is running.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final snapshot = _snapshot;
      if (!mounted ||
          !_direct ||
          snapshot == null ||
          _active ||
          identical(_prepared, program) ||
          !identical(DropletShaderPrograms.cachedAsset(_asset), program)) {
        return;
      }
      _prepared = program;
      unawaited(_primeLens(program, snapshot.image));
    }, debugLabel: 'Prepare tab lens');
  }

  static Future<void> _primeLens(
    ui.FragmentProgram program,
    ui.Image ink,
  ) async {
    ui.FragmentShader? shader;
    ui.Picture? picture;
    try {
      shader = program.fragmentShader();
      // Same slots as _paintTrack, with a one-pixel pill at the origin.
      const uniforms = <double>[
        1, 1, .5, .5, .5, .5, // size, center and half extent
        1, 1, 1, 0, // motion
        1, 1, 1, 1, 1, 1, // track and surface
        1, 1, 1, 1, // pill
        1, 0, 1, 1, // glow and padding
      ];
      for (var i = 0; i < uniforms.length; i++) {
        shader.setFloat(i, uniforms[i]);
      }
      shader.setImageSampler(0, ink, filterQuality: FilterQuality.low);
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
          .drawRect(const Rect.fromLTWH(0, 0, 1, 1), Paint()..shader = shader);
      picture = recorder.endRecording();
      (await picture.toImage(1, 1)).dispose();
    } catch (_) {
      // Failure of this optional offscreen draw must not disable live glass.
    } finally {
      picture?.dispose();
      shader?.dispose();
    }
  }

  Future<void> _capture() async {
    if (_capturing || !_canCapture || _attempted == _revision) return;
    final box = _key.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary || !box.attached || !box.hasSize) return;
    final size = box.size;
    if (size.isEmpty || !size.isFinite || size.height <= 16) return;
    final revision = _revision;
    _attempted = revision;
    // Pad from the option extent (not the full stacked container height) so a
    // tall vertical track or 2x text-scale options still fit the 1M px budget.
    // The lens can swell +12% wide and +35% tall with spring overshoot inside
    // an option cell; beyond the track edge it can only hang out by that swell.
    final options = [
      widget.target,
      widget.selectedTarget,
    ].whereType<Rect>().where((r) => r.isFinite && !r.isEmpty).toList();
    final optionW = options.isEmpty
        ? size.width
        : options.map((r) => r.width).reduce(math.max);
    final optionH = options.isEmpty
        ? size.height
        : options.map((r) => r.height).reduce(math.max);
    final padX = math.max(16.0, optionW * .25 + 10).ceilToDouble();
    final padY = math.max(12.0, optionH * .48 + 10).ceilToDouble();
    final ratio = _ratio;
    final w = ((size.width + padX * 2) * ratio).ceil();
    final h = ((size.height + padY * 2) * ratio).ceil();
    final fw = (size.width * ratio).ceil();
    final fh = (size.height * ratio).ceil();
    // Count the retained previous composite as well as the two new
    // allocations. Engine raster scratch is not included in this bound.
    final old = _snapshot?.image;
    final retainedPixels = old == null ? 0 : old.width * old.height;
    final direct = _hybrid;
    if (fw > 4096 ||
        fh > 4096 ||
        (!direct && (w > 4096 || h > 4096)) ||
        retainedPixels + (direct ? 0 : w * h) + fw * fh > 1000000) {
      if (_snapshot != null) {
        setState(() {
          _snapshot?.dispose();
          _snapshot = null;
        });
      }
      return;
    }
    _capturing = true;
    DropletTabsOpticalLens.debugCaptureCount++;
    final track = widget.trackColor, surface = widget.surfaceColor;
    final material = _material;
    ui.Image? foreground, result;
    ui.FragmentShader? lens;
    try {
      foreground = await box.toImage(pixelRatio: ratio);
      if (!mounted || revision != _revision || !_canCapture) return;
      if (direct) {
        // Only the transparent labels are captured. The shader composites
        // them above the moving pill at the refracted coordinates.
        final program = await DropletShaderPrograms.loadAsset(_asset);
        if (!mounted || revision != _revision || !_canCapture || !_hybrid) {
          return;
        }
        lens = program.fragmentShader();
        lens.setImageSampler(0, foreground, filterQuality: FilterQuality.low);
        final next = _TabsSnapshot(foreground, size, ratio, Offset.zero, lens);
        foreground = null;
        lens = null;
        final previous = _snapshot;
        setState(() => _snapshot = next);
        previous?.dispose();
        _scheduleFirstDraw(program);
        return;
      }
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(surface, BlendMode.src);
      canvas.scale(ratio);
      final trackRect = Rect.fromLTWH(padX, padY, size.width, size.height);
      final inset = widget.trackInset;
      final trackBounds = Rect.fromLTRB(
        trackRect.left + inset.left,
        trackRect.top + inset.top,
        trackRect.right - inset.right,
        trackRect.bottom - inset.bottom,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          trackBounds,
          Radius.circular(widget.trackRadius),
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
      if (_precachedMaterial != material) {
        await DropletSurface.precache(material, explicitSource: true);
        _precachedMaterial = material;
      }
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
      lens?.dispose();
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
    _frame.dispose();
    _highlightFrame.dispose();
    _snapshot?.dispose();
    _snapshot = null;
    super.dispose();
  }

  Widget _restingLayer() {
    final target = widget.target;
    final snapshot = _snapshot;
    final bud = _bud.x.clamp(0.0, 1.15);
    final current = _currentRect(_open.x, bud);
    final region = snapshot?.region(current);
    final optical =
        target != null &&
        _active &&
        _canCapture &&
        snapshot != null &&
        region != null &&
        bud >= .02;
    final apart = widget.apart || _leaving;
    final resting = apart ? widget.selectedTarget : target;
    if (resting == null) return const SizedBox.shrink();
    double opacity;
    if (_leaving || widget.apart) {
      // Keep the highlight mounted under the growing/shrinking glass and let
      // only the 140 ms fade curve control its opacity (no (1 - bud) factor).
      opacity = _fade.clamp(0.0, 1.0);
    } else {
      // Normal travel: the optical lens carries the clearing pill itself.
      if (optical) return const SizedBox.shrink();
      opacity = 1.0;
    }
    if (opacity <= 0.001) return const SizedBox.shrink();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: resting,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Opacity(
                opacity: opacity,
                child: DropletSurface(
                  material: DropletMaterial.solid(widget.restingColor),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Rect _currentRect(double p, double bud) => Rect.fromCenter(
    center: Offset(_x.x, _y.x),
    width: math.max(.01, _w.x * (1 + .12 * p) * bud),
    height: math.max(.01, _h.x * (1 + .35 * p) * bud),
  );

  Widget _lensLayer() {
    final target = widget.target;
    final snapshot = _snapshot;
    if (target == null || snapshot == null || !_active || !_canCapture) {
      return const SizedBox.shrink();
    }
    final p = _open.x.clamp(0.0, 1.15);
    final bud = _bud.x.clamp(0.0, 1.15);
    final rect = _currentRect(p, bud);
    final region = snapshot.region(rect);
    if (region == null || bud < .02) return const SizedBox.shrink();
    final optics = _material.optics;
    final pc = p.clamp(0.0, 1.0);
    // glass-lens.tsx:392–423: OPTION_UNITS=80, OPTICS=1.35*80/120=0.9.
    final swell = math.max(1 + .35 * p, .05);
    final designRefraction = (6 + 31 * pc) * .9 * (.06 + .94 * pc);
    final travelRefraction = designRefraction * 1.5 / (44 * swell);
    final bevelDesign = 33.6 + 22.2 * pc;
    final lodAdjustment = math.log(1.5 / swell) / math.ln2;
    final shadowAlpha = .12 * (.55 + .45 * pc) * pc;
    final shadowUnit = rect.height / (swell * 80);
    final shadowSoftness = 34 * .9 * shadowUnit * (.6 + .4 * pc);
    final shadowOffset = 22 * .9 * shadowUnit * (.5 + .5 * pc);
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
    final radius = widget.cornerRadius == null
        ? rect.shortestSide / 2
        : math.min(_r.x * swell * bud, rect.shortestSide / 2);
    final shape = widget.cornerRadius == null
        ? const StadiumBorder()
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: rect,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: shadowAlpha > 0
                      ? [
                          BoxShadow(
                            color: const Color(0xFF000000)
                                .withValues(alpha: shadowAlpha),
                            // Upstream softness is a Gaussian sigma; Flutter
                            // BoxShadow.blurRadius = (sigma - .5) / .57735.
                            blurRadius: math.max(
                              0.0,
                              (shadowSoftness - 0.5) / 0.57735,
                            ),
                            offset: Offset(0, shadowOffset),
                          ),
                        ]
                      : const [],
                ),
                child: DropletSurface(
                  material: travelMaterial,
                  shape: shape,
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

  double get _height => math.max(widget.target?.height ?? 0, _h.x);
  double get _topRoom => (_height * .3 + 6).roundToDouble();
  double get _bottomRoom => (_height * 1.1 + 8).roundToDouble();

  bool get _lensVisible => _active && _bud.x >= .02;

  void _paintTrack(Canvas canvas, bool front, double top, double bottom) {
    final snapshot = _snapshot;
    final target = widget.target;
    if (snapshot == null || snapshot.lens == null || target == null) return;
    final apart = widget.apart || _leaving;
    if (!front) {
      if (_lensVisible && !apart) return;
      final rest = apart ? widget.selectedTarget : target;
      if (rest == null || _fade <= 0) return;
      final color = widget.restingColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rest, Radius.circular(rest.shortestSide / 2)),
        _pillPaint..color = color.withValues(alpha: color.a * _fade),
      );
      return;
    }
    if (!_active) return;
    final bud = _bud.x.clamp(0.0, 1.15);
    if (bud < .02) return;
    final p = _open.x.clamp(-.12, 1.15);
    final rect = _currentRect(p, bud);
    final size = snapshot.size;
    final unit = math.max(.001, _h.x * bud / 80);
    final pc = p.clamp(0.0, 1.0);
    final track = widget.trackColor;
    final surface = widget.surfaceColor;
    final pill = widget.restingColor;
    final shader = snapshot.lens!;
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.macOS &&
        _prepared == null) {
      _prepared = DropletShaderPrograms.cachedAsset(_asset);
    }
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, rect.center.dx)
      ..setFloat(3, rect.center.dy)
      ..setFloat(4, rect.width / 2)
      ..setFloat(5, rect.height / 2)
      ..setFloat(6, unit)
      ..setFloat(7, pc)
      ..setFloat(8, 1 / _devicePixelRatio)
      ..setFloat(9, widget.trackRadius)
      ..setFloat(10, track.r)
      ..setFloat(11, track.g)
      ..setFloat(12, track.b)
      ..setFloat(13, surface.r)
      ..setFloat(14, surface.g)
      ..setFloat(15, surface.b)
      ..setFloat(16, pill.r)
      ..setFloat(17, pill.g)
      ..setFloat(18, pill.b)
      ..setFloat(19, pill.a)
      ..setFloat(20, size.height * _landing.reach)
      ..setFloat(21, _landing.amount)
      ..setFloat(22, top)
      ..setFloat(23, bottom);
    final soft = 30.6 * unit * (.6 + .4 * pc);
    final offset = 19.8 * unit * (.5 + .5 * pc);
    final pad = 3 / _devicePixelRatio;
    final bounds =
        Rect.fromLTRB(
          rect.left - 1.5 * soft - pad,
          rect.top - 1.5 * soft - pad,
          rect.right + 1.5 * soft + pad,
          rect.bottom + 1.5 * soft + 1.6 * offset + pad,
        ).intersect(
          Rect.fromLTRB(-16, -top, size.width + 16, size.height + bottom),
        );
    if (bounds.isEmpty) return;
    canvas.save();
    // Use the same origin, fade and bounds as the laid-out repaint layer,
    // even while the option height is springing between unequal targets.
    canvas.translate(16, top);
    canvas.drawRect(bounds, snapshot.paint..shader = shader);
    canvas.restore();
  }

  final _pillPaint = Paint();

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (widget.paintTrack)
          Positioned.fill(
            top: widget.trackInset.top,
            bottom: widget.trackInset.bottom,
            left: widget.trackInset.left,
            right: widget.trackInset.right,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.trackColor,
                  borderRadius: BorderRadius.circular(widget.trackRadius),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: _direct
                  ? CustomPaint(painter: _TrackPainter(this, front: false))
                  : AnimatedBuilder(
                      animation: _frame,
                      builder: (context, _) => _restingLayer(),
                    ),
            ),
          ),
        ),
        _TabsCaptureBoundary(
          key: _key,
          onPainted: _painted,
          child: widget.child,
        ),
        if (_direct)
          Positioned.fill(
            left: -16,
            right: -16,
            top: -_topRoom,
            bottom: -_bottomRoom,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _TrackPainter(this, front: true)),
              ),
            ),
          )
        else
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) => _lensLayer(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

final class _TabsSnapshot {
  _TabsSnapshot(this.image, this.size, this.ratio, this.padding, [this.lens]);
  final ui.FragmentShader? lens;
  late final paint = Paint();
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

  void dispose() {
    if (lens != null) {
      paint.shader = null;
      lens!.dispose();
    }
    image.dispose();
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.owner, {required this.front})
    : top = owner._topRoom,
      bottom = owner._bottomRoom,
      // Compare immutable values. Reading oldDelegate.owner.widget in
      // shouldRepaint would compare the updated widget with itself.
      inputs = front
          ? (
              owner._frame.value,
              owner._snapshot,
              owner._active,
              owner._devicePixelRatio,
              owner.widget.target,
              owner.widget.trackRadius,
              owner.widget.trackColor,
              owner.widget.surfaceColor,
              owner.widget.restingColor,
            )
          : (
              owner._highlightFrame.value,
              owner._lensVisible,
              owner._leaving,
              owner.widget.apart,
              owner.widget.target,
              owner.widget.selectedTarget,
              owner.widget.restingColor,
            ),
      super(repaint: front ? owner._frame : owner._highlightFrame);

  final _DropletTabsOpticalLensState owner;
  final bool front;
  final double top, bottom;
  final Object inputs;

  @override
  void paint(Canvas canvas, Size size) =>
      owner._paintTrack(canvas, front, top, bottom);

  @override
  bool shouldRepaint(_TrackPainter oldDelegate) =>
      owner != oldDelegate.owner ||
      front != oldDelegate.front ||
      top != oldDelegate.top ||
      bottom != oldDelegate.bottom ||
      inputs != oldDelegate.inputs;
}

// engine.ts GLOW_BRIEF + choice parameters. Retarget on another arrival so
// overlapping pulses add up continuously rather than restarting at zero.
final class _TabLanding {
  static const _rise = DropletSpringSpec(omega: 90, zeta: 1);
  static const _fall = DropletSpringSpec(omega: 11, zeta: 1);
  static const _spread = DropletSpringSpec(omega: 10, zeta: 1);
  final _glow = DropletSpringState(0);
  final _radius = DropletSpringState(0);
  double _hold = 0, _level = 0;

  double get amount => _glow.x > .004 ? 3.55 * _glow.x : 0;
  double get reach => 1.6 + 1.2 * _radius.x.clamp(0.0, 1.0);

  void start() {
    if (_glow.x < .08) _radius.snap(0);
    _level = math.min(3, math.max(0.0, _glow.x) + .45);
    _hold = .05;
  }

  void reset() {
    _glow.snap(0);
    _radius.snap(0);
    _hold = _level = 0;
  }

  bool step(double dt) {
    if (_level == 0) return false;
    final holding = _hold > 0;
    _hold = math.max(0, _hold - dt);
    _glow.step(holding ? _level : 0, holding ? _rise : _fall, dt);
    if (!holding && _glow.x <= .004) {
      reset();
      return false;
    }
    _radius.step(1, _spread, dt);
    return true;
  }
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
