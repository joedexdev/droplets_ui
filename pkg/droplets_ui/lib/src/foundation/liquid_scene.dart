import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'liquid_auto_merge.dart';
import 'liquid_diagnostics.dart';
import 'liquid_prefilter.dart';
import 'liquid_scene_capture_plan.dart';

/// Invalidates the explicitly captured background, not the glass foreground.
/// Requests made during one capture are coalesced into one subsequent capture.
class LiquidSceneController extends ChangeNotifier {
  /// For a numbered scene this also revokes the owner declaration. Supply
  /// the next generation on LiquidScene to restore numbered freshness.
  void invalidate() => notifyListeners();

  final _geometryChanges = ChangeNotifier();

  /// Re-map surfaces when an ancestor moves a retained composited layer.
  /// This invalidates optical paint without capturing the background again.
  void invalidateGeometry() {
    if (LiquidDiagnostics.enabled) {
      LiquidDiagnostics.count(
        LiquidDiagnosticCounter.sceneGeometryInvalidation,
      );
    }
    _geometryChanges.notifyListeners();
  }

  int _captureCount = 0;
  Duration _lastCaptureDuration = Duration.zero;
  Size? _capturePixelSize;

  /// Number of successfully published background captures.
  int get captureCount => _captureCount;
  Duration get lastCaptureDuration => _lastCaptureDuration;
  Size? get capturePixelSize => _capturePixelSize;

  @override
  void dispose() {
    _geometryChanges.dispose();
    super.dispose();
  }
}

/// Shares one captured background among descendant liquid surfaces.
///
/// The background is painted separately from the foreground. Surfaces sample
/// the background only, not other surfaces or their children. A moving
/// background must advance its declared [contentGeneration] or call
/// [LiquidSceneController.invalidate] when its pixels change.
/// Capture is asynchronous; this is not a live compositor filter.
/// Ordinary standalone surfaces do not require a scene.
class LiquidScene extends StatefulWidget {
  const LiquidScene({
    super.key,
    required this.background,
    required this.child,
    this.buttonCohesion = true,
    this.controller,
    this.pixelRatio,
    this.maxPixels = 4000000,
    this.sourceId,
    this.contentGeneration,
  }) : assert(pixelRatio == null || pixelRatio > 0),
       assert(maxPixels > 0),
       assert((sourceId == null) == (contentGeneration == null)),
       assert(contentGeneration == null || contentGeneration >= 0);

  /// Reports a colored sibling control inside this scene so nearby clear glass
  /// surfaces can reflect its color along their bevel edges without extra
  /// full-tree capture passes.
  static void reportNeighbor(
    BuildContext context,
    Object key,
    RenderBox box,
    BorderRadius radius,
    Color color,
  ) {
    final scope = context.getInheritedWidgetOfExactType<_SceneScope>();
    scope?.reportNeighbor?.call(key, box, radius, color);
  }

  /// Removes a previously reported sibling reflection entry on dispose or hide.
  static void removeNeighbor(BuildContext context, Object key) {
    final scope = context.getInheritedWidgetOfExactType<_SceneScope>();
    scope?.removeNeighbor?.call(key);
  }

  /// Returns a safe removal closure that may be invoked from [State.dispose]
  /// without looking up a deactivated [BuildContext].
  static void Function(Object key)? neighborRemoverOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_SceneScope>()?.removeNeighbor;

  /// Let nearby compatible button capsules share one optical field.
  /// Applies to a direct Flex or Wrap of two to five controls, optionally
  /// centered, padded or sized. The retained scene must cover the sampling
  /// margin. Unsupported arrangements continue to paint independently.
  final bool buttonCohesion;

  final Widget background;
  final Widget child;
  final LiquidSceneController? controller;
  final double? pixelRatio;

  /// Optional owner-declared identity of this scoped background. Supply
  /// both this and [contentGeneration] for numbered backdrop requests.
  final Object? sourceId;

  /// Owner-declared nonnegative content revision. Advance it whenever the
  /// source pixels change; keep revisions unique and increasing per identity.
  /// A controller invalidation without a new declaration revokes numbered
  /// freshness until a distinct generation is supplied.
  final int? contentGeneration;

  /// Upper bound on the area of each retained RGBA image, in pixels.
  /// The capture resolution is reduced when this budget or the conservative
  /// software dimension limit is exceeded. Not a total GPU memory budget.
  final int maxPixels;

  @override
  State<LiquidScene> createState() => _LiquidSceneState();
}

typedef LiquidSceneNeighbor = ({Rect rect, BorderRadius radius, Color color});

class _SceneNeighborStore {
  final entries = <Object, LiquidSceneNeighbor>{};
  int version = 0;
}

/// Internal immutable capture descriptor. Consumers retain their own handles.
class LiquidSceneFrame {
  const LiquidSceneFrame(
    this.image,
    this.logicalSize,
    this.boundary,
    this.geometryChanges,
    this._invalidateGeometry, {
    this.diagnosticCaptureGeneration,
    this.diagnosticCapturedPaintEpoch,
  }) : _capturePlan = null,
       _planReused = null,
       _contentRevisionAtCapture = null,
       _contentRevisionAtPublication = null,
       declaredSourceId = null,
       declaredSourceGeneration = null,
       captureRequestedAt = null,
       publishedAt = null,
       captureGeneration = null,
       _neighborStore = null;

  const LiquidSceneFrame._planned(
    this.image,
    this.logicalSize,
    this.boundary,
    this.geometryChanges,
    this._invalidateGeometry, {
    required this.diagnosticCaptureGeneration,
    required this.diagnosticCapturedPaintEpoch,
    required SceneFullCapturePlan plan,
    required bool reused,
    required this._contentRevisionAtCapture,
    required this._contentRevisionAtPublication,
    required this.declaredSourceId,
    required this.declaredSourceGeneration,
    required this.captureRequestedAt,
    required this.publishedAt,
    required this.captureGeneration,
    this._neighborStore,
  }) : _capturePlan = plan,
       _planReused = reused;
  final ui.Image image;
  final Size logicalSize;
  final RenderRepaintBoundary boundary;
  final Listenable? geometryChanges;
  final VoidCallback _invalidateGeometry;
  final _SceneNeighborStore? _neighborStore;

  /// Whether any colored sibling controls are registered in this scene for
  /// clear-glass rim mirror reflection.
  bool get hasNeighbors => _neighborStore?.entries.isNotEmpty ?? false;

  static final _neighborCaches = Expando<({int version, ui.Image image})>(
    'sceneNeighbors',
  );

  /// Returns a cached composite of [image] plus registered colored sibling
  /// silhouettes so clear glass rim reflections pick up adjacent button hues
  /// (e.g. Date Reel orange/purple presets, Button Group toolbar pills).
  ui.Image? imageWithNeighbors() {
    final store = _neighborStore;
    if (store == null || store.entries.isEmpty || logicalSize.isEmpty) {
      return null;
    }
    final cached = _neighborCaches[this];
    if (cached != null && cached.version == store.version) {
      return cached.image;
    }
    final w = image.width;
    final h = image.height;
    if (w <= 0 || h <= 0) return null;
    final sx = w / logicalSize.width;
    final sy = h / logicalSize.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    );
    canvas.drawImage(image, Offset.zero, Paint());
    canvas.scale(sx, sy);
    final paint = Paint()..isAntiAlias = true;
    for (final entry in store.entries.values) {
      paint.color = entry.color;
      canvas.drawRRect(entry.radius.toRRect(entry.rect), paint);
    }
    final picture = recorder.endRecording();
    ui.Image? built;
    try {
      built = picture.toImageSync(w, h);
    } catch (_) {
      return null;
    } finally {
      picture.dispose();
    }
    cached?.image.dispose();
    _neighborCaches[this] = (version: store.version, image: built);
    return built;
  }

  // Diagnostic-only identity of the successfully published capture and the
  // observed source boundary paint immediately before toImage was requested.
  // Neither is a display-frame number or a readback of GPU pixels.
  final int? diagnosticCaptureGeneration;
  final int? diagnosticCapturedPaintEpoch;
  final SceneFullCapturePlan? _capturePlan;
  final bool? _planReused;
  final int? _contentRevisionAtCapture;
  final int? _contentRevisionAtPublication;
  final Object? declaredSourceId;
  final int? declaredSourceGeneration;
  final DateTime? captureRequestedAt;
  final DateTime? publishedAt;
  final int? captureGeneration;
  int? get contentRevisionAtCapture => _contentRevisionAtCapture;

  static final _prefilterCaches = Expando<Map<int, ui.Image>>('scenePrefilter');
  static const _maxPrefilterEntries = 4;

  /// Lazily creates and caches a separable hardware-filtered Gaussian blur of
  /// this scene capture for [sigmaLogical] logical pixels. Disposed
  /// deterministically when the scene replaces or disposes this frame.
  ui.Image? prefilteredForSigma(double sigmaLogical) {
    if (!sigmaLogical.isFinite || sigmaLogical <= 0.01 || logicalSize.isEmpty) {
      return null;
    }
    final sx = image.width / logicalSize.width;
    final sy = image.height / logicalSize.height;
    final sigmaX = sigmaLogical * sx;
    final sigmaY = sigmaLogical * sy;
    final key = prefilterSigmaKey(sigmaX, sigmaY);
    var cache = _prefilterCaches[this];
    final existing = cache?[key];
    if (existing != null) return existing;
    final built = createPrefilteredBlurImage(image, sigmaX, sigmaY);
    if (built == null) return null;
    cache ??= <int, ui.Image>{};
    _prefilterCaches[this] = cache;
    if (cache.length >= _maxPrefilterEntries) {
      final oldestKey = cache.keys.first;
      cache.remove(oldestKey)?.dispose();
    }
    cache[key] = built;
    return built;
  }

  /// Disposes all cached prefiltered blur and neighbor composite images
  /// associated with this frame.
  void disposePrefiltered() {
    final neighbor = _neighborCaches[this];
    if (neighbor != null) {
      neighbor.image.dispose();
      _neighborCaches[this] = null;
    }
    final cache = _prefilterCaches[this];
    if (cache == null) return;
    for (final blurred in cache.values) {
      blurred.dispose();
    }
    cache.clear();
    _prefilterCaches[this] = null;
  }

  /// Internal scoped backdrop mapping. The actual capture plan establishes
  /// the scale; a rounded image width/height is not evidence of that scale.
  Rect? pixelRegionFor(Rect logical) {
    final plan = _capturePlan;
    if (plan == null ||
        plan.logicalSize != logicalSize ||
        !plan.acceptsImageSize(
          Size(image.width.toDouble(), image.height.toDouble()),
        )) {
      return null;
    }
    return plan.pixelRegionFor(logical);
  }

  /// Fixed-cardinality snapshot. No image, render object or sample history
  /// is retained by the diagnostics. Call outside the measured paint path.
  Map<String, Object?>? get diagnosticSourceWitness {
    if (!LiquidDiagnostics.enabled) return null;
    final source = boundary;
    if (source is! _RenderCaptureBoundary) return null;
    final region = source._lastDrawRegion;
    return {
      'captureGeneration': diagnosticCaptureGeneration,
      'capturedBoundaryPaintEpoch': diagnosticCapturedPaintEpoch,
      'observedBoundaryPaintEpoch': source._paintEpoch,
      'lastDrawCaptureGeneration': source._lastDrawGeneration,
      'lastDrawCapturedBoundaryPaintEpoch': source._lastDrawCapturedEpoch,
      'lastDrawObservedBoundaryPaintEpoch': source._lastDrawObservedEpoch,
      'lastDrawSourceRegionPixels': region == null
          ? null
          : [region.left, region.top, region.width, region.height],
      'sourceAgeFrames': null,
      'capturePlan': _capturePlan?.diagnosticSnapshot(),
      'capturePlanReused': _planReused,
      'declaredContentRevisionAtCapture': _contentRevisionAtCapture,
      'declaredContentRevisionAtPublication': _contentRevisionAtPublication,
      'ownerContentGeneration': declaredSourceGeneration,
      'captureRequestedAtUtc': captureRequestedAt?.toIso8601String(),
      'publishedAtUtc': publishedAt?.toIso8601String(),
      'publishedWithNewerDeclaredRevision': _contentRevisionAtCapture == null
          ? null
          : _contentRevisionAtCapture != _contentRevisionAtPublication,
      'scope': 'Source boundary paint and capture request epochs; actual optical draw recording, not GPU sampling or presented frame identity.',
    };
  }

  /// Called only after the scene renderer issues its actual optical draw
  /// with this descriptor's retained image and computed sampler region.
  void recordDiagnosticOpticalDraw(Rect region) {
    if (!LiquidDiagnostics.enabled) return;
    final source = boundary;
    final generation = diagnosticCaptureGeneration;
    final captured = diagnosticCapturedPaintEpoch;
    if (source is! _RenderCaptureBoundary) {
      LiquidDiagnostics.count(
        LiquidDiagnosticCounter.sceneDrawCaptureEpochUnknown,
      );
      return;
    }
    source._lastDrawGeneration = generation;
    source._lastDrawCapturedEpoch = captured;
    source._lastDrawObservedEpoch = source._paintEpoch;
    source._lastDrawRegion = region;
    if (generation == null ||
        captured == null ||
        captured <= 0 ||
        source._paintEpoch < captured) {
      LiquidDiagnostics.count(
        LiquidDiagnosticCounter.sceneDrawCaptureEpochUnknown,
      );
      return;
    }
    LiquidDiagnostics.count(
      source._paintEpoch == captured
          ? LiquidDiagnosticCounter.sceneDrawCaptureEpochEqual
          : LiquidDiagnosticCounter.sceneDrawCaptureEpochBehind,
    );
  }

  /// A retained ancestor transform changed during build. Request optical
  /// repaint before the next paint, without invalidating the source capture.
  /// The scene owns the signal across frame replacements, even without a
  /// caller-supplied controller.
  void invalidateGeometry() => _invalidateGeometry();

  static ValueListenable<LiquidSceneFrame?>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SceneScope>()?.frames;

  static ValueListenable<LiquidSceneDeclaration>? declarationOf(
    BuildContext context,
  ) => context.dependOnInheritedWidgetOfExactType<_SceneScope>()?.declaration;
}

/// Internal live declaration, separate from the retained image's identity.
/// The content revision is a local invalidation epoch, not a frame number.
@immutable
class LiquidSceneDeclaration {
  const LiquidSceneDeclaration(this.sourceId, this.generation, this.revision);

  final Object? sourceId;
  final int? generation;
  final int revision;
}

class _SceneScope extends InheritedWidget {
  const _SceneScope({
    required this.frames,
    required this.declaration,
    this.reportNeighbor,
    this.removeNeighbor,
    required super.child,
  });
  // The provider identity changes only at readiness/configuration boundaries.
  // Successive same-configuration captures notify render objects directly.
  final ValueListenable<LiquidSceneFrame?>? frames;
  final ValueListenable<LiquidSceneDeclaration> declaration;
  final void Function(
    Object key,
    RenderBox box,
    BorderRadius radius,
    Color color,
  )?
  reportNeighbor;
  final void Function(Object key)? removeNeighbor;
  @override
  bool updateShouldNotify(_SceneScope oldWidget) =>
      frames != oldWidget.frames || declaration != oldWidget.declaration;
}

/// A sliver may lay out a cache-extent child without ever painting it.
/// Capture only after the actual background boundary has painted, including
/// in release mode where debugNeedsPaint is not available.
class _CaptureBoundary extends SingleChildRenderObjectWidget {
  const _CaptureBoundary({super.key, required this.onPaint, super.child});
  final VoidCallback onPaint;

  @override
  _RenderCaptureBoundary createRenderObject(BuildContext context) =>
      _RenderCaptureBoundary(onPaint);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCaptureBoundary renderObject,
  ) {
    renderObject.onPaint = onPaint;
  }
}

class _RenderCaptureBoundary extends RenderRepaintBoundary {
  _RenderCaptureBoundary(this.onPaint);
  VoidCallback onPaint;
  bool _painted = false;
  // Per-boundary primitives only. A retained descendant can paint without
  // repainting this boundary; equality is deliberately not source freshness.
  int _paintEpoch = 0;
  int _captureGeneration = 0;
  int? _lastDrawGeneration, _lastDrawCapturedEpoch, _lastDrawObservedEpoch;
  Rect? _lastDrawRegion;

  bool get canCapture => _painted && layer != null;

  @override
  void markNeedsPaint() {
    _painted = false;
    super.markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    _painted = true;
    if (LiquidDiagnostics.enabled) {
      _paintEpoch++;
      LiquidDiagnostics.count(LiquidDiagnosticCounter.sceneSourceBoundaryPaint);
    }
    onPaint();
  }
}

class _SceneGeometrySignal extends ChangeNotifier {
  void signal() => notifyListeners();
}

class _LiquidSceneState extends State<LiquidScene> {
  final _background = GlobalKey();
  final _frames = ValueNotifier<LiquidSceneFrame?>(null);
  final _declaration = ValueNotifier(
    const LiquidSceneDeclaration(null, null, 0),
  );
  final _geometryChanges = _SceneGeometrySignal();
  final _neighborStore = _SceneNeighborStore();
  bool _neighborRepaintScheduled = false;

  // Reports arrive together after layout/paint. Publish each entry and cache
  // version immediately, but wake dependent renderers only once before the
  // next frame. Explicit geometry invalidation remains synchronous.
  void _scheduleNeighborRepaint() {
    if (_neighborRepaintScheduled) return;
    _neighborRepaintScheduled = true;
    scheduleMicrotask(() {
      _neighborRepaintScheduled = false;
      if (mounted) _notifyGeometry();
    });
  }

  void _reportNeighbor(
    Object key,
    RenderBox box,
    BorderRadius radius,
    Color color,
  ) {
    final boundary = _background.currentContext?.findRenderObject();
    if (boundary is! RenderBox ||
        !boundary.attached ||
        !boundary.hasSize ||
        !box.attached ||
        !box.hasSize ||
        boundary.owner != box.owner) {
      return;
    }
    final topLeft = boundary.globalToLocal(box.localToGlobal(Offset.zero));
    final bottomRight = boundary.globalToLocal(
      box.localToGlobal(box.size.bottomRight(Offset.zero)),
    );
    final rect = Rect.fromPoints(topLeft, bottomRight);
    if (!rect.isFinite || rect.isEmpty) return;
    final next = (rect: rect, radius: radius, color: color);
    final prev = _neighborStore.entries[key];
    if (prev != null &&
        (prev.rect.left - rect.left).abs() < 0.5 &&
        (prev.rect.top - rect.top).abs() < 0.5 &&
        (prev.rect.width - rect.width).abs() < 0.5 &&
        (prev.rect.height - rect.height).abs() < 0.5 &&
        prev.radius == radius &&
        prev.color == color) {
      return;
    }
    final wasEmpty = _neighborStore.entries.isEmpty;
    _neighborStore.entries[key] = next;
    _neighborStore.version++;
    _scheduleNeighborRepaint();
    if (wasEmpty && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _removeNeighbor(Object key) {
    if (_neighborStore.entries.remove(key) != null) {
      _neighborStore.version++;
      _scheduleNeighborRepaint();
    }
  }

  bool _scheduled = false;
  bool _capturing = false;
  bool _dirty = true;
  Size? _layoutSize;
  double? _ratio;
  int? _viewId;
  int _configuration = 0;
  int _frameConfiguration = -1;
  int _contentRevision = 0;
  int? _ownerGeneration;
  int? _highestOwnerGeneration;
  SceneFullCapturePlan? _capturePlan;

  @override
  void initState() {
    super.initState();
    _readOwnerGeneration();
    widget.controller?.addListener(_controllerInvalidated);
    widget.controller?._geometryChanges.addListener(_notifyGeometry);
    _invalidate();
  }

  void _readOwnerGeneration() {
    final generation = widget.contentGeneration;
    _ownerGeneration =
        widget.sourceId != null &&
            generation != null &&
            generation >= 0 &&
            (_highestOwnerGeneration == null ||
                generation > _highestOwnerGeneration!)
        ? generation
        : null;
    if (_ownerGeneration != null) _highestOwnerGeneration = _ownerGeneration;
  }

  void _controllerInvalidated() {
    // A notification without an owner-supplied revision cannot establish
    // which numbered content is captured next.
    _ownerGeneration = null;
    _invalidate();
  }

  void _notifyGeometry() {
    if (mounted) _geometryChanges.signal();
  }

  @override
  void didUpdateWidget(LiquidScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sourceChanged = oldWidget.sourceId != widget.sourceId;
    final generationChanged =
        oldWidget.contentGeneration != widget.contentGeneration;
    if (sourceChanged) _highestOwnerGeneration = null;
    if (sourceChanged || generationChanged) _readOwnerGeneration();
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_controllerInvalidated);
      oldWidget.controller?._geometryChanges.removeListener(_notifyGeometry);
      widget.controller?.addListener(_controllerInvalidated);
      widget.controller?._geometryChanges.addListener(_notifyGeometry);
    }
    if (sourceChanged ||
        oldWidget.controller != widget.controller ||
        oldWidget.pixelRatio != widget.pixelRatio ||
        oldWidget.maxPixels != widget.maxPixels) {
      _configuration++;
      _clearFrame();
      _invalidate();
    } else if (generationChanged || oldWidget.background != widget.background) {
      _invalidate();
    }
  }

  void _clearFrame() {
    final old = _frames.value;
    if (old == null) return;
    _frames.value = null;
    old.disposePrefiltered();
    old.image.dispose();
  }

  void _invalidate({bool declared = true}) {
    if (declared) {
      _contentRevision++;
      if (widget.sourceId != null || _declaration.value.sourceId != null) {
        _declaration.value = LiquidSceneDeclaration(
          widget.sourceId,
          _ownerGeneration,
          _contentRevision,
        );
      }
    }
    if (LiquidDiagnostics.enabled) {
      LiquidDiagnostics.count(LiquidDiagnosticCounter.captureInvalidation);
    }
    _dirty = true;
    if (_scheduled || _capturing || !mounted) {
      if (LiquidDiagnostics.enabled && mounted && (_scheduled || _capturing)) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.captureCoalesced);
      }
      return;
    }
    _scheduled = true;
    if (LiquidDiagnostics.enabled) {
      LiquidDiagnostics.count(LiquidDiagnosticCounter.captureScheduled);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && _dirty) _capture();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _capture() async {
    if (LiquidDiagnostics.enabled) {
      LiquidDiagnostics.count(LiquidDiagnosticCounter.captureAttempt);
    }
    final boundary = _background.currentContext?.findRenderObject();
    if (boundary is! _RenderCaptureBoundary ||
        !boundary.hasSize ||
        boundary.size.isEmpty ||
        !boundary.attached ||
        !boundary.canCapture) {
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.captureIneligible);
      }
      return;
    }
    final size = boundary.size;
    final configuration = _configuration;
    final requested = _ratio ?? 1;
    final previousPlan = _capturePlan;
    final reused =
        previousPlan != null &&
        previousPlan.matches(size, requested, widget.maxPixels);
    final plan = reused
        ? previousPlan
        : SceneFullCapturePlan.tryCreate(
            size,
            requested,
            maxPixels: widget.maxPixels,
          );
    if (plan == null) {
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.captureIneligible);
      }
      return;
    }
    _capturePlan = plan;
    final contentRevision = _contentRevision;
    final sourceId = widget.sourceId;
    final ownerGeneration = _ownerGeneration;
    _dirty = false;
    _capturing = true;
    final watch = Stopwatch()..start();
    final lifecycleSpan = LiquidDiagnostics.enabled
        ? LiquidDiagnostics.start()
        : null;
    if (LiquidDiagnostics.enabled) {
      LiquidDiagnostics.count(LiquidDiagnosticCounter.captureStarted);
    }
    ui.Image? next;
    try {
      // Capture after layout and paint, and never capture the foreground.
      final awaitSpan = LiquidDiagnostics.enabled
          ? LiquidDiagnostics.start()
          : null;
      final capturedPaintEpoch = LiquidDiagnostics.enabled
          ? boundary._paintEpoch
          : null;
      late final ui.Image captured;
      final captureRequestedAt = DateTime.now().toUtc();
      try {
        captured = await boundary.toImage(pixelRatio: plan.ratio);
        next = captured;
      } finally {
        if (LiquidDiagnostics.enabled) {
          LiquidDiagnostics.finish(
            LiquidDiagnosticTimer.captureToImageWall,
            awaitSpan,
          );
        }
      }
      if (!mounted) {
        if (LiquidDiagnostics.enabled) {
          LiquidDiagnostics.count(
            LiquidDiagnosticCounter.captureDiscardUnmounted,
          );
        }
        return;
      }
      // A resize while the capture was in flight cannot publish stale bounds.
      if (configuration != _configuration ||
          !identical(
            _background.currentContext?.findRenderObject(),
            boundary,
          ) ||
          !boundary.attached ||
          !boundary.hasSize ||
          boundary.size != size) {
        _dirty = true;
        if (LiquidDiagnostics.enabled) {
          LiquidDiagnostics.count(
            LiquidDiagnosticCounter.captureDiscardConfiguration,
          );
        }
        return;
      }
      // A tagged source's request must survive the asynchronous capture
      // without invalidation. Ordinary untagged scenes retain their existing
      // latency-tolerant publication behavior.
      if (sourceId != null && contentRevision != _contentRevision) {
        return;
      }
      if (!plan.acceptsImageSize(
        Size(captured.width.toDouble(), captured.height.toDouble()),
      )) {
        throw StateError(
          'LiquidScene capture differs from its allocation plan',
        );
      }
      final old = _frames.value;
      final captureGeneration = ++boundary._captureGeneration;
      final published = LiquidSceneFrame._planned(
        captured,
        size,
        boundary,
        _geometryChanges,
        _notifyGeometry,
        diagnosticCaptureGeneration: LiquidDiagnostics.enabled
            ? captureGeneration
            : null,
        diagnosticCapturedPaintEpoch: capturedPaintEpoch,
        plan: plan,
        reused: reused,
        contentRevisionAtCapture: contentRevision,
        contentRevisionAtPublication: _contentRevision,
        declaredSourceId: sourceId,
        declaredSourceGeneration: ownerGeneration,
        captureRequestedAt: captureRequestedAt,
        publishedAt: DateTime.now().toUtc(),
        captureGeneration: captureGeneration,
        neighborStore: _neighborStore,
      );
      _frameConfiguration = configuration;
      final controller = widget.controller;
      if (controller != null) {
        controller._captureCount++;
        controller._lastCaptureDuration = watch.elapsed;
        controller._capturePixelSize = Size(
          captured.width.toDouble(),
          captured.height.toDouble(),
        );
      }
      final publishedPixels = LiquidDiagnostics.enabled
          ? captured.width * captured.height
          : 0;
      final publishedWhileDirty = LiquidDiagnostics.enabled && _dirty;
      next = null; // provider now owns the captured handle
      _frames.value = published;
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.capturePublished);
        LiquidDiagnostics.count(
          LiquidDiagnosticCounter.capturePublishedPixels,
          publishedPixels,
        );
        if (publishedWhileDirty) {
          LiquidDiagnostics.count(
            LiquidDiagnosticCounter.capturePublishedWhileDirty,
          );
        }
      }
      // Attached consumers synchronously retain the new handle. Detached
      // consumers retain their own previous handle until reattachment.
      old?.disposePrefiltered();
      old?.image.dispose();
      if (old == null) setState(() {});
    } catch (error) {
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.captureFailed);
      }
      if (kDebugMode) debugPrint('LiquidScene capture failed: $error');
      // Do not spin on persistent capture failures. A new invalidation retries.
    } finally {
      next?.dispose();
      _capturing = false;
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.finish(
          LiquidDiagnosticTimer.captureLifecycleWall,
          lifecycleSpan,
        );
      }
      if (mounted && _dirty) {
        if (LiquidDiagnostics.enabled) {
          LiquidDiagnostics.count(LiquidDiagnosticCounter.captureReschedule);
        }
        _invalidate(declared: false);
      }
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_controllerInvalidated);
    widget.controller?._geometryChanges.removeListener(_notifyGeometry);
    _frames.value?.disposePrefiltered();
    _frames.value?.image.dispose();
    _frames.dispose();
    _declaration.dispose();
    _geometryChanges.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = View.of(context);
    final ratio =
        widget.pixelRatio ??
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        view.devicePixelRatio;
    if (_ratio != ratio || _viewId != view.viewId) {
      _ratio = ratio;
      _viewId = view.viewId;
      _configuration++;
      _clearFrame();
      _invalidate();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        assert(size.isFinite, 'LiquidScene needs bounded width and height.');
        if (_layoutSize != size) {
          _layoutSize = size;
          _configuration++;
          _clearFrame();
          _invalidate();
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            _CaptureBoundary(
              key: _background,
              onPaint: () {
                if (_dirty && !_scheduled && !_capturing) {
                  _invalidate(declared: false);
                }
              },
              child: widget.background,
            ),
            _SceneScope(
              declaration: _declaration,
              reportNeighbor: _reportNeighbor,
              removeNeighbor: _removeNeighbor,
              // Never use a previous-size image with the new coordinate space.
              frames:
                  _frames.value?.logicalSize == size &&
                      _frameConfiguration == _configuration
                  ? _frames
                  : null,
              child: LiquidAutoMergeHost.sceneChild(
                widget.child,
                enabled: widget.buttonCohesion,
              ),
            ),
          ],
        );
      },
    );
  }
}
