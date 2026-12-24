import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'liquid_diagnostics.dart';

/// Invalidates the explicitly captured background, not the glass foreground.
/// Requests made during one capture are coalesced into one subsequent capture.
class LiquidSceneController extends ChangeNotifier {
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
/// background must call [LiquidSceneController.invalidate] when its pixels
/// change. Capture is asynchronous; this is not a live compositor filter.
/// Ordinary standalone surfaces do not require a scene.
class LiquidScene extends StatefulWidget {
  const LiquidScene({
    super.key,
    required this.background,
    required this.child,
    this.controller,
    this.pixelRatio,
    this.maxPixels = 4000000,
  }) : assert(pixelRatio == null || pixelRatio > 0),
       assert(maxPixels > 0);

  final Widget background;
  final Widget child;
  final LiquidSceneController? controller;
  final double? pixelRatio;

  /// Upper bound on the dimensions of each retained RGBA image, in pixels.
  /// The capture resolution is reduced explicitly when the budget is exceeded.
  final int maxPixels;

  @override
  State<LiquidScene> createState() => _LiquidSceneState();
}

/// Internal immutable capture descriptor. Consumers retain their own handles.
class LiquidSceneFrame {
  const LiquidSceneFrame(
    this.image,
    this.logicalSize,
    this.boundary,
    this.geometryChanges,
  );
  final ui.Image image;
  final Size logicalSize;
  final RenderRepaintBoundary boundary;
  final Listenable? geometryChanges;

  static ValueListenable<LiquidSceneFrame?>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SceneScope>()?.frames;
}

class _SceneScope extends InheritedWidget {
  const _SceneScope({required this.frames, required super.child});
  // The provider identity changes only at readiness/configuration boundaries.
  // Successive same-configuration captures notify render objects directly.
  final ValueListenable<LiquidSceneFrame?>? frames;
  @override
  bool updateShouldNotify(_SceneScope oldWidget) => frames != oldWidget.frames;
}

class _LiquidSceneState extends State<LiquidScene> {
  final _background = GlobalKey();
  final _frames = ValueNotifier<LiquidSceneFrame?>(null);
  bool _scheduled = false;
  bool _capturing = false;
  bool _dirty = true;
  Size? _layoutSize;
  double? _ratio;
  int _configuration = 0;
  int _frameConfiguration = -1;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_invalidate);
    _invalidate();
  }

  @override
  void didUpdateWidget(LiquidScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_invalidate);
      widget.controller?.addListener(_invalidate);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.pixelRatio != widget.pixelRatio ||
        oldWidget.maxPixels != widget.maxPixels) {
      _configuration++;
      _clearFrame();
      _invalidate();
    } else if (oldWidget.background != widget.background) {
      _invalidate();
    }
  }

  void _clearFrame() {
    final old = _frames.value;
    if (old == null) return;
    _frames.value = null;
    old.image.dispose();
  }

  void _invalidate() {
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
    if (boundary is! RenderRepaintBoundary ||
        !boundary.hasSize ||
        boundary.size.isEmpty ||
        !boundary.attached) {
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.captureIneligible);
      }
      return;
    }
    final size = boundary.size;
    final configuration = _configuration;
    final requested = _ratio ?? 1;
    if (!requested.isFinite || requested <= 0) {
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.captureIneligible);
      }
      return;
    }
    final candidate = math.min(
      requested,
      math.sqrt(widget.maxPixels / (size.width * size.height)),
    );
    // toImage rounds dimensions up. Keep even the rounded allocation within
    // the configured budget, including non-integral logical dimensions.
    final width = math.max(1, (size.width * candidate).floor());
    final height = math.max(1, (size.height * candidate).floor());
    final ratio = math.min(
      candidate,
      math.min(width / size.width, height / size.height),
    );
    if (!ratio.isFinite || ratio <= 0) {
      if (LiquidDiagnostics.enabled) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.captureIneligible);
      }
      return;
    }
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
      late final ui.Image captured;
      try {
        captured = await boundary.toImage(pixelRatio: ratio);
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
      if (captured.width * captured.height > widget.maxPixels) {
        throw StateError('LiquidScene capture exceeded its pixel budget');
      }
      final old = _frames.value;
      final published = LiquidSceneFrame(
        captured,
        size,
        boundary,
        widget.controller?._geometryChanges,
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
        _invalidate();
      }
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_invalidate);
    _frames.value?.image.dispose();
    _frames.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio =
        widget.pixelRatio ??
        MediaQuery.maybeOf(context)?.devicePixelRatio ??
        View.of(context).devicePixelRatio;
    if (_ratio != ratio) {
      _ratio = ratio;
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
            RepaintBoundary(key: _background, child: widget.background),
            _SceneScope(
              // Never use a previous-size image with the new coordinate space.
              frames:
                  _frames.value?.logicalSize == size &&
                      _frameConfiguration == _configuration
                  ? _frames
                  : null,
              child: widget.child,
            ),
          ],
        );
      },
    );
  }
}
