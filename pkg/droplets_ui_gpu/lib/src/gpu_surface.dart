import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

import 'gpu_atlas_scope.dart';
import 'gpu_renderer.dart';
import 'gpu_retry_gate.dart';

typedef _Request = ({
  int sourceRevision,
  Rect region,
  Size size,
  double dpr,
  ShapeBorder shape,
  LiquidMaterial material,
  LiquidQuality quality,
  TextDirection direction,
});

/// Opt-in, bounded, explicit-source GPU surface. It never captures the
/// compositor. While GPU work is pending, the current source is painted by
/// the portable LiquidSurface; stale GPU results are never displayed.
///
/// The requested logical [size] is constrained by the parent. GPU rendering
/// is used only for integral physical extents and supported rounded shapes.
/// The caller may dispose its source handle after this widget has received it,
/// but must provide a fresh immutable image for each changed source generation.
class LiquidGpuSurface extends StatefulWidget {
  const LiquidGpuSurface({
    super.key,
    required this.size,
    required this.child,
    this.source,
    this.shape = const StadiumBorder(),
    this.padding,
    this.material,
    this.quality,
    this.enabled = true,
    this.onGpuError,
  });

  final Size size;
  final Widget child;
  final LiquidImageSource? source;
  final ShapeBorder shape;
  final EdgeInsetsGeometry? padding;
  final LiquidMaterial? material;
  final LiquidQuality? quality;
  final bool enabled;

  /// Called asynchronously on actual load/import/render failure. The
  /// surface stays on the portable path until re-enabled or remounted.
  /// An unresolved native submission timeout requires remounting; enabling
  /// again cannot prove the previous command has completed.
  final void Function(Object error, StackTrace stack)? onGpuError;

  @override
  State<LiquidGpuSurface> createState() => _LiquidGpuSurfaceState();
}

class _LiquidGpuSurfaceState extends State<LiquidGpuSurface>
    implements LiquidGpuAtlasMember {
  ui.Image? _source;
  Rect? _region;
  int _sourceRevision = 0;
  int _generation = 0;
  int? _importedRevision;
  _Request? _desired;
  _Request? _publishedRequest;
  ui.Image? _published;
  LiquidGpuRenderer? _renderer;
  bool _scheduled = false;
  bool _running = false;
  final _retry = GpuRetryGate();
  LiquidGpuAtlasScopeController? _atlasController;
  LiquidGpuLensRequest? _atlasRequest;
  ui.Image? _atlasImage;
  Rect? _atlasTile;
  LiquidGpuLensRequest? _atlasPublishedRequest;
  int? _atlasPublishedRevision;
  int? _atlasPublishedGeneration;

  @override
  void initState() {
    super.initState();
    _replaceSource();
  }

  void _replaceSource() {
    final source = widget.source;
    final next = source?.image.clone();
    _source?.dispose();
    _source = next;
    _region = source?.region;
    _sourceRevision++;
  }

  @override
  void didUpdateWidget(LiquidGpuSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.source?.image;
    if (!identical(oldWidget.source?.image, next) &&
        !(next != null && (_source?.isCloneOf(next) ?? false))) {
      _replaceSource();
    } else {
      _region =
          widget.source?.rect ??
          (_source == null
              ? null
              : Rect.fromLTWH(
                  0,
                  0,
                  _source!.width.toDouble(),
                  _source!.height.toDouble(),
                ));
    }
    if (widget.enabled && !oldWidget.enabled) {
      _retry.reenable();
      // An active draw is allowed to finish. Its old generation cannot publish.
      _generation++;
      if (!_running) {
        _renderer?.close();
        _renderer = null;
        _importedRevision = null;
      }
    }
  }

  void _request(_Request? request) {
    if (_desired != request) {
      _desired = request;
      _generation++;
      if (_publishedRequest != request) {
        _published?.dispose();
        _published = null;
        _publishedRequest = null;
      }
      if (request == null && !_running) {
        _renderer?.close();
        _renderer = null;
        _importedRevision = null;
      }
    }
    if (request == null ||
        _retry.blocked ||
        _running ||
        _scheduled ||
        request == _publishedRequest) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) unawaited(_renderLatest());
    });
  }

  Future<void> _renderLatest() async {
    final request = _desired;
    if (!mounted ||
        request == null ||
        _retry.blocked ||
        _running ||
        request == _publishedRequest) {
      return;
    }
    final generation = _generation;
    final enableRevision = _retry.enableRevision;
    final source = _source?.clone();
    if (source == null) return;
    _running = true;
    ui.Image? result;
    var phase = GpuAttemptPhase.loading;
    try {
      final renderer = _renderer ??= await LiquidGpuRenderer.load();
      if (!mounted || generation != _generation) return;
      phase = GpuAttemptPhase.importing;
      if (_importedRevision != request.sourceRevision) {
        renderer.setSource(source);
        _importedRevision = request.sourceRevision;
      }
      phase = GpuAttemptPhase.rendering;
      result = await renderer.render(
        region: request.region,
        size: request.size,
        dpr: request.dpr,
        shape: request.shape,
        material: request.material,
        quality: request.quality,
        direction: request.direction,
      );
      if (!mounted || generation != _generation) return;
      final old = _published;
      setState(() {
        _published = result;
        _publishedRequest = request;
        result = null;
      });
      // RawImage clones its handle into RenderImage; old compositor storage
      // remains retained independently of this owner.
      old?.dispose();
    } catch (error, stack) {
      // Retire the failed adapter. Capability failures apply to the enable
      // session, not a source generation; an unresolved command timeout
      // must never trigger another submission from this widget.
      _renderer?.close();
      _renderer = null;
      _importedRevision = null;
      if (mounted &&
          _retry.recordFailure(
            phase: phase,
            enableRevision: enableRevision,
            currentGeneration: generation == _generation,
            timedOut: error is TimeoutException,
          )) {
        setState(() {});
        if (widget.enabled) widget.onGpuError?.call(error, stack);
      }
    } finally {
      source.dispose();
      result?.dispose();
      _running = false;
      if (!mounted || _retry.blocked || _desired == null) {
        _renderer?.close();
        _renderer = null;
        _importedRevision = null;
      }
      // A changed request arriving during work is represented only by the
      // latest generation. Rebuild schedules at most one follow-up draw.
      if (mounted && !_retry.blocked && generation != _generation) {
        setState(() {});
      }
    }
  }

  void _retireImage(ui.Image image) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      image.dispose();
    });
  }

  void _clearAtlasState() {
    final old = _atlasImage;
    _atlasImage = null;
    _atlasTile = null;
    _atlasPublishedRequest = null;
    _atlasPublishedRevision = null;
    _atlasPublishedGeneration = null;
    if (old != null) _retireImage(old);
  }

  @override
  void atlasPublish(
    ui.Image image,
    Rect tile,
    LiquidGpuLensRequest request,
    int sourceRevision,
    int generation,
  ) {
    final scope = _atlasController;
    if (!mounted ||
        scope == null ||
        scope.generation != generation ||
        scope.sourceRevision != sourceRevision ||
        _atlasRequest != request ||
        !widget.enabled ||
        !scope.enabled) {
      image.dispose();
      return;
    }
    final old = _atlasImage;
    setState(() {
      _atlasImage = image;
      _atlasTile = tile;
      _atlasPublishedRequest = request;
      _atlasPublishedRevision = sourceRevision;
      _atlasPublishedGeneration = generation;
    });
    old?.dispose();
  }

  @override
  void atlasClear() {
    final old = _atlasImage;
    _atlasImage = null;
    _atlasTile = null;
    _atlasPublishedRequest = null;
    _atlasPublishedRevision = null;
    _atlasPublishedGeneration = null;
    if (mounted) setState(() {});
    old?.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = LiquidTheme.of(context);
    final material = widget.material ?? theme.material;
    final quality = LiquidAdaptiveQuality.resolve(
      context,
      widget.quality ?? theme.quality,
    );
    final direction = Directionality.of(context);
    final media = MediaQuery.maybeOf(context);
    final dpr = media?.devicePixelRatio ?? View.of(context).devicePixelRatio;
    final atlasScope = LiquidGpuAtlasScopeController.maybeOf(context);
    return SizedBox.fromSize(
      size: widget.size,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final source = _source;
          final region = _region;
          var participating = false;
          LiquidGpuAtlasScopeController? controller;
          LiquidGpuLensRequest? lensRequest;
          Rect? lensRegion;
          if (atlasScope != null) {
            final scopeSource = atlasScope.sourceImage;
            final memberSource = widget.source;
            final compatible =
                memberSource == null ||
                atlasScope.sourceMatches(memberSource.image);
            final candidateRegion = memberSource?.rect ?? atlasScope.region;
            if (atlasScope.enabled &&
                atlasScope.hasValidSource &&
                scopeSource != null &&
                compatible &&
                dpr == atlasScope.activeDpr &&
                widget.enabled &&
                !_retry.blocked &&
                !(media?.highContrast ?? false) &&
                LiquidGpuRenderer.supportsRequest(
                  source: scopeSource,
                  region: candidateRegion,
                  size: size,
                  dpr: dpr,
                  shape: widget.shape,
                  material: material,
                  direction: direction,
                )) {
              participating = true;
              controller = atlasScope;
              lensRegion = candidateRegion;
              lensRequest = (
                region: candidateRegion,
                size: size,
                shape: widget.shape,
                material: material,
                quality: quality,
                direction: direction,
                viewportClamp: null,
              );
            }
          }
          if (participating) {
            final scope = controller!;
            final request = lensRequest!;
            if (_atlasController != null &&
                !identical(_atlasController, scope)) {
              _atlasController!.removeMember(this);
            }
            _atlasController = scope;
            _atlasRequest = request;
            scope.syncMember(this, request, dpr);
            _request(null);
            final published =
                _atlasImage != null &&
                _atlasPublishedRequest == request &&
                _atlasPublishedRevision == scope.sourceRevision &&
                _atlasPublishedGeneration == scope.generation;
            if (!published &&
                (_atlasImage != null ||
                    _atlasPublishedRequest != null ||
                    _atlasTile != null)) {
              _clearAtlasState();
            }
            final fallbackImage = source ?? scope.sourceImage!;
            final fallbackSource = LiquidImageSource(
              fallbackImage,
              rect: lensRegion,
            );
            final fallbackMode = widget.source == null
                ? LiquidRenderMode.fallback
                : LiquidRenderMode.explicit;
            return Stack(
              fit: StackFit.expand,
              children: [
                // Keep the foreground in the same element/slot across fallback
                // and GPU transitions, preserving focus, state, hit testing.
                IgnorePointer(
                  child: published
                      ? LiquidGpuFrame(
                          image: _atlasImage!,
                          tile: _atlasTile,
                          shape: widget.shape,
                          child: const SizedBox.expand(),
                        )
                      : LiquidSurface(
                          source: fallbackSource,
                          renderer: fallbackMode,
                          material: material,
                          quality: quality,
                          shape: widget.shape,
                          child: const SizedBox.expand(),
                        ),
                ),
                ClipPath(
                  clipper: ShapeBorderClipper(
                    shape: widget.shape,
                    textDirection: direction,
                  ),
                  child: Padding(
                    padding: widget.padding ?? EdgeInsets.zero,
                    child: widget.child,
                  ),
                ),
              ],
            );
          }
          if (_atlasController != null) {
            _atlasController!.removeMember(this);
            _atlasController = null;
          }
          _atlasRequest = null;
          if (_atlasImage != null ||
              _atlasPublishedRequest != null ||
              _atlasTile != null) {
            _clearAtlasState();
          }
          final eligible =
              widget.enabled &&
              !_retry.blocked &&
              !(media?.highContrast ?? false) &&
              source != null &&
              region != null &&
              LiquidGpuRenderer.supportsRequest(
                source: source,
                region: region,
                size: size,
                dpr: dpr,
                shape: widget.shape,
                material: material,
                direction: direction,
              );
          final request = eligible
              ? (
                  sourceRevision: _sourceRevision,
                  region: region,
                  size: size,
                  dpr: dpr,
                  shape: widget.shape,
                  material: material,
                  quality: quality,
                  direction: direction,
                )
              : null;
          _request(request);
          final frame = request != null && request == _publishedRequest
              ? _published
              : null;
          final fallbackSource = source == null
              ? null
              : LiquidImageSource(source, rect: region);
          // Do not silently opt into an enclosing LiquidScene or a live
          // optical compositor path when this explicit source is absent.
          final fallbackMode = fallbackSource?.isValid == true
              ? LiquidRenderMode.explicit
              : LiquidRenderMode.fallback;
          return Stack(
            fit: StackFit.expand,
            children: [
              // Keep the foreground in the same element/slot across fallback
              // and GPU transitions, preserving focus, state, hit testing.
              IgnorePointer(
                child: frame == null
                    ? LiquidSurface(
                        source: fallbackSource,
                        renderer: fallbackMode,
                        material: material,
                        quality: quality,
                        shape: widget.shape,
                        child: const SizedBox.expand(),
                      )
                    : ClipPath(
                        clipper: ShapeBorderClipper(
                          shape: widget.shape,
                          textDirection: direction,
                        ),
                        child: RawImage(
                          image: frame,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.low,
                        ),
                      ),
              ),
              ClipPath(
                clipper: ShapeBorderClipper(
                  shape: widget.shape,
                  textDirection: direction,
                ),
                child: Padding(
                  padding: widget.padding ?? EdgeInsets.zero,
                  child: widget.child,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _atlasController?.removeMember(this);
    _atlasController = null;
    _atlasRequest = null;
    _atlasImage?.dispose();
    _atlasImage = null;
    _atlasTile = null;
    _atlasPublishedRequest = null;
    _atlasPublishedRevision = null;
    _atlasPublishedGeneration = null;
    _generation++;
    _source?.dispose();
    _published?.dispose();
    if (!_running) _renderer?.close();
    super.dispose();
  }
}
