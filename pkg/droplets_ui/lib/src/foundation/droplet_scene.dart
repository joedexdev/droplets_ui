import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'droplet_auto_merge.dart';
import 'droplet_diagnostics.dart';
import 'droplet_prefilter.dart';
import 'droplet_scene_capture_plan.dart';
import 'droplet_scene_regional_capture.dart';

/// Invalidates the explicitly captured background, not the glass foreground.
/// Requests made during one capture are coalesced into one subsequent capture.
class DropletSceneController extends ChangeNotifier {
  /// For a numbered scene this also revokes the owner declaration. Supply
  /// the next generation on DropletScene to restore numbered freshness.
  void invalidate() => notifyListeners();

  final _geometryChanges = ChangeNotifier();

  /// Re-map surfaces when an ancestor moves a retained composited layer.
  /// This invalidates optical paint without capturing the background again.
  void invalidateGeometry() {
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(
        DropletDiagnosticCounter.sceneGeometryInvalidation,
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
/// [DropletSceneController.invalidate] when its pixels change.
/// The default constructor captures asynchronously. [DropletScene.painted]
/// records a decorative background directly for the current frame.
/// Ordinary standalone surfaces do not require a scene.
class DropletScene extends StatefulWidget {
  const DropletScene({
    super.key,
    required this.background,
    required this.child,
    this.buttonCohesion = true,
    this.regionalCapture = false,
    this.controller,
    this.pixelRatio,
    this.maxPixels = 4000000,
    this.sourceId,
    this.contentGeneration,
  }) : _painter = null,
       assert(pixelRatio == null || pixelRatio > 0),
       assert(maxPixels > 0),
       assert((sourceId == null) == (contentGeneration == null)),
       assert(contentGeneration == null || contentGeneration >= 0);

  /// Paint a decorative background once and share its pixels with all
  /// lenses in the same frame. No widget capture or GPU readback is needed.
  /// Matching frost profiles reuse the scene's prefilter on every backend.
  ///
  /// The painter must be self-contained. It paints into a fresh transparent
  /// canvas at the resolution allowed by [maxPixels] and [pixelRatio]. Its
  /// repaint notifications and [CustomPainter.shouldRepaint] control updates.
  /// Use the ordinary constructor for interactive or semantic backgrounds,
  /// or when painting needs access to previously drawn widgets.
  DropletScene.painted({
    super.key,
    required CustomPainter painter,
    required this.child,
    this.buttonCohesion = true,
    this.controller,
    this.pixelRatio,
    this.maxPixels = 4000000,
  }) : _painter = painter,
       background = CustomPaint(painter: painter),
       regionalCapture = false,
       sourceId = null,
       contentGeneration = null,
       assert(pixelRatio == null || pixelRatio > 0),
       assert(maxPixels > 0);

  final CustomPainter? _painter;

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

  /// Opt into fail-closed regional capture for the default async constructor.
  ///
  /// When `true`, captures and prefilter-blurs only the 16-pixel-aligned,
  /// 64-pixel-bucketed union of active [DropletSurface] optical reaches when
  /// that crop covers at most 75% of the scene. Automatically falls back to
  /// full-source capture if any legacy `DropletSceneFrame.maybeOf` consumer,
  /// sibling neighbor reflection, or unsupported bend/transform is present.
  ///
  /// Recommended for localized glass (bars, pills, floating cards) over
  /// frequently updating backgrounds. Keep `false` (the default) for static
  /// backgrounds with lenses moving widely across the scene. Always `false`
  /// on [DropletScene.painted].
  final bool regionalCapture;

  final Widget background;
  final Widget child;
  final DropletSceneController? controller;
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
  State<DropletScene> createState() => _DropletSceneState();
}

typedef DropletSceneNeighbor = ({Rect rect, BorderRadius radius, Color color});

class _SceneNeighborStore {
  final entries = <Object, DropletSceneNeighbor>{};
  int version = 0;
}

class _ScenePrefilterCache {
  _ScenePrefilterCache(this.maxBytes, this.maxEntries);

  final int maxBytes;
  final int maxEntries;

  /// Insertion order is recency order (least recently used first).
  final entries = <PrefilterKey, ({ui.Image image, int bytes})>{};
  int bytes = 0;
  ({PrefilterKey key, ui.Image image})? oversized;

  void dispose() {
    for (final entry in entries.values) {
      entry.image.dispose();
    }
    entries.clear();
    bytes = 0;
    oversized?.image.dispose();
    oversized = null;
  }
}

/// Internal test and benchmark override for fail-closed regional capture.
/// Full-source capture remains the default on [DropletScene].
class DropletSceneRegionalConfig extends InheritedWidget {
  const DropletSceneRegionalConfig({
    super.key,
    required this.enabled,
    this.bucketPixels = 32,
    required super.child,
  });

  final bool enabled;
  final int? bucketPixels;

  static DropletSceneRegionalConfig? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DropletSceneRegionalConfig>();

  @override
  bool updateShouldNotify(DropletSceneRegionalConfig oldWidget) =>
      enabled != oldWidget.enabled || bucketPixels != oldWidget.bucketPixels;
}

/// Internal demand registry owned by [DropletScene]. Every attached
/// `_RenderScenePaint` must report a valid [SceneCaptureDemand] before
/// regional capture is permitted; unknown demands or legacy
/// [DropletSceneFrame.maybeOf] callers fail closed to full-source capture.
final class DropletSceneDemandRegistry {
  DropletSceneDemandRegistry({
    required this._getBoundary,
    required this._onCoverageRecapture,
    required this._onLegacyCaller,
    required this._onDemandReported,
  });

  final RenderRepaintBoundary? Function() _getBoundary;
  final VoidCallback _onCoverageRecapture;
  final VoidCallback _onLegacyCaller;
  final VoidCallback _onDemandReported;
  final Map<Object, SceneCaptureDemand?> _surfaceDemands = {};
  final Set<Element> _legacyElements = {};

  RenderRepaintBoundary? get boundary => _getBoundary();

  void attach(Object token) {
    _surfaceDemands[token] = null;
  }

  void report(Object token, SceneCaptureDemand? demand) {
    final prev = _surfaceDemands[token];
    _surfaceDemands[token] = demand;
    if (prev == null && demand != null) {
      _onDemandReported();
    }
  }

  void detach(Object token) {
    _surfaceDemands.remove(token);
  }

  void registerLegacy(BuildContext context) {
    if (context is Element) {
      final added = _legacyElements.add(context);
      if (added) _onLegacyCaller();
    }
  }

  void requestCoverageRecapture() => _onCoverageRecapture();

  bool get hasLegacyCallers {
    _legacyElements.removeWhere((element) => !element.mounted);
    return _legacyElements.isNotEmpty;
  }

  bool get hasAnySurface => _surfaceDemands.isNotEmpty;

  List<SceneCaptureDemand>? collectCompleteDemands() {
    if (_surfaceDemands.isEmpty) return null;
    final out = <SceneCaptureDemand>[];
    for (final demand in _surfaceDemands.values) {
      if (demand == null) return null;
      out.add(demand);
    }
    return out;
  }
}

/// Internal immutable capture descriptor. Consumers retain their own handles.
class DropletSceneFrame {
  const DropletSceneFrame(
    this.image,
    this.logicalSize,
    this.boundary,
    this.geometryChanges,
    this._invalidateGeometry, {
    this.diagnosticCaptureGeneration,
    this.diagnosticCapturedPaintEpoch,
    this.prefilterCacheBytes = defaultPrefilterCacheBytes,
  }) : _capturePlan = null,
       _regionalPlan = null,
       _regionalBucketPixels = null,
       _planReused = null,
       _contentRevisionAtCapture = null,
       _contentRevisionAtPublication = null,
       declaredSourceId = null,
       declaredSourceGeneration = null,
       captureRequestedAt = null,
       publishedAt = null,
       captureGeneration = null,
       _neighborStore = null;

  const DropletSceneFrame._planned(
    this.image,
    this.logicalSize,
    this.boundary,
    this.geometryChanges,
    this._invalidateGeometry, {
    required this.diagnosticCaptureGeneration,
    required this.diagnosticCapturedPaintEpoch,
    required SceneFullCapturePlan plan,
    this._regionalPlan,
    this._regionalBucketPixels,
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
       _planReused = reused,
       prefilterCacheBytes = defaultPrefilterCacheBytes;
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
  final SceneRegionalCapturePlan? _regionalPlan;
  final int? _regionalBucketPixels;
  final bool? _planReused;
  final int? _contentRevisionAtCapture;
  final int? _contentRevisionAtPublication;
  final Object? declaredSourceId;
  final int? declaredSourceGeneration;
  final DateTime? captureRequestedAt;
  final DateTime? publishedAt;
  final int? captureGeneration;
  int? get contentRevisionAtCapture => _contentRevisionAtCapture;
  bool get isRegional => _regionalPlan != null;
  Rect? get regionalPixelCrop => _regionalPlan?.pixelCrop;

  static const int defaultPrefilterCacheBytes = 8 * 1024 * 1024;
  static const _maxPrefilterEntries = 8;
  final int prefilterCacheBytes;
  static final _prefilterCaches = Expando<_ScenePrefilterCache>(
    'scenePrefilter',
  );

  /// Lazily creates and caches a separable hardware-filtered Gaussian blur of
  /// this scene capture for [sigmaLogical] logical pixels. Disposed
  /// deterministically when the scene replaces or disposes this frame.
  ///
  /// The regular cache is bounded by both entry count and RGBA bytes. A single
  /// entry larger than [prefilterCacheBytes] is kept in a dedicated slot so it
  /// can be reused without evicting the smaller working set on every request.
  ui.Image? prefilteredForSigma(double sigmaLogical, {double gamma = 1}) {
    if (!gamma.isFinite ||
        gamma <= 0 ||
        !sigmaLogical.isFinite ||
        sigmaLogical <= 0.01 ||
        logicalSize.isEmpty) {
      return null;
    }
    final regional = _regionalPlan;
    final sx = regional != null
        ? regional.grid.ratio
        : image.width / logicalSize.width;
    final sy = regional != null
        ? regional.grid.ratio
        : image.height / logicalSize.height;
    final sigmaX = sigmaLogical * sx;
    final sigmaY = sigmaLogical * sy;
    final key = prefilterSigmaKey(sigmaX, sigmaY, gamma: gamma);
    var cache = _prefilterCaches[this];
    final existing = cache?.entries.remove(key);
    if (existing != null) {
      // Refresh recency so the least recently used entry stays first.
      cache!.entries[key] = existing;
      return existing.image;
    }
    if (cache?.oversized?.key == key) return cache!.oversized!.image;

    final extent = prefilteredBlurExtent(
      image.width,
      image.height,
      sigmaX,
      sigmaY,
    );
    if (extent == null) return null;
    cache ??= _ScenePrefilterCache(prefilterCacheBytes, _maxPrefilterEntries);
    _prefilterCaches[this] = cache;

    if (extent.bytes > cache.maxBytes) {
      final built = createPrefilteredBlurImage(
        image,
        sigmaX,
        sigmaY,
        gamma: gamma,
      );
      if (built == null) return null;
      // Replacing only the oversized slot preserves the regular working set
      // instead of thrashing it with an entry that can never fit the budget.
      cache.oversized?.image.dispose();
      cache.oversized = (key: key, image: built);
      return built;
    }

    // Evict before allocating so the live cache plus the new target stays
    // close to the byte budget even under pressure.
    while (cache.entries.isNotEmpty &&
        (cache.entries.length >= cache.maxEntries ||
            cache.bytes + extent.bytes > cache.maxBytes)) {
      final oldestKey = cache.entries.keys.first;
      final oldest = cache.entries.remove(oldestKey)!;
      cache.bytes -= oldest.bytes;
      oldest.image.dispose();
    }
    final built = createPrefilteredBlurImage(
      image,
      sigmaX,
      sigmaY,
      gamma: gamma,
    );
    if (built == null) return null;
    cache.entries[key] = (image: built, bytes: extent.bytes);
    cache.bytes += extent.bytes;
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
    cache.dispose();
    _prefilterCaches[this] = null;
  }

  /// Internal scoped backdrop mapping. The actual capture plan establishes
  /// the scale; a rounded image width/height is not evidence of that scale.
  Rect? pixelRegionFor(Rect logical) {
    final regional = _regionalPlan;
    if (regional != null) {
      if (regional.grid.logicalSize != logicalSize ||
          !regional.matchesImageSize(
            Size(image.width.toDouble(), image.height.toDouble()),
          ) ||
          !logical.isFinite ||
          logical.isEmpty) {
        return null;
      }
      final ratio = regional.grid.ratio;
      final crop = regional.pixelCrop;
      final mapped = Rect.fromLTRB(
        logical.left * ratio - crop.left,
        logical.top * ratio - crop.top,
        logical.right * ratio - crop.left,
        logical.bottom * ratio - crop.top,
      );
      if (!mapped.isFinite ||
          mapped.isEmpty ||
          mapped.left < 0 ||
          mapped.top < 0 ||
          mapped.right > image.width ||
          mapped.bottom > image.height) {
        return null;
      }
      return mapped;
    }
    final plan = _capturePlan;
    if (plan == null ||
        plan.logicalSize != logicalSize ||
        !plan.acceptsImageSize(
          Size(image.width.toDouble(), image.height.toDouble()),
        )) {
      return null;
    }
    // Painted backgrounds fill the whole texture, including the fractional
    // row or column rounded up by the allocation plan.
    if (captureGeneration == null) {
      if (plan.pixelRegionFor(logical) == null) return null;
      final x = image.width / logicalSize.width;
      final y = image.height / logicalSize.height;
      return Rect.fromLTRB(
        logical.left * x,
        logical.top * y,
        logical.right * x,
        logical.bottom * y,
      );
    }
    return plan.pixelRegionFor(logical);
  }

  /// Returns the mapped region inside this regional frame if the crop covers
  /// [demand]'s complete optical sampling reach; returns null otherwise.
  Rect? regionForDemand(SceneCaptureDemand demand) =>
      _regionalPlan?.regionFor(demand);

  Map<String, Object?>? _capturePlanSnapshot() {
    final regional = _regionalPlan;
    if (regional == null) return _capturePlan?.diagnosticSnapshot();
    final crop = regional.pixelCrop;
    final grid = regional.grid;
    final cropPixels = regional.pixelCount;
    final fullPixels = (grid.pixelSize.width * grid.pixelSize.height).toInt();
    return {
      'kind': 'regional',
      'regionalCaptureEnabled': true,
      'requestedRatio': _capturePlan?.requestedRatio ?? grid.ratio,
      'captureRatio': grid.ratio,
      'logicalSize': [logicalSize.width, logicalSize.height],
      'plannedPixelSize': [crop.width, crop.height],
      'pixelCrop': [crop.left, crop.top, crop.right, crop.bottom],
      'fullGridPixelSize': [grid.pixelSize.width, grid.pixelSize.height],
      'areaFraction': fullPixels == 0 ? null : cropPixels / fullPixels,
      'estimatedRgbaBytes': cropPixels * SceneFullCapturePlan.rgbaBytesPerPixel,
      'bucketPixels': _regionalBucketPixels,
    };
  }

  /// Fixed-cardinality snapshot. No image, render object or sample history
  /// is retained by the diagnostics. Call outside the measured paint path.
  Map<String, Object?>? get diagnosticSourceWitness {
    if (!DropletDiagnostics.enabled) return null;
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
      'capturePlan': _capturePlanSnapshot(),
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
    if (!DropletDiagnostics.enabled) return;
    final source = boundary;
    final generation = diagnosticCaptureGeneration;
    final captured = diagnosticCapturedPaintEpoch;
    if (source is! _RenderCaptureBoundary) {
      DropletDiagnostics.count(
        DropletDiagnosticCounter.sceneDrawCaptureEpochUnknown,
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
      DropletDiagnostics.count(
        DropletDiagnosticCounter.sceneDrawCaptureEpochUnknown,
      );
      return;
    }
    DropletDiagnostics.count(
      source._paintEpoch == captured
          ? DropletDiagnosticCounter.sceneDrawCaptureEpochEqual
          : DropletDiagnosticCounter.sceneDrawCaptureEpochBehind,
    );
  }

  /// A retained ancestor transform changed during build. Request optical
  /// repaint before the next paint, without invalidating the source capture.
  /// The scene owns the signal across frame replacements, even without a
  /// caller-supplied controller.
  void invalidateGeometry() => _invalidateGeometry();

  static ValueListenable<DropletSceneFrame?>? maybeOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_SceneScope>();
    scope?.registry?.registerLegacy(context);
    return scope?.frames;
  }

  /// Internal subscription for `_DropletSurfaceState` so it reports demands
  /// without marking itself as a legacy caller that disables regional capture.
  static ({
    ValueListenable<DropletSceneFrame?>? frames,
    DropletSceneDemandRegistry? registry,
  })?
  subscribeSurface(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_SceneScope>();
    if (scope == null) return null;
    return (frames: scope.frames, registry: scope.registry);
  }

  static ValueListenable<DropletSceneDeclaration>? declarationOf(
    BuildContext context,
  ) => context.dependOnInheritedWidgetOfExactType<_SceneScope>()?.declaration;
}

/// Internal live declaration, separate from the retained image's identity.
/// The content revision is a local invalidation epoch, not a frame number.
@immutable
class DropletSceneDeclaration {
  const DropletSceneDeclaration(this.sourceId, this.generation, this.revision);

  final Object? sourceId;
  final int? generation;
  final int revision;
}

class _SceneScope extends InheritedWidget {
  const _SceneScope({
    required this.frames,
    required this.declaration,
    this.registry,
    this.reportNeighbor,
    this.removeNeighbor,
    required super.child,
  });
  // The provider identity changes only at readiness/configuration boundaries.
  // Successive same-configuration captures notify render objects directly.
  final ValueListenable<DropletSceneFrame?>? frames;
  final ValueListenable<DropletSceneDeclaration> declaration;
  final DropletSceneDemandRegistry? registry;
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
      frames != oldWidget.frames ||
      declaration != oldWidget.declaration ||
      registry != oldWidget.registry;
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
    if (DropletDiagnostics.enabled) {
      _paintEpoch++;
      DropletDiagnostics.count(
        DropletDiagnosticCounter.sceneSourceBoundaryPaint,
      );
    }
    onPaint();
  }
}

class _SceneGeometrySignal extends ChangeNotifier {
  void signal() => notifyListeners();
}

class _DropletSceneState extends State<DropletScene> {
  final _background = GlobalKey();
  final _frames = ValueNotifier<DropletSceneFrame?>(null);
  final _declaration = ValueNotifier(
    const DropletSceneDeclaration(null, null, 0),
  );
  final _geometryChanges = _SceneGeometrySignal();
  final _neighborStore = _SceneNeighborStore();
  late final _demandRegistry = DropletSceneDemandRegistry(
    getBoundary: () {
      final ro = _background.currentContext?.findRenderObject();
      return ro is RenderRepaintBoundary ? ro : null;
    },
    onCoverageRecapture: () {
      if (mounted && widget._painter == null) _invalidate(declared: false);
    },
    onLegacyCaller: () {
      if (mounted &&
          widget._painter == null &&
          (_frames.value?.isRegional ?? false)) {
        _invalidate(declared: false);
      }
    },
    onDemandReported: _maybeUpgradeToRegional,
  );
  static const _defaultRegionalBucketPixels = 64;
  bool _neighborRepaintScheduled = false;
  bool _regionalEnabled = false;
  int? _regionalBucketPixels = _defaultRegionalBucketPixels;
  int _consecutiveRegionalMisses = 0;

  void _maybeUpgradeToRegional() {
    if (!mounted ||
        widget._painter != null ||
        !_regionalEnabled ||
        _consecutiveRegionalMisses >= 2 ||
        _dirty ||
        _capturing ||
        _scheduled ||
        _neighborStore.entries.isNotEmpty ||
        _demandRegistry.hasLegacyCallers) {
      return;
    }
    final current = _frames.value;
    if (current == null || current.isRegional) return;
    final size = _layoutSize;
    final fullPlan = _capturePlan;
    if (size == null || fullPlan == null) return;
    final demands = _demandRegistry.collectCompleteDemands();
    if (demands == null) return;
    final grid = SceneCaptureGrid.tryCreate(
      size,
      fullPlan.ratio,
      maxPixels: widget.maxPixels,
    );
    if (grid == null) return;
    final plan = SceneRegionalCapturePlan.tryCreate(
      grid,
      demands,
      bucketPixels: _regionalBucketPixels,
    );
    if (plan == null) return;
    _invalidate(declared: false);
  }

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
      if (_frames.value?.isRegional ?? false) _invalidate(declared: false);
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
    widget._painter?.addListener(_requestPaint);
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

  // Rebuild just the image when an animation ticks. Foreground render
  // objects already subscribe to the published frame for paint changes.
  ValueNotifier<int>? _paintTicks;

  void _requestPaint() {
    if (_dirty) return;
    _dirty = true;
    _paintTicks?.value++;
  }

  void _controllerInvalidated() {
    if (widget._painter != null) {
      _requestPaint();
      return;
    }
    // A notification without an owner-supplied revision cannot establish
    // which numbered content is captured next.
    _ownerGeneration = null;
    _invalidate();
  }

  void _notifyGeometry() {
    if (mounted) _geometryChanges.signal();
  }

  @override
  void didUpdateWidget(DropletScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget._painter;
    final painter = widget._painter;
    if (!identical(previous, painter)) {
      previous?.removeListener(_requestPaint);
      painter?.addListener(_requestPaint);
    }
    final sourceChanged =
        oldWidget.sourceId != widget.sourceId ||
        (previous == null) != (painter == null);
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
    } else if (painter != null && previous != null) {
      if (painter != previous &&
          (painter.runtimeType != previous.runtimeType ||
              painter.shouldRepaint(previous))) {
        _dirty = true;
      }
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
        _declaration.value = DropletSceneDeclaration(
          widget.sourceId,
          _ownerGeneration,
          _contentRevision,
        );
      }
    }
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.captureInvalidation);
    }
    _dirty = true;
    if (widget._painter != null) return;
    if (_scheduled || _capturing || !mounted) {
      if (DropletDiagnostics.enabled && mounted && (_scheduled || _capturing)) {
        DropletDiagnostics.count(DropletDiagnosticCounter.captureCoalesced);
      }
      return;
    }
    _scheduled = true;
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.captureScheduled);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && _dirty && widget._painter == null) _capture();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _capture() async {
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.captureAttempt);
    }
    final boundary = _background.currentContext?.findRenderObject();
    if (boundary is! _RenderCaptureBoundary ||
        !boundary.hasSize ||
        boundary.size.isEmpty ||
        !boundary.attached ||
        !boundary.canCapture) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.captureIneligible);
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
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.captureIneligible);
      }
      return;
    }
    _capturePlan = plan;
    final contentRevision = _contentRevision;
    final sourceId = widget.sourceId;
    final ownerGeneration = _ownerGeneration;
    SceneRegionalCapturePlan? regionalPlan;
    // ignore: invalid_use_of_protected_member
    final rawLayer = boundary.layer;
    if (_regionalEnabled &&
        rawLayer is OffsetLayer &&
        _consecutiveRegionalMisses < 2 &&
        !_demandRegistry.hasLegacyCallers &&
        _neighborStore.entries.isEmpty) {
      final demands = _demandRegistry.collectCompleteDemands();
      if (demands != null) {
        final grid = SceneCaptureGrid.tryCreate(
          size,
          plan.ratio,
          maxPixels: widget.maxPixels,
        );
        if (grid != null) {
          regionalPlan = SceneRegionalCapturePlan.tryCreate(
            grid,
            demands,
            bucketPixels: _regionalBucketPixels,
          );
        }
        // Coverage-only recapture already satisfied by the published crop.
        final existing = _frames.value;
        if (regionalPlan != null &&
            existing != null &&
            existing._regionalPlan != null &&
            existing._contentRevisionAtCapture == contentRevision &&
            _frameConfiguration == configuration &&
            existing._regionalPlan.grid.matches(regionalPlan.grid) &&
            existing._regionalPlan.covers(demands)) {
          _dirty = false;
          return;
        }
      }
    }
    _dirty = false;
    _capturing = true;
    final watch = Stopwatch()..start();
    final lifecycleSpan = DropletDiagnostics.enabled
        ? DropletDiagnostics.start()
        : null;
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.captureStarted);
    }
    ui.Image? next;
    try {
      // Capture after layout and paint, and never capture the foreground.
      final awaitSpan = DropletDiagnostics.enabled
          ? DropletDiagnostics.start()
          : null;
      final capturedPaintEpoch = DropletDiagnostics.enabled
          ? boundary._paintEpoch
          : null;
      late final ui.Image captured;
      final captureRequestedAt = DateTime.now().toUtc();
      try {
        captured = regionalPlan != null
            ? await captureOffsetLayerRegion(
                rawLayer as OffsetLayer,
                regionalPlan,
              )
            : await boundary.toImage(pixelRatio: plan.ratio);
        next = captured;
      } finally {
        if (DropletDiagnostics.enabled) {
          DropletDiagnostics.finish(
            DropletDiagnosticTimer.captureToImageWall,
            awaitSpan,
          );
        }
      }
      if (!mounted) {
        if (DropletDiagnostics.enabled) {
          DropletDiagnostics.count(
            DropletDiagnosticCounter.captureDiscardUnmounted,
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
        if (DropletDiagnostics.enabled) {
          DropletDiagnostics.count(
            DropletDiagnosticCounter.captureDiscardConfiguration,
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
      final imageSize = Size(
        captured.width.toDouble(),
        captured.height.toDouble(),
      );
      if (regionalPlan != null) {
        if (!regionalPlan.matchesImageSize(imageSize)) {
          throw StateError(
            'DropletScene regional capture differs from its crop plan',
          );
        }
        final currentDemands = _demandRegistry.collectCompleteDemands();
        if (currentDemands == null ||
            _demandRegistry.hasLegacyCallers ||
            _neighborStore.entries.isNotEmpty ||
            !regionalPlan.covers(currentDemands)) {
          _consecutiveRegionalMisses++;
          _dirty = true;
          return;
        }
      } else if (!plan.acceptsImageSize(imageSize)) {
        throw StateError(
          'DropletScene capture differs from its allocation plan',
        );
      }
      _consecutiveRegionalMisses = 0;
      final old = _frames.value;
      final captureGeneration = ++boundary._captureGeneration;
      final published = DropletSceneFrame._planned(
        captured,
        size,
        boundary,
        _geometryChanges,
        _notifyGeometry,
        diagnosticCaptureGeneration: DropletDiagnostics.enabled
            ? captureGeneration
            : null,
        diagnosticCapturedPaintEpoch: capturedPaintEpoch,
        plan: plan,
        regionalPlan: regionalPlan,
        regionalBucketPixels: regionalPlan == null
            ? null
            : _regionalBucketPixels,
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
      final publishedPixels = DropletDiagnostics.enabled
          ? captured.width * captured.height
          : 0;
      final publishedWhileDirty = DropletDiagnostics.enabled && _dirty;
      next = null; // provider now owns the captured handle
      _frames.value = published;
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.capturePublished);
        DropletDiagnostics.count(
          DropletDiagnosticCounter.capturePublishedPixels,
          publishedPixels,
        );
        if (publishedWhileDirty) {
          DropletDiagnostics.count(
            DropletDiagnosticCounter.capturePublishedWhileDirty,
          );
        }
      }
      // Attached consumers synchronously retain the new handle. Detached
      // consumers retain their own previous handle until reattachment.
      old?.disposePrefiltered();
      old?.image.dispose();
      if (old == null) setState(() {});
    } catch (error) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.captureFailed);
      }
      if (kDebugMode) debugPrint('DropletScene capture failed: $error');
      // Do not spin on persistent capture failures. A new invalidation retries.
    } finally {
      next?.dispose();
      _capturing = false;
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.finish(
          DropletDiagnosticTimer.captureLifecycleWall,
          lifecycleSpan,
        );
      }
      if (mounted && _dirty) {
        if (DropletDiagnostics.enabled) {
          DropletDiagnostics.count(DropletDiagnosticCounter.captureReschedule);
        }
        _invalidate(declared: false);
      }
    }
  }

  // Built under the background boundary, before its foreground sibling.
  // Every consumer clones the published handle synchronously. Only the last
  // source notification before this build needs a picture.
  Widget _paintSource(BuildContext context) {
    final size = _layoutSize!;
    if (size.isEmpty) return const SizedBox.shrink();
    if (_dirty || _frames.value == null) {
      final requested = _ratio!;
      final previous = _capturePlan;
      final reuse =
          previous != null &&
          previous.matches(size, requested, widget.maxPixels);
      final plan = reuse
          ? previous
          : SceneFullCapturePlan.tryCreate(
              size,
              requested,
              maxPixels: widget.maxPixels,
            );
      if (plan == null) return widget.background;
      _capturePlan = plan;
      final boundary = context
          .findAncestorRenderObjectOfType<_RenderCaptureBoundary>()!;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(
          plan.pixelSize.width / size.width,
          plan.pixelSize.height / size.height,
        );
      try {
        widget._painter!.paint(canvas, size);
      } catch (_) {
        recorder.endRecording().dispose();
        rethrow;
      }
      final picture = recorder.endRecording();
      final ui.Image image;
      try {
        image = picture.toImageSync(
          plan.pixelSize.width.toInt(),
          plan.pixelSize.height.toInt(),
        );
      } finally {
        picture.dispose();
      }
      final old = _frames.value;
      _dirty = false;
      _frameConfiguration = _configuration;
      _frames.value = DropletSceneFrame._planned(
        image,
        size,
        boundary,
        _geometryChanges,
        _notifyGeometry,
        diagnosticCaptureGeneration: null,
        diagnosticCapturedPaintEpoch: null,
        plan: plan,
        reused: reuse,
        contentRevisionAtCapture: null,
        contentRevisionAtPublication: null,
        declaredSourceId: null,
        declaredSourceGeneration: null,
        captureRequestedAt: null,
        publishedAt: DateTime.now().toUtc(),
        captureGeneration: null,
        neighborStore: _neighborStore,
      );
      old?.disposePrefiltered();
      old?.image.dispose();
    }
    return RawImage(
      image: _frames.value!.image,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.low,
    );
  }

  @override
  void dispose() {
    widget._painter?.removeListener(_requestPaint);
    _paintTicks?.dispose();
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
    final regional = DropletSceneRegionalConfig.maybeOf(context);
    final nextRegionalEnabled =
        widget._painter == null &&
        (regional?.enabled ?? widget.regionalCapture);
    final nextRegionalBucket = regional != null
        ? regional.bucketPixels
        : _defaultRegionalBucketPixels;
    if (_regionalEnabled != nextRegionalEnabled ||
        _regionalBucketPixels != nextRegionalBucket) {
      _regionalEnabled = nextRegionalEnabled;
      _regionalBucketPixels = nextRegionalBucket;
      _consecutiveRegionalMisses = 0;
      _configuration++;
      _clearFrame();
      _invalidate();
    }
    if (_ratio != ratio || _viewId != view.viewId) {
      _ratio = ratio;
      _viewId = view.viewId;
      _consecutiveRegionalMisses = 0;
      _configuration++;
      _clearFrame();
      _invalidate();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        assert(size.isFinite, 'DropletScene needs bounded width and height.');
        if (_layoutSize != size) {
          _layoutSize = size;
          _consecutiveRegionalMisses = 0;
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
              child: widget._painter == null
                  ? widget.background
                  : ListenableBuilder(
                      listenable: _paintTicks ??= ValueNotifier(0),
                      builder: (context, _) => _paintSource(context),
                    ),
            ),
            _SceneScope(
              declaration: _declaration,
              // Default full-source scenes never consult the regional demand
              // registry; avoid per-paint demand compute and map writes until
              // regional capture is actually enabled.
              registry: widget._painter == null && _regionalEnabled
                  ? _demandRegistry
                  : null,
              reportNeighbor: _reportNeighbor,
              removeNeighbor: _removeNeighbor,
              // Never use a previous-size image with the new coordinate space.
              frames:
                  widget._painter != null ||
                      _frames.value?.logicalSize == size &&
                          _frameConfiguration == _configuration
                  ? _frames
                  : null,
              child: DropletAutoMergeHost.sceneChild(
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
