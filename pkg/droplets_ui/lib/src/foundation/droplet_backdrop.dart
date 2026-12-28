import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import 'droplet_adaptive_quality.dart';
import 'droplet_material.dart';
import 'droplet_scene.dart';
import 'droplet_source.dart';
import 'droplet_surface.dart';

/// Freshness refers to content generations supplied by the source owner,
/// never to display frames or GPU completion.
enum DropletBackdropFreshness {
  current,
  allowPreviousGeneration,
  allowUnverifiedRetained,
}

enum DropletBackdropKind { local, retained, scene, compositor }

enum DropletBackdropAvailability {
  available,
  invalidRequest,
  sourceMismatch,
  viewMismatch,
  unsupportedAncestry,
  invalidMapping,
  insufficientCoverage,
  unavailableScene,
  unsupportedCompositor,
  unverifiedCompositorCoverage,
  freshnessUnavailable,
  layoutMismatch,
}

enum DropletBackdropActualFreshness {
  declaredCurrentGeneration,
  declaredPreviousGeneration,
  unverifiedRetained,
  compositorAtPaint,
}

enum DropletBackdropOwnership { callerImage, sceneImage, implicitCompositor }

/// A bounded request in the source's declared logical coordinate system.
/// Output size is fixed. For a compositor source outputBounds must begin at
/// the local origin; the engine resolves actual placement during composition.
/// Input bounds optionally require additional sampling
/// coverage, but do not themselves change the shader's sampling kernel.
/// The view constraint is checked against the actual Flutter view. Arbitrary
/// composition ancestry is not implemented by this scoped adapter.
@immutable
final class DropletBackdropRequest {
  const DropletBackdropRequest({
    required this.sourceId,
    required this.outputBounds,
    this.inputBounds,
    this.contentGeneration,
    this.freshness = DropletBackdropFreshness.current,
    this.quality = DropletQuality.auto,
    this.viewId,
    this.compositionAncestry = const [],
  });

  final Object sourceId;
  final Rect outputBounds;
  final Rect? inputBounds;
  final int? contentGeneration;
  final DropletBackdropFreshness freshness;
  final DropletQuality quality;
  final int? viewId;
  final List<Object> compositionAncestry;
}

/// A source descriptor, not a texture acquisition promise.
///
/// Image sources borrow the owner's handle; keep it alive while the
/// descriptor is in use. The actual DropletSurface takes its own image clone.
/// The logical coverage maps to the supplied image region, not the whole
/// view. Generation and capture time are declarations by the source owner.
sealed class DropletBackdropSource {
  const DropletBackdropSource._(this.id);

  const factory DropletBackdropSource.local({
    required Object id,
    required DropletImageSource image,
    required Rect coverage,
    required int contentGeneration,
  }) = _LocalBackdrop;

  const factory DropletBackdropSource.retained({
    required Object id,
    required DropletImageSource image,
    required Rect coverage,
    required int contentGeneration,
    DateTime? capturedAt,
  }) = _RetainedBackdrop;

  /// Reads the nearest existing DropletScene's published capture. The caller
  /// declares the output/input bounds in that scene's logical coordinates.
  /// A numbered request requires the scene's matching owner declaration.
  /// An untagged scene is available only with unverified retained freshness.
  const factory DropletBackdropSource.scene({required Object id}) =
      _SceneBackdrop;

  /// Requests actual shader-filter input at composition time. No ui.Image
  /// exists for this binding and exact sample coverage is not observable.
  const factory DropletBackdropSource.compositor({required Object id}) =
      _CompositorBackdrop;

  final Object id;
  DropletBackdropKind get kind;
}

sealed class _ImageBackdrop extends DropletBackdropSource {
  const _ImageBackdrop({
    required Object id,
    required this.image,
    required this.coverage,
    required this.contentGeneration,
    this.capturedAt,
  }) : super._(id);

  final DropletImageSource image;
  final Rect coverage;
  final int contentGeneration;
  final DateTime? capturedAt;
}

final class _LocalBackdrop extends _ImageBackdrop {
  const _LocalBackdrop({
    required super.id,
    required super.image,
    required super.coverage,
    required super.contentGeneration,
  });

  @override
  DropletBackdropKind get kind => DropletBackdropKind.local;
}

final class _RetainedBackdrop extends _ImageBackdrop {
  const _RetainedBackdrop({
    required super.id,
    required super.image,
    required super.coverage,
    required super.contentGeneration,
    super.capturedAt,
  });

  @override
  DropletBackdropKind get kind => DropletBackdropKind.retained;
}

final class _SceneBackdrop extends DropletBackdropSource {
  const _SceneBackdrop({required Object id}) : super._(id);

  @override
  DropletBackdropKind get kind => DropletBackdropKind.scene;
}

final class _CompositorBackdrop extends DropletBackdropSource {
  const _CompositorBackdrop({required Object id}) : super._(id);

  @override
  DropletBackdropKind get kind => DropletBackdropKind.compositor;
}

/// Source-selection result, not a report that a shader was successfully
/// loaded, a particular GPU pass executed, or a frame presented. Pixel
/// coverage and generation are unknown for implicit compositor input.
@immutable
final class DropletBackdropResult {
  const DropletBackdropResult._({
    required this.sourceId,
    required this.kind,
    required this.availability,
    required this.supportsCompositor,
    required this.requestedQuality,
    required this.viewId,
    this.selectedQuality,
    this.actualFreshness,
    this.ownership,
    this.coverage,
    this.pixelRegion,
    this.contentGeneration,
    this.capturedAt,
    this.sceneDiagnosticCaptureGeneration,
    this.sceneCaptureGeneration,
    this.sceneCaptureRequestedAt,
    this.scenePublishedAt,
    this.imageColorSpace,
  });

  final Object sourceId;
  final DropletBackdropKind kind;
  final DropletBackdropAvailability availability;
  final bool supportsCompositor;
  final DropletQuality requestedQuality;
  final int viewId;
  final DropletQuality? selectedQuality;
  final DropletBackdropActualFreshness? actualFreshness;
  final DropletBackdropOwnership? ownership;
  final Rect? coverage;
  final Rect? pixelRegion;
  final int? contentGeneration;
  final DateTime? capturedAt;

  /// Actual image color space reported by dart:ui; absent for a compositor.
  final ui.ColorSpace? imageColorSpace;

  /// Optional diagnostic capture sequence, not the requested content
  /// generation. Never used to infer current content or display-frame age.
  final int? sceneDiagnosticCaptureGeneration;

  /// Successful capture sequence within the scene boundary's lifetime.
  /// Independent of diagnostic instrumentation and content generations.
  final int? sceneCaptureGeneration;

  /// Wall-clock UTC time immediately before requesting the scene image.
  /// This is not the raster completion or display presentation time.
  final DateTime? sceneCaptureRequestedAt;

  /// Wall-clock UTC time at successful publication of the retained image.
  final DateTime? scenePublishedAt;

  bool get isAvailable => availability == DropletBackdropAvailability.available;
}

typedef DropletBackdropBuilder = Widget Function(
  BuildContext context,
  DropletBackdropResult result,
  Widget child,
);

/// Resolves a scoped source request and paints via the existing DropletSurface
/// renderer. An unavailable request paints no optical background; the child
/// remains present and the required builder receives the rejection reason.
/// A successful source selection may still use DropletSurface's normal shader
/// loading, high-contrast or renderer fallback. No source result claims
/// optical fidelity or GPU/presentation success.
///
/// Keep the output size fixed and update the declared mapping when the
/// surface moves. The passive optical layer never owns the child's gestures
/// or semantics. Foreground layout does not depend on source availability.
class DropletBackdrop extends StatelessWidget {
  const DropletBackdrop({
    super.key,
    required this.source,
    required this.request,
    required this.child,
    this.shape = const StadiumBorder(),
    this.material,
    required this.builder,
  });

  final DropletBackdropSource source;
  final DropletBackdropRequest request;
  final Widget child;
  final ShapeBorder shape;
  final DropletMaterial? material;
  final DropletBackdropBuilder builder;

  @override
  Widget build(BuildContext context) {
    final size = request.outputBounds.size;
    // Invalid output bounds cannot define a layout; still report the
    // rejection and preserve the foreground under normal parent constraints.
    if (!_valid(request.outputBounds)) {
      final result = _resolve(context, null, null);
      return builder(context, result.result, child);
    }
    final frames = source is _SceneBackdrop
        ? DropletSceneFrame.maybeOf(context)
        : null;
    final declaration = source is _SceneBackdrop
        ? DropletSceneFrame.declarationOf(context)
        : null;
    return SizedBox.fromSize(
      size: size,
      child: LayoutBuilder(
        builder: (context, constraints) {
          Widget render(
            BuildContext context,
            DropletSceneFrame? frame,
            DropletSceneDeclaration? declared,
          ) {
            final binding = _resolve(
              context,
              frame,
              declared,
              layoutMatches: constraints.biggest == size,
            );
            final result = binding.result;
            final surface = Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: !result.isAvailable
                        ? const SizedBox.expand()
                        : DropletSurface(
                            source: binding.image,
                            renderer:
                                source.kind == DropletBackdropKind.compositor
                                ? DropletRenderMode.backdrop
                                : DropletRenderMode.explicit,
                            quality: request.quality,
                            material: material,
                            shape: shape,
                            child: const SizedBox.expand(),
                          ),
                  ),
                ),
                child,
              ],
            );
            return builder(context, result, surface);
          }

          // Keep the same subtree structure as scene readiness changes.
          // A builder reads the currently published frame at build time.
          // DropletSurface clones its handle synchronously when installed.
          return _BackdropFrameBuilder(
            frames: frames,
            declaration: declaration,
            builder: render,
          );
        },
      ),
    );
  }

  _Binding _resolve(
    BuildContext context,
    DropletSceneFrame? frame,
    DropletSceneDeclaration? declaration, {
    bool layoutMatches = true,
  }) {
    final view = View.of(context);
    final supports = DropletCapabilities.supportsBackdrop;
    final selectedQuality = DropletAdaptiveQuality.resolve(
      context,
      request.quality,
    );
    DropletBackdropResult result(
      DropletBackdropAvailability status, {
      DropletBackdropActualFreshness? freshness,
      DropletBackdropOwnership? ownership,
      Rect? coverage,
      Rect? region,
      int? generation,
      DateTime? capturedAt,
      int? sceneGeneration,
      int? sceneCaptureGeneration,
      DateTime? sceneCaptureRequestedAt,
      DateTime? scenePublishedAt,
      ui.ColorSpace? imageColorSpace,
    }) => DropletBackdropResult._(
      sourceId: source.id,
      kind: source.kind,
      availability: status,
      supportsCompositor: supports,
      requestedQuality: request.quality,
      viewId: view.viewId,
      selectedQuality: status == DropletBackdropAvailability.available
          ? selectedQuality
          : null,
      actualFreshness: freshness,
      ownership: ownership,
      coverage: coverage,
      pixelRegion: region,
      contentGeneration: generation,
      capturedAt: capturedAt,
      sceneDiagnosticCaptureGeneration: sceneGeneration,
      sceneCaptureGeneration: sceneCaptureGeneration,
      sceneCaptureRequestedAt: sceneCaptureRequestedAt,
      scenePublishedAt: scenePublishedAt,
      imageColorSpace: imageColorSpace,
    );

    _Binding fail(DropletBackdropAvailability reason) =>
        (result: result(reason), image: null);
    final output = request.outputBounds;
    final input = request.inputBounds ?? output;
    final wantedGeneration = request.contentGeneration;
    if (!_valid(output) ||
        !_valid(input) ||
        !_contains(input, output) ||
        (wantedGeneration != null && wantedGeneration < 0)) {
      return fail(DropletBackdropAvailability.invalidRequest);
    }
    if (source.id != request.sourceId) {
      return fail(DropletBackdropAvailability.sourceMismatch);
    }
    if (request.viewId != null && request.viewId != view.viewId) {
      return fail(DropletBackdropAvailability.viewMismatch);
    }
    if (request.compositionAncestry.isNotEmpty) {
      return fail(DropletBackdropAvailability.unsupportedAncestry);
    }
    if (!layoutMatches) return fail(DropletBackdropAvailability.layoutMismatch);

    switch (source) {
      case _CompositorBackdrop():
        if (!supports) {
          return fail(DropletBackdropAvailability.unsupportedCompositor);
        }
        if (output.topLeft != Offset.zero) {
          return fail(DropletBackdropAvailability.invalidMapping);
        }
        // There is no actual pixel coverage or generation token at this
        // boundary. Do not promise extra sample support or a numbered frame.
        if (request.inputBounds != null) {
          return fail(DropletBackdropAvailability.unverifiedCompositorCoverage);
        }
        if (wantedGeneration != null) {
          return fail(DropletBackdropAvailability.freshnessUnavailable);
        }
        return (
          result: result(
            DropletBackdropAvailability.available,
            freshness: DropletBackdropActualFreshness.compositorAtPaint,
            ownership: DropletBackdropOwnership.implicitCompositor,
          ),
          image: null,
        );

      case _ImageBackdrop imageSource:
        final generation = imageSource.contentGeneration;
        if (generation < 0 ||
            !_valid(imageSource.coverage) ||
            !imageSource.image.isValid) {
          return fail(DropletBackdropAvailability.invalidMapping);
        }
        final freshness = imageSource is _LocalBackdrop
            ? (generation == wantedGeneration
                  ? DropletBackdropActualFreshness.declaredCurrentGeneration
                  : null)
            : _declaredFreshness(
                generation,
                wantedGeneration,
                request.freshness,
              );
        if (freshness == null) {
          return fail(DropletBackdropAvailability.freshnessUnavailable);
        }
        if (!_contains(imageSource.coverage, input)) {
          return fail(DropletBackdropAvailability.insufficientCoverage);
        }
        final region = _map(
          output,
          imageSource.coverage,
          imageSource.image.region,
        );
        final mapped = DropletImageSource(
          imageSource.image.image,
          rect: region,
        );
        if (!mapped.isValid) {
          return fail(DropletBackdropAvailability.invalidMapping);
        }
        return (
          result: result(
            DropletBackdropAvailability.available,
            freshness: freshness,
            ownership: DropletBackdropOwnership.callerImage,
            coverage: imageSource.coverage,
            region: region,
            generation: generation,
            capturedAt: imageSource.capturedAt,
            imageColorSpace: imageSource.image.image.colorSpace,
          ),
          image: mapped,
        );

      case _SceneBackdrop():
        final declaredId = declaration?.sourceId;
        if (declaredId != null && declaredId != source.id) {
          return fail(DropletBackdropAvailability.sourceMismatch);
        }
        final unverified =
            request.freshness ==
                DropletBackdropFreshness.allowUnverifiedRetained &&
            wantedGeneration == null;
        // A consumer must request the latest owner-declared revision.
        // Asking for a stale revision cannot relabel an old image current.
        if (!unverified &&
            (declaredId == null ||
                wantedGeneration == null ||
                declaration?.generation != wantedGeneration)) {
          return fail(DropletBackdropAvailability.freshnessUnavailable);
        }
        if (frame == null ||
            !frame.boundary.attached ||
            !frame.boundary.hasSize ||
            frame.boundary.size != frame.logicalSize) {
          return fail(DropletBackdropAvailability.unavailableScene);
        }
        final actualGeneration = frame.declaredSourceGeneration;
        final sameSource =
            declaredId != null && frame.declaredSourceId == declaredId;
        final DropletBackdropActualFreshness? freshness;
        if (unverified) {
          freshness = DropletBackdropActualFreshness.unverifiedRetained;
        } else if (!sameSource || actualGeneration == null) {
          freshness = null;
        } else if (actualGeneration == wantedGeneration &&
            frame.contentRevisionAtCapture == declaration?.revision) {
          freshness = DropletBackdropActualFreshness.declaredCurrentGeneration;
        } else if (request.freshness ==
                DropletBackdropFreshness.allowPreviousGeneration &&
            actualGeneration == wantedGeneration! - 1) {
          freshness = DropletBackdropActualFreshness.declaredPreviousGeneration;
        } else {
          freshness = null;
        }
        if (freshness == null) {
          return fail(DropletBackdropAvailability.freshnessUnavailable);
        }
        final coverage = Offset.zero & frame.logicalSize;
        if (!_valid(coverage)) {
          return fail(DropletBackdropAvailability.invalidMapping);
        }
        if (!_contains(coverage, input)) {
          return fail(DropletBackdropAvailability.insufficientCoverage);
        }
        // toImage uses the plan's uniform scale, then rounds its allocation
        // outward. Mapping through the ceiled width/height instead would
        // stretch fractional source content into padding texels.
        final region = frame.pixelRegionFor(output);
        if (region == null || frame.pixelRegionFor(input) == null) {
          return fail(DropletBackdropAvailability.invalidMapping);
        }
        final mapped = DropletImageSource(frame.image, rect: region);
        if (!mapped.isValid) {
          return fail(DropletBackdropAvailability.invalidMapping);
        }
        return (
          result: result(
            DropletBackdropAvailability.available,
            freshness: freshness,
            ownership: DropletBackdropOwnership.sceneImage,
            coverage: coverage,
            region: region,
            generation: sameSource ? actualGeneration : null,
            sceneGeneration: frame.diagnosticCaptureGeneration,
            sceneCaptureGeneration: frame.captureGeneration,
            sceneCaptureRequestedAt: frame.captureRequestedAt,
            scenePublishedAt: frame.publishedAt,
            imageColorSpace: frame.image.colorSpace,
          ),
          image: mapped,
        );
    }
  }
}

typedef _Binding = ({DropletBackdropResult result, DropletImageSource? image});

bool _valid(Rect rect) => rect.isFinite && !rect.isEmpty;

bool _contains(Rect outer, Rect inner) =>
    inner.left >= outer.left &&
    inner.top >= outer.top &&
    inner.right <= outer.right &&
    inner.bottom <= outer.bottom;

Rect _map(Rect output, Rect coverage, Rect pixels) => Rect.fromLTRB(
  pixels.left + (output.left - coverage.left) / coverage.width * pixels.width,
  pixels.top + (output.top - coverage.top) / coverage.height * pixels.height,
  pixels.left + (output.right - coverage.left) / coverage.width * pixels.width,
  pixels.top + (output.bottom - coverage.top) / coverage.height * pixels.height,
);

DropletBackdropActualFreshness? _declaredFreshness(
  int actual,
  int? wanted,
  DropletBackdropFreshness policy,
) {
  if (wanted == actual) {
    return DropletBackdropActualFreshness.declaredCurrentGeneration;
  }
  if (wanted != null && actual > wanted) return null;
  if (policy == DropletBackdropFreshness.allowPreviousGeneration &&
      wanted != null &&
      actual == wanted - 1) {
    return DropletBackdropActualFreshness.declaredPreviousGeneration;
  }
  if (policy == DropletBackdropFreshness.allowUnverifiedRetained &&
      wanted == null) {
    return DropletBackdropActualFreshness.unverifiedRetained;
  }
  return null;
}

/// Preserve the child slot when a scene's inherited readiness scope changes.
/// Unlike a raw borrowed image in a callback, no frame handle is returned to
/// the caller; the existing surface owns its cloned handle.
class _BackdropFrameBuilder extends StatefulWidget {
  const _BackdropFrameBuilder({
    required this.frames,
    required this.declaration,
    required this.builder,
  });

  final ValueListenable<DropletSceneFrame?>? frames;
  final ValueListenable<DropletSceneDeclaration>? declaration;
  final Widget Function(
    BuildContext,
    DropletSceneFrame?,
    DropletSceneDeclaration?,
  )
  builder;

  @override
  State<_BackdropFrameBuilder> createState() => _BackdropFrameBuilderState();
}

class _BackdropFrameBuilderState extends State<_BackdropFrameBuilder> {
  bool _refreshScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.frames?.addListener(_changed);
    widget.declaration?.addListener(_changed);
  }

  @override
  void didUpdateWidget(_BackdropFrameBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frames != widget.frames) {
      oldWidget.frames?.removeListener(_changed);
      widget.frames?.addListener(_changed);
    }
    if (oldWidget.declaration != widget.declaration) {
      oldWidget.declaration?.removeListener(_changed);
      widget.declaration?.addListener(_changed);
    }
  }

  void _changed() {
    // A declaration can change during ancestor layout or a paint callback.
    // Rebuild against the latest declaration on the next legal frame.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_refreshScheduled) return;
      _refreshScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _refreshScheduled = false;
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.frames?.removeListener(_changed);
    widget.declaration?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.frames?.value, widget.declaration?.value);
}
