import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_gather_surface.dart';
import 'droplet_page_optics.dart';
import 'droplet_page_optics_controller.dart';
import 'droplet_source.dart';
import 'droplet_sweep_origin.dart';
import 'droplet_sweep_surface.dart';
import 'droplet_sweep_textures.dart';

/// Scoped host for page-level optical Gather ripples and Sweep waves.
///
/// Place [DropletPageOpticsHost] around whichever surface should warp and
/// ripple — around the root viewport for full-page effects, or around a
/// specific parent container/card for scoped surface ripples. Controls and
/// scopes (such as [DropletToastScope] and [DropletActionButton]) resolve either
/// the nearest host (`root: false`) or the outermost host (`root: true`).
class DropletPageOpticsHost extends StatefulWidget {
  const DropletPageOpticsHost({
    super.key,
    required this.child,
    this.enabled = true,
    this.motion,
  });

  final Widget child;
  final bool enabled;
  final DropletMotion? motion;

  /// Returns the nearest enclosing [DropletPageOpticsHostState], or the
  /// outermost host in the tree when [root] is true.
  static DropletPageOpticsHostState? maybeOf(
    BuildContext context, {
    bool root = false,
  }) {
    if (!root) {
      return context
          .dependOnInheritedWidgetOfExactType<_DropletPageOpticsScope>()
          ?.state;
    }
    DropletPageOpticsHostState? outermost;
    context.visitAncestorElements((element) {
      if (element.widget is _DropletPageOpticsScope) {
        outermost = (element.widget as _DropletPageOpticsScope).state;
      }
      return true;
    });
    return outermost;
  }

  /// Returns the enclosing [DropletPageOpticsHostState], throwing if none is
  /// mounted above [context].
  static DropletPageOpticsHostState of(
    BuildContext context, {
    bool root = false,
  }) {
    final host = maybeOf(context, root: root);
    if (host == null) {
      throw FlutterError.fromParts(<DiagnosticsNode>[
        ErrorSummary('No DropletPageOpticsHost found in context.'),
        ErrorDescription(
          'Wrap the target page or parent container in a DropletPageOpticsHost '
          'to enable page-level Gather ripples and Sweep waves.',
        ),
      ]);
    }
    return host;
  }

  @override
  State<DropletPageOpticsHost> createState() => DropletPageOpticsHostState();
}

class DropletPageOpticsHostState extends State<DropletPageOpticsHost>
    with TickerProviderStateMixin {
  final _boundaryKey = GlobalKey();

  // Standalone gather state (e.g. toast ripples).
  final _gather = PageGatherController();
  late final Ticker _gatherTicker;
  ui.Image? _gatherImage;
  int _gatherGen = 0;
  Size _hostSize = Size.zero;

  // Sweep state (work -> 1500ms gather -> 175ms strike -> turn -> wave).
  final _sweep = PageSweepController();
  late final Ticker _sweepTicker;
  ui.Image? _sweepOldImage;
  RenderSweepOrigin? _keptOrigin;
  Object? _keptResetKey;
  VoidCallback? _finishCancelledTurn;
  PageSweepTextures? _sweepTextures;
  PageSweepPreparation? _sweepPrep;
  List<Color>? _sweepPalette;
  Duration _sweepElapsed = Duration.zero;
  Duration? _sweepClockOffset;
  Duration _sweepTickLast = Duration.zero;
  bool _sweepTurning = false;
  int _sweepGen = 0;

  bool get isSweeping => _sweep.active;
  bool get isGathering => _gather.active;

  bool get _reduced {
    final motion = widget.motion ?? DropletTheme.maybeOf(context)?.motion;
    return !widget.enabled ||
        (motion != null && !motion.enabled) ||
        dropletSystemReducedMotion(context);
  }

  @override
  void initState() {
    super.initState();
    _gatherTicker = createTicker(_onGatherTick);
    _sweepTicker = createTicker(_onSweepTick);
    // Warm up page optics shader programs asynchronously so first trigger has
    // zero cold-compile stall.
    unawaited(DropletGatherSurface.precache());
    unawaited(DropletSweepSurface.precache());
    unawaited(PageSweepTextures.precache());
  }

  @override
  void dispose() {
    _cancelGather(notify: false);
    _cancelSweep(notify: false);
    _gather.dispose();
    _sweep.dispose();
    _gatherTicker.dispose();
    _sweepTicker.dispose();
    super.dispose();
  }

  RenderRepaintBoundary? _findBoundary() {
    final ro = _boundaryKey.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary || !ro.attached || !ro.hasSize) {
      return null;
    }
    return ro;
  }

  double _captureRatio(Size size, {required int maxPixels}) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final cap = math.min(1.5, dpr);
    final area = size.width * size.height;
    if (area <= 0) return 0;
    return math.min(cap, math.sqrt(maxPixels / area));
  }

  Future<ui.Image?> _captureBoundary({
    int maxPixels = 2000000,
    RenderSweepOrigin? exclude,
  }) async {
    final boundary = _findBoundary();
    if (boundary == null) return null;
    final size = boundary.size;
    if (size.isEmpty ||
        !size.isFinite ||
        size.shortestSide < 8 ||
        size.longestSide > pageMaxExtent) {
      return null;
    }
    final ratio = _captureRatio(size, maxPixels: maxPixels);
    if (ratio < 0.35) return null;
    try {
      if (exclude != null) return await exclude.capturePage(boundary, ratio);
      return await boundary.toImage(pixelRatio: ratio);
    } catch (_) {
      return null;
    }
  }

  Offset? _globalToLocal(Offset global) {
    final boundary = _findBoundary();
    if (boundary == null) return null;
    return boundary.globalToLocal(global);
  }

  Rect? _globalRectToLocal(Rect global) {
    final boundary = _findBoundary();
    if (boundary == null) return null;
    final tl = boundary.globalToLocal(global.topLeft);
    final br = boundary.globalToLocal(global.bottomRight);
    return Rect.fromPoints(tl, br);
  }

  // ---------------------------------------------------------------------------
  // Gather API (e.g. toast arrival ripples, surface pulls)
  // ---------------------------------------------------------------------------

  void _releaseGatherImage() {
    final old = _gatherImage;
    _gatherImage = null;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  void cancelGather() => _cancelGather(notify: true);

  void _cancelGather({required bool notify}) {
    _gatherGen++;
    _gatherTicker.stop();
    _gather.cancel();
    _releaseGatherImage();
    if (notify && mounted) setState(() {});
  }

  void _onGatherTick(Duration elapsed) {
    if (!mounted || !_gather.active) {
      _gatherTicker.stop();
      return;
    }
    _gather.tick(elapsed);
    if (!_gather.active) {
      _gatherTicker.stop();
      _releaseGatherImage();
    }
    setState(() {});
  }

  /// Triggers an optical Gather + Ripple centered at [globalOrigin] across
  /// this host's surface.
  ///
  /// Smoothly hands off from an in-flight gather on the same surface without
  /// snapping back to zero, and never cancels due to unrelated child repaints
  /// (such as button press animations).
  Future<bool> gatherAt(
    Offset globalOrigin, {
    double haze = 40,
    Rect? keepGlobal,
    double keepRadius = 0,
    double? span,
  }) async {
    if (!mounted || _reduced || _sweep.active) return false;
    final boundary = _findBoundary();
    if (boundary == null) return false;
    final size = boundary.size;
    if (size.isEmpty ||
        !size.isFinite ||
        size.shortestSide < 8 ||
        size.longestSide > pageMaxExtent) {
      return false;
    }
    final localOrigin = boundary.globalToLocal(globalOrigin);
    final clampedOrigin = Offset(
      localOrigin.dx.clamp(0.0, size.width),
      localOrigin.dy.clamp(0.0, size.height),
    );
    final localKeep = keepGlobal == null
        ? null
        : _globalRectToLocal(keepGlobal);
    final gen = ++_gatherGen;
    final image = await _captureBoundary(maxPixels: 2000000);
    if (!mounted || gen != _gatherGen || image == null || _sweep.active) {
      image?.dispose();
      return false;
    }
    final latestBoundary = _findBoundary();
    if (latestBoundary == null || latestBoundary.size != size) {
      image.dispose();
      return false;
    }
    final PageGatherField field;
    final PageOpticalSource source;
    try {
      field = PageGatherField(
        viewportWidth: size.width,
        viewportHeight: size.height,
        origin: (x: clampedOrigin.dx, y: clampedOrigin.dy),
        span: span ?? math.min(420.0, size.shortestSide),
        haze: haze,
        keep: localKeep == null
            ? null
            : (
                left: localKeep.left,
                top: localKeep.top,
                width: localKeep.width,
                height: localKeep.height,
              ),
        keepRadius: keepRadius,
      );
      if (field.bounds == null) {
        image.dispose();
        return false;
      }
      source = PageOpticalSource(
        identity: image,
        logicalWidth: size.width,
        logicalHeight: size.height,
        pixelWidth: image.width,
        pixelHeight: image.height,
      );
    } catch (_) {
      image.dispose();
      rethrow;
    }
    _gatherTicker.stop();
    if (!_gather.active ||
        _gather.field?.viewportWidth != size.width ||
        _gather.field?.viewportHeight != size.height) {
      _gather.cancel();
    }
    final started = _gather.start(
      field: field,
      source: source,
      reducedMotion: _reduced,
    );
    if (!started) {
      image.dispose();
      return false;
    }
    _releaseGatherImage();
    _gatherImage = image;
    _gatherTicker.start();
    setState(() {});
    return true;
  }

  // ---------------------------------------------------------------------------
  // Sweep API (1500ms gather -> 175ms strike -> turn -> wave + 240ms release)
  // ---------------------------------------------------------------------------

  void _releaseSweepResources() {
    _sweepPrep?.cancel();
    _sweepPrep = null;
    final oldImg = _sweepOldImage;
    _sweepOldImage = null;
    _keptOrigin = null;
    _keptResetKey = null;
    _finishCancelledTurn?.call();
    _finishCancelledTurn = null;
    final textures = _sweepTextures;
    _sweepTextures = null;
    _sweepPalette = null;
    _sweepTurning = false;
    if (oldImg != null || textures != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldImg?.dispose();
        textures?.dispose();
      });
    }
  }

  void cancelSweep() => _cancelSweep(notify: true);

  void _cancelSweep({required bool notify}) {
    _sweepGen++;
    _sweepTicker.stop();
    _sweep.cancel();
    _releaseSweepResources();
    if (notify && mounted) setState(() {});
  }

  void _onSweepTick(Duration elapsed) {
    if (!mounted || !_sweep.active) {
      _sweepTicker.stop();
      return;
    }
    final kept = _keptOrigin;
    if (kept != null && (!kept.attached || kept.resetKey != _keptResetKey)) {
      _cancelSweep(notify: true);
      return;
    }
    // Pause controller wall-clock advancement while waiting for the async
    // post-turn snapshot + GPU preblur preparation so slow software/WebGL
    // frames never prematurely trigger PageSweepController's 200ms lateTurn.
    final prev = _sweepTickLast;
    _sweepTickLast = elapsed;
    if (!_sweepTurning) {
      final dt = elapsed - prev;
      if (dt > Duration.zero) {
        _sweepElapsed += dt;
      }
      _sweep.tick(_sweepElapsed);
    } else if (_sweepClockOffset != null &&
        elapsed - _sweepClockOffset! > const Duration(milliseconds: 2200)) {
      // Safety valve: if preparation stalls, finish gracefully.
      _cancelSweep(notify: true);
      return;
    }

    final phase = _sweep.phase;
    if (phase == PageSweepPhase.completed ||
        phase == PageSweepPhase.fallback ||
        phase == PageSweepPhase.failed ||
        phase == PageSweepPhase.cancelled) {
      _sweepTicker.stop();
      _releaseSweepResources();
    }
    setState(() {});
  }

  /// Runs the full upstream Sweep choreography across this host's surface:
  /// 1. Captures the old surface and gathers/warps inward for at least 1500ms
  ///    while [work] runs concurrently.
  /// 2. Strikes (`1.35 -> 1.8`, haze flares `0 -> 1`) over 175ms.
  /// 3. Invokes [change], captures the updated surface, prepares blurred wave
  ///    textures, and launches the optical wave while the warped old page
  ///    smoothly springs back (`240ms`) behind the advancing wave clip.
  ///
  /// Under reduced motion or if a sweep is already active, executes [work]
  /// followed by [change] directly and returns `false`.
  Future<bool> sweepFrom(
    BuildContext originContext, {
    PageWaveFrom from = PageWaveFrom.center,
    List<Color>? palette,
    required FutureOr<void> Function() work,
    required FutureOr<void> Function() change,
    bool keepOrigin = false,
    double keepRadius = 24,
  }) async {
    final reduced = _reduced;
    final boundary = _findBoundary();
    if (!mounted || reduced || _sweep.active || boundary == null) {
      await work();
      if (mounted) await change();
      return false;
    }
    final size = boundary.size;
    if (size.isEmpty ||
        !size.isFinite ||
        size.shortestSide < 8 ||
        size.longestSide > pageMaxExtent) {
      await work();
      if (mounted) await change();
      return false;
    }

    // Resolve control center & keep rect in host-local coordinates.
    Offset origin = size.center(Offset.zero);
    // Optical hover and press each extend up to 6px past layout. Mask
    // that painted area too, or the captured rim survives contraction.
    var opticalOutset = 0.0;
    Rect? keepRect;
    final originRo = originContext.findRenderObject();
    final keptOrigin =
        keepOrigin &&
            from == PageWaveFrom.center &&
            originRo is RenderSweepOrigin
        ? originRo
        : null;
    if (originRo is RenderBox && originRo.attached && originRo.hasSize) {
      final globalCenter = originRo.localToGlobal(
        originRo.size.center(Offset.zero),
      );
      final localCenter = _globalToLocal(globalCenter);
      if (localCenter != null) {
        origin = Offset(
          localCenter.dx.clamp(0.0, size.width),
          localCenter.dy.clamp(0.0, size.height),
        );
      }
      if (keepOrigin && from == PageWaveFrom.center && keptOrigin == null) {
        final globalRect = originRo.localToGlobal(Offset.zero) & originRo.size;
        final rect = _globalRectToLocal(globalRect);
        if (rect != null) {
          opticalOutset = ((pageMaxExtent - rect.longestSide) / 2).clamp(
            0.0,
            12.0,
          );
          keepRect = rect.inflate(opticalOutset);
        }
      }
    }

    final resetKey = keptOrigin?.resetKey;
    _cancelGather(notify: false);
    final gen = ++_sweepGen;

    // Capture the old surface before entering the waiting gather phase.
    final oldImage = await _captureBoundary(
      maxPixels: 1800000,
      exclude: keptOrigin,
    );
    if (!mounted || gen != _sweepGen || oldImage == null) {
      oldImage?.dispose();
      await work();
      if (mounted) await change();
      return false;
    }

    final PageWaveField waveField;
    final PageGatherField gatherField;
    try {
      waveField = PageWaveField(
        width: size.width,
        height: size.height,
        from: from,
        origin: (x: origin.dx, y: origin.dy),
      );
      gatherField = PageGatherField(
        viewportWidth: size.width,
        viewportHeight: size.height,
        origin: (x: origin.dx, y: origin.dy),
        span: size.shortestSide,
        haze: 16,
        keep: keepRect == null
            ? null
            : (
                left: keepRect.left,
                top: keepRect.top,
                width: keepRect.width,
                height: keepRect.height,
              ),
        keepRadius: math.min(pageMaxExtent, keepRadius + opticalOutset),
      );
    } catch (_) {
      oldImage.dispose();
      rethrow;
    }
    if (gatherField.bounds == null) {
      oldImage.dispose();
      await work();
      if (mounted) await change();
      return false;
    }

    final PageOpticalSource oldSource;
    try {
      oldSource = PageOpticalSource(
        identity: oldImage,
        logicalWidth: size.width,
        logicalHeight: size.height,
        pixelWidth: oldImage.width,
        pixelHeight: oldImage.height,
      );
    } catch (_) {
      oldImage.dispose();
      rethrow;
    }

    final doneCompleter = Completer<bool>();
    // A resize or reset can cancel the visual turn before change runs.
    // Keep the action locked until its actual work finishes in either case.
    late Future<void> request;
    final started = _sweep.start(
      gather: gatherField,
      wave: waveField,
      oldSource: oldSource,
      work: () async {
        request = Future<void>.sync(work);
        try {
          await request;
        } catch (e, st) {
          if (!doneCompleter.isCompleted) {
            doneCompleter.completeError(e, st);
          }
          rethrow;
        }
      },
      change: () async {
        _sweepTurning = true;
        _sweepClockOffset = _sweepTickLast;
        try {
          await change();
          if (!mounted || gen != _sweepGen) {
            throw StateError('Sweep cancelled during turn.');
          }
          // Wait one frame so the mutated child paints cleanly into the
          // RepaintBoundary before capturing the new page snapshot.
          final frameDone = Completer<void>();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!frameDone.isCompleted) frameDone.complete();
          });
          WidgetsBinding.instance.scheduleFrame();
          await frameDone.future;
          if (!mounted || gen != _sweepGen) {
            throw StateError('Sweep cancelled waiting for post-turn frame.');
          }
          final newImage = await _captureBoundary(
            maxPixels: 1800000,
            exclude: keptOrigin,
          );
          if (!mounted || gen != _sweepGen || newImage == null) {
            newImage?.dispose();
            throw StateError('Failed to capture post-turn snapshot.');
          }
          // Ensure old & new dimensions match exactly.
          final oldCap = _sweepOldImage;
          if (oldCap == null ||
              oldCap.width != newImage.width ||
              oldCap.height != newImage.height) {
            newImage.dispose();
            throw StateError('Viewport resized during turn.');
          }
          final prep = PageSweepPreparation();
          _sweepPrep = prep;
          final PageSweepTextures? textures;
          try {
            textures = await PageSweepTextures.prepare(
              field: waveField,
              oldPage: oldCap,
              newPage: newImage,
              cancellation: prep,
            );
          } finally {
            newImage.dispose();
          }
          if (!mounted || gen != _sweepGen || textures == null) {
            textures?.dispose();
            throw StateError('Sweep texture preparation cancelled.');
          }
          _sweepTextures?.dispose();
          _sweepTextures = textures;
          _sweepTurning = false;
          _sweepClockOffset = null;
          if (!doneCompleter.isCompleted) doneCompleter.complete(true);
          return PageOpticalSource(
            identity: textures,
            logicalWidth: size.width,
            logicalHeight: size.height,
            pixelWidth: textures.newPage.sharp.width,
            pixelHeight: textures.newPage.sharp.height,
          );
        } catch (_) {
          _sweepTurning = false;
          _sweepClockOffset = null;
          if (!doneCompleter.isCompleted) doneCompleter.complete(false);
          rethrow;
        }
      },
      reducedMotion: reduced,
    );

    if (!started) {
      oldImage.dispose();
      await work();
      if (mounted) await change();
      return false;
    }

    _sweepOldImage = oldImage;
    _keptOrigin = keptOrigin;
    _keptResetKey = resetKey;
    _finishCancelledTurn = () {
      if (!doneCompleter.isCompleted) {
        doneCompleter.complete(request.then((_) => false));
      }
    };
    _sweepPalette = palette == null ? null : List<Color>.unmodifiable(palette);
    _sweepElapsed = Duration.zero;
    _sweepTickLast = Duration.zero;
    _sweepTurning = false;
    _sweepClockOffset = null;
    _sweepTicker.start();
    setState(() {});

    // Return once the turn has fired (matching upstream sweepFrom resolving
    // when the turn completes so action buttons land simultaneously with wave).
    return doneCompleter.future;
  }

  void _handleResize(Size size) {
    if (_hostSize == size) return;
    _hostSize = size;
    if (_gather.active || _sweep.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_gather.active &&
            (_gather.field?.viewportWidth != size.width ||
                _gather.field?.viewportHeight != size.height)) {
          _cancelGather(notify: true);
        }
        if (_sweep.active &&
            (_sweep.waveField?.width != size.width ||
                _sweep.waveField?.height != size.height)) {
          _cancelSweep(notify: true);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sweepActive = _sweep.active;
    final sweepWaveField = _sweep.waveField;
    final sweepGatherField = _sweep.gatherField;
    final sweepPhase = _sweep.phase;
    final sweepTextures = _sweepTextures;
    final sweepOldImage = _sweepOldImage;
    final sweepFront = _sweep.front;

    final inWave =
        sweepActive &&
        sweepWaveField != null &&
        sweepPhase == PageSweepPhase.wave &&
        sweepTextures != null &&
        sweepFront != null;
    final waveElapsed = inWave
        ? Duration(microseconds: (sweepFront.time * 1000000).round())
        : null;
    final gatherActive = !sweepActive && _gather.active && _gatherImage != null;

    final kept = _keptOrigin;
    final page = kept == null ? null : _findBoundary();
    Widget overlay(Widget surface) => Positioned.fill(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: kept == null || page == null
              ? surface
              : ClipPath(
                  clipper: SweepOriginClipper(kept, page, inWave: inWave),
                  child: surface,
                ),
        ),
      ),
    );

    return _DropletPageOpticsScope(
      state: this,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          if (size.isFinite && !size.isEmpty) {
            _handleResize(size);
          }
          return Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              // Keep the live child in one stable element slot forever so
              // starting/ending a sweep never remounts user state.
              RepaintBoundary(key: _boundaryKey, child: widget.child),
              // Active optical wave (with releasing gather clipped behind the
              // advancing wave front during the initial 240ms).
              if (inWave)
                overlay(
                  DropletSweepSurface(
                    field: sweepWaveField,
                    textures: sweepTextures,
                    elapsed: waveElapsed,
                    referencePalette: true,
                    palette: _sweepPalette,
                    motion: widget.motion,
                    oldGatherField: sweepGatherField,
                    oldGatherFrame: _sweep.lean.gather > 0.001
                        ? _sweep.lean
                        : null,
                    child: const SizedBox.expand(),
                  ),
                ),
              // Pre-wave gather (waiting + strike + turning freeze)
              if (sweepActive &&
                  sweepPhase != PageSweepPhase.wave &&
                  sweepGatherField != null &&
                  sweepOldImage != null &&
                  _sweep.lean.gather > 0.001)
                overlay(
                  DropletGatherSurface(
                    field: sweepGatherField,
                    frame: _sweep.lean,
                    source: DropletImageSource(sweepOldImage),
                    motion: widget.motion,
                    child: const SizedBox.expand(),
                  ),
                ),
              // Standalone gather ripple (e.g. toast arrival)
              if (gatherActive && _gather.field != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: DropletGatherSurface(
                        field: _gather.field!,
                        frame: _gather.frame,
                        source: DropletImageSource(_gatherImage!),
                        motion: widget.motion,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DropletPageOpticsScope extends InheritedWidget {
  const _DropletPageOpticsScope({required this.state, required super.child});

  final DropletPageOpticsHostState state;

  @override
  bool updateShouldNotify(_DropletPageOpticsScope oldWidget) =>
      oldWidget.state != state;
}
