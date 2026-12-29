import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_anchored_unfold_geometry.dart';
import '../foundation/droplet_cohesion_surface.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_source.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_popup_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_popup_primitives.dart';
import 'droplet_raw_menu.dart';
import 'droplet_popup_route.dart' show DropletPopupPanelMarker;
import 'droplet_popup_stretch_history.dart';

/// Native anchored content with a separate, passive optical body. The
/// MenuAnchor is the sole owner of focus, layout, hit testing and dismissal.
/// The decorative portal is shown before the native menu so its glass paints
/// beneath the native overlay's foreground. It survives native dismissal only
/// long enough for the body to return to the trigger.
class DropletAnchoredUnfold extends StatefulWidget {
  const DropletAnchoredUnfold({
    super.key,
    required this.builder,
    required this.content,
    required this.material,
    required this.padding,
    this.rim = BorderSide.none,
    this.source,
    this.controller,
    this.childFocusNode,
    this.child,
    this.alignmentOffset = Offset.zero,
    this.onOpen,
    this.onClose,
    this.consumeOutsideTap = false,
    this.useRootOverlay = false,
    this.semanticLabel,
    this.style,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
    this.crossAxisUnconstrained = true,
    this.matchWidth = false,
    this.kind = DropletAnchoredUnfoldKind.morph,
    this.panelRadius = 26,
  }) : nativeBuilder = null,
       nativeIsOpen = null,
       nativeTriggerRadius = null;

  /// Native popup-route and select adapters have no public panel builder.
  /// They supply measured native row probes instead. Their own control
  /// remains responsible for selection, focus and dismissal.
  const DropletAnchoredUnfold.native({
    super.key,
    required this.nativeBuilder,
    required this.material,
    required this.kind,
    this.rim = BorderSide.none,
    this.source,
    this.nativeIsOpen,
    this.controller,
    this.useRootOverlay = false,
    this.panelRadius = 24,
    this.nativeTriggerRadius,
  }) : builder = null,
       content = null,
       padding = EdgeInsets.zero,
       childFocusNode = null,
       child = null,
       alignmentOffset = Offset.zero,
       onOpen = null,
       onClose = null,
       consumeOutsideTap = false,
       semanticLabel = null,
       style = null,
       shape = const RoundedRectangleBorder(),
       crossAxisUnconstrained = true,
       matchWidth = false;

  final RawMenuAnchorChildBuilder? builder;
  final Widget? content;
  final DropletMaterial material;
  final BorderSide rim;
  final EdgeInsetsGeometry padding;
  final Widget Function(BuildContext, DropletNativeUnfoldHandle)? nativeBuilder;
  final bool Function()? nativeIsOpen;
  final DropletMenuStyle? style;
  final OutlinedBorder shape;
  final bool crossAxisUnconstrained;

  /// Give the native panel the trigger's exact width, clamped by the viewport.
  final bool matchWidth;
  final DropletAnchoredUnfoldKind kind;

  /// Null disables the optical path for unsupported custom shapes.
  final double? panelRadius;
  final double? nativeTriggerRadius;

  /// Optional captured background mapped to the entire selected overlay.
  /// Otherwise a surrounding DropletScene supplies the background.
  final DropletImageSource? source;
  final MenuController? controller;
  final FocusNode? childFocusNode;
  final Widget? child;
  final Offset alignmentOffset;
  final VoidCallback? onOpen, onClose;
  final bool consumeOutsideTap, useRootOverlay;
  final String? semanticLabel;

  @override
  State<DropletAnchoredUnfold> createState() => _DropletAnchoredUnfoldState();
}

class _DropletAnchoredUnfoldState extends State<DropletAnchoredUnfold>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _portal = OverlayPortalController();
  final _anchorKey = GlobalKey();
  final _panelKey = GlobalKey();
  final _overlayKey = GlobalKey();
  final _motion = DropletPopupMotion();
  final _stretch = DropletPopupStretchMotion();
  int _stretchItemCount = 0, _stretchProbeRetries = 0;
  bool get _isStretch => widget.kind == DropletAnchoredUnfoldKind.stretch;

  // Native placement may clamp a tall menu back over its trigger. In that
  // case grow one body so the trigger cannot show through the options.
  bool get _separateTrigger {
    final visual = _visual;
    return _isStretch &&
        visual != null &&
        !visual.anchor.deflate(.5).overlaps(visual.panel);
  }

  late final DropletNativeUnfoldHandle _nativeHandle =
      DropletNativeUnfoldHandle._(this);
  final _nativeProbes = <_NativeUnfoldProbeState>{};
  final _nativeActive = ValueNotifier<bool>(false);
  final _nativeOpacity = ValueNotifier<(double, double?, Rect?)>((
    1,
    null,
    null,
  ));
  // At most one completed native paint's foreground layers are leased.
  // No image capture is performed during ordinary opening/idle frames.
  List<_NativeForegroundObservation> _foreground = [];
  List<_NativeForegroundImage> _closingForeground = [];
  Rect? _foregroundAnchor, _foregroundPanel;
  int _foregroundGeneration = 0;
  bool _foregroundScheduled = false;
  static const _foregroundMaxParts = 32;
  static const _foregroundMaxPixels = 1000000;
  bool _nativeReady = false;
  late final Ticker _ticker;
  ValueListenable<DropletSceneFrame?>? _frames;
  Listenable? _sceneGeometry;
  _UnfoldVisual? _visual;
  bool _open = false, _eligible = false, _prepared = false;
  bool _scheduled = false, _disposing = false, _enabled = false;
  bool _metricsChanged = false;
  bool? _frost;
  int _preparation = 0;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addEarlyKeyEventHandler(_observeKey);
  }

  // glass-popup.tsx byKey. Observe before native actions consume the key.
  // A pointer may dismiss the route outside the trigger and panel.
  bool _byKey = false;
  bool _snapOpen = false;

  KeyEventResult _observeKey(KeyEvent event) {
    if (!_byKey && event is KeyDownEvent) {
      _byKey = true;
      GestureBinding.instance.pointerRouter.addGlobalRoute(_observePointer);
    }
    return KeyEventResult.ignored;
  }

  void _observePointer(PointerEvent event) {
    if (event is PointerDownEvent) {
      _byKey = false;
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_observePointer);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final frames = DropletSceneFrame.maybeOf(context);
    if (!identical(frames, _frames)) {
      _frames?.removeListener(_schedule);
      _frames = frames;
      _frames?.addListener(_schedule);
      _sceneGeometry?.removeListener(_schedule);
      _sceneGeometry = null;
    }
    _configure();
  }

  @override
  void didUpdateWidget(DropletAnchoredUnfold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.useRootOverlay != widget.useRootOverlay ||
        oldWidget.controller != widget.controller ||
        oldWidget.kind != widget.kind ||
        oldWidget.panelRadius != widget.panelRadius) {
      _eligible = false;
      _clear();
      _nativeReady = false;
    }
    _configure();
  }

  void _configure() {
    final optics = widget.material.optics;
    _enabled =
        widget.panelRadius != null &&
        !widget.material.isSolid &&
        optics.bendMode == DropletBendMode.edge &&
        optics.reflection == 0 &&
        optics.pressLight == null &&
        !(MediaQuery.maybeHighContrastOf(context) ?? false) &&
        !dropletReducedMotion(context) &&
        TickerMode.valuesOf(context).enabled;
    final frost = widget.material.blurSigma > .01;
    if (!_enabled || (_frost != null && _frost != frost)) {
      _eligible = false;
      _nativeReady = false;
      if (_visual != null) _clear();
    }
    if (_enabled &&
        (widget.source != null || _frames != null) &&
        _frost != frost) {
      _frost = frost;
      _prepared = false;
      final generation = ++_preparation;
      DropletCohesionSurface.precache(widget.material).then<void>(
        (_) {
          if (mounted && !_disposing && generation == _preparation) {
            _prepared = true;
            _schedule();
          }
        },
        onError: (Object _, StackTrace _) {
          if (mounted && generation == _preparation) _prepared = false;
        },
      );
    }
    _schedule();
  }

  @override
  void didChangeMetrics() {
    // Native menus may close on resize. Never leave stale optical pixels
    // around the old viewport coordinates during that dismissal.
    _eligible = false;
    _metricsChanged = true;
    _schedule();
  }

  void _schedule() {
    if (_scheduled || !mounted || _disposing) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && !_disposing) _measure();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _onOpen() {
    if (_disposing || _open) return;
    final hadClosingForeground = _closingForeground.isNotEmpty;
    _clearForeground();
    _open = true;
    _snapOpen = _byKey;
    // No mid-open portal insertion: the native foreground must paint above
    // our glass. If capture/shader was not ready, this opening stays native.
    _eligible = widget.nativeBuilder != null
        ? _nativeReady
        : _enabled && _prepared && _portal.isShowing;
    if (_isStretch && _visual != null) {
      // A native route can be re-opened during passive return. Freeze its
      // current optical frame until the new actual panel has laid out.
      _ticker.stop();
      _stretchProbeRetries = 2;
    }
    // Reopening can reuse the exact same measured body and source lease.
    // That path stops the return ticker and need not rebuild in _measure.
    // Explicitly invalidate the portal so its old RawImages are unmounted
    // in the next paint, even when there is no geometry change.
    if (hadClosingForeground && mounted) {
      if (SchedulerBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_disposing) setState(() {});
        });
      } else {
        setState(() {});
      }
    }
    _schedule();
    widget.onOpen?.call();
  }

  void _onClose() {
    if (_disposing || !_open) return;
    _open = false;
    _snapOpen = false;
    if (!_byKey) _retainClosingForeground();
    _eligible = false;
    _stretchProbeRetries = 0;
    if (_visual != null) _wake();
    _schedule();
    widget.onClose?.call();
  }

  void _wake() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  bool _advance(double dt) => _isStretch
      ? _stretch.step(
          opening: _open,
          dt: dt,
          joined: _geometry?.stretchJoined ?? false,
          itemCount: _stretchItemCount,
        )
      : _motion.step(
          dt,
          opening: _open,
          morph: widget.kind == DropletAnchoredUnfoldKind.morph,
        );

  void _tick(Duration elapsed) {
    if (_visual == null) {
      _ticker.stop();
      return;
    }
    // Select's native controller has no opening callback. Observe it before
    // advancing a returning frame, not only in the post-layout probe, so
    // an interrupted reopen never consumes another rewind step.
    final nativeIsOpen = widget.nativeIsOpen;
    if (_isStretch && nativeIsOpen != null) {
      if (nativeIsOpen() && !_open) {
        _onOpen();
        return;
      }
      if (!nativeIsOpen() && _open) _onClose();
    }
    // Match the source engine's first-frame step and 30 Hz time cap.
    final dt = elapsed == Duration.zero
        ? 1 / 60
        : math.min(1 / 30, (elapsed - _last).inMicroseconds / 1000000);
    _last = elapsed;
    final moving = (_open || !_byKey) && _advance(dt);
    if (!_open && _stretch.listOpacity == 0) _releaseClosingForeground();
    if (!moving) {
      _ticker.stop();
      if (!_open) _clear();
    }
    if (widget.nativeBuilder != null) _publishNativeOpacity();
    if (mounted) setState(() {});
  }

  RenderBox? _box(GlobalKey key) {
    final object = key.currentContext?.findRenderObject();
    return object is RenderBox &&
            object.attached &&
            object.hasSize &&
            object.size.isFinite &&
            !object.size.isEmpty
        ? object
        : null;
  }

  /// Accept translation only. A rotated/scaled scene cannot be represented
  /// by the cohesion renderer's axis-aligned image region contract.
  Rect? _relative(RenderBox object, RenderBox overlay) {
    final size = object.size;
    Offset point(Offset p) => overlay.globalToLocal(object.localToGlobal(p));
    final origin = point(Offset.zero);
    final x = point(Offset(size.width, 0));
    final y = point(Offset(0, size.height));
    final end = point(size.bottomRight(Offset.zero));
    if (!origin.isFinite ||
        !x.isFinite ||
        !y.isFinite ||
        !end.isFinite ||
        (x - origin - Offset(size.width, 0)).distance > .01 ||
        (y - origin - Offset(0, size.height)).distance > .01 ||
        (end - origin - size.bottomRight(Offset.zero)).distance > .01) {
      return null;
    }
    return origin & size;
  }

  bool _contains(Rect outer, Rect inner) =>
      outer.left <= inner.left + .01 &&
      outer.top <= inner.top + .01 &&
      outer.right >= inner.right - .01 &&
      outer.bottom >= inner.bottom - .01;

  /// Resolve the explicit panel marker immediately above a real menu row. Never infer bounds from an
  /// item count, desired width, or an offstage intrinsic-width measurement.
  Rect? _nativePanel(RenderBox overlay) {
    Rect? result;
    final viewport = Offset.zero & overlay.size;
    var measured = 0;
    for (final probe in _nativeProbes) {
      if (!probe.mounted || !probe.widget.measurePanel) continue;
      final candidate = probe.panelBox();
      if (candidate == null) continue;
      final rect = _relative(candidate, overlay);
      if (rect == null ||
          !_contains(viewport, rect) ||
          _contains(rect, viewport)) {
        continue;
      }
      // Reject disagreement (e.g. another menu/measurement subtree).
      if (result != null && result != rect) return null;
      result = rect;
      if (!_isStretch) {
        final row = probe.context.findRenderObject();
        if (row is RenderBox && row.attached && row.hasSize) {
          probe._rowOrigin = _relative(row, overlay)?.topLeft;
        }
      }
      if (++measured >= 8 && _isStretch) break;
    }
    return result;
  }

  void _setNativeReady(bool ready) {
    if (_nativeReady == ready) return;
    setState(() => _nativeReady = ready);
  }

  void _setNativeActive(bool active) {
    if (_disposing || _nativeActive.value == active) return;
    // The public control may change configuration during its own build.
    // Native popup descendants live in another overlay entry; don't dirty
    // them during that build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_disposing) {
          _nativeActive.value = _visual != null;
        }
      });
    } else {
      _nativeActive.value = active;
    }
  }

  (double, double?, Rect?) get _nativeFade {
    final geometry = _geometry;
    if (geometry == null) return (1, null, null);
    if (_isStretch) return (_stretch.listOpacity, _stretch.frame.reveal, null);
    // The panel keeps moving after its ink has reached full opacity.
    return (geometry.contentOpacity, null, geometry.body);
  }

  void _publishNativeOpacity() {
    if (_disposing) return;
    final opacity = _nativeFade;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_disposing) {
          _nativeOpacity.value = _nativeFade;
        }
      });
    } else {
      _nativeOpacity.value = opacity;
    }
  }

  void _releaseObservedForeground() {
    for (final entry in _foreground) {
      entry.layer.layer = null;
    }
    _foreground = [];
    _foregroundAnchor = _foregroundPanel = null;
  }

  void _releaseClosingForeground() {
    for (final entry in _closingForeground) {
      entry.image.dispose();
    }
    _closingForeground = [];
  }

  void _clearForeground() {
    _foregroundGeneration++;
    _releaseObservedForeground();
    _releaseClosingForeground();
  }

  /// Sample actual native foreground geometry only after a completed paint.
  /// A self-rescheduled post-frame observer does not request frames while
  /// idle. It follows native scrolling/repaints as well as our own ticker.
  /// Retain only complete, bounded, fully laid-out lists; never synthesize
  /// missing entries or capture an invisible intrinsic-sizing copy.
  void _observeForeground() {
    if (_foregroundScheduled ||
        !_open ||
        !_isStretch ||
        widget.nativeBuilder == null ||
        _visual == null ||
        _disposing) {
      return;
    }
    _foregroundScheduled = true;
    final generation = _foregroundGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _foregroundScheduled = false;
      if (!mounted || _disposing) return;
      if (generation == _foregroundGeneration && _open) {
        // The Select controller may have closed before the host's regular
        // post-layout measurement observes it. Preserve the last live paint
        // rather than replace it with an empty measurement.
        if (widget.nativeIsOpen?.call() != false) {
          _sampleForeground();
        }
      }
      _observeForeground();
    });
  }

  void _sampleForeground() {
    final visual = _visual;
    final overlay = _box(_overlayKey);
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    if (visual == null ||
        overlay == null ||
        !dpr.isFinite ||
        dpr <= 0 ||
        _stretchItemCount > _foregroundMaxParts) {
      _releaseObservedForeground();
      return;
    }
    final parts = <_NativeForegroundObservation>[];
    final indices = <int>{};
    var pixels = 0;
    var valid = true;
    for (final probe in _nativeProbes) {
      if (!probe.mounted || probe.widget.index == null) continue;
      final panel = probe.panelBox();
      if (panel == null || _relative(panel, overlay) != visual.panel) continue;
      final index = probe.widget.index!;
      if (probe.widget.measurePanel && !indices.add(index)) {
        valid = false;
        break;
      }
      final box = probe.foregroundBox;
      final root = probe.context.findRenderObject();
      final rect = root is RenderBox && root.attached && root.hasSize
          ? _relative(root, overlay)
          : null;
      // The sizing subtree and partially scrolled lists are not valid
      // sources for persistence. Native interaction itself is unaffected.
      if (rect == null || !_contains(visual.panel, rect)) {
        valid = false;
        break;
      }
      // Use the actual built row's opacity from the completed frame, not
      // the spring's possibly newer value published after that paint.
      final painted = probe.foregroundWidget;
      if (painted == null || !painted.optical) {
        valid = false;
        break;
      }
      if (painted.opacity <= 0) continue;
      final layer = box?.paintedLayer;
      if (box == null ||
          layer == null ||
          (box.size.width - rect.width).abs() > .01 ||
          (box.size.height - rect.height).abs() > .01) {
        valid = false;
        break;
      }
      pixels += (rect.width * dpr).ceil() * (rect.height * dpr).ceil();
      if (pixels > _foregroundMaxPixels ||
          parts.length >= _foregroundMaxParts) {
        valid = false;
        break;
      }
      parts.add(_NativeForegroundObservation(probe, rect, index, dpr, layer));
    }
    _releaseObservedForeground();
    if (valid && indices.length == _stretchItemCount) {
      _foreground = parts;
      _foregroundAnchor = visual.anchor;
      _foregroundPanel = visual.panel;
    } else {
      for (final part in parts) {
        part.layer.layer = null;
      }
    }
  }

  /// Convert only the last completed, real foreground layers to images.
  /// LayerHandle keeps their paint resources valid even if a zero-duration
  /// native route has already unmounted. Failure is all-or-nothing.
  void _retainClosingForeground() {
    if (!_isStretch ||
        !_enabled ||
        _visual == null ||
        _metricsChanged ||
        _foregroundAnchor != _visual!.anchor ||
        _foregroundPanel != _visual!.panel) {
      _releaseObservedForeground();
      return;
    }
    final captured = <_NativeForegroundImage>[];
    try {
      for (final part in _foreground) {
        final layer = part.layer.layer!;
        if (!layer.supportsRasterization()) throw StateError('Native layer');
        final image = layer.toImageSync(
          Offset.zero & part.rect.size,
          pixelRatio: part.dpr,
        );
        captured.add(
          _NativeForegroundImage(part.probe, part.rect, part.index, image),
        );
      }
      _closingForeground = captured;
    } catch (_) {
      for (final part in captured) {
        part.image.dispose();
      }
    } finally {
      _releaseObservedForeground();
    }
  }

  void _measure() {
    if (_metricsChanged) {
      _metricsChanged = false;
      if (_visual != null) setState(_clear);
    }
    final supplied = widget.source;
    final frame = _frames?.value;
    final geometryChanges = supplied == null ? frame?.geometryChanges : null;
    if (!identical(_sceneGeometry, geometryChanges)) {
      _sceneGeometry?.removeListener(_schedule);
      _sceneGeometry = geometryChanges;
      _sceneGeometry?.addListener(_schedule);
    }
    final native = widget.nativeBuilder != null;
    final isOpen = widget.nativeIsOpen;
    if (native && isOpen != null) {
      if (isOpen() && !_open) {
        _onOpen();
      } else if (!isOpen() && _open) {
        _onClose();
      }
    }
    final possible =
        _enabled &&
        _prepared &&
        (supplied != null ? supplied.isValid : frame != null);
    if (possible && !_portal.isShowing && !_open) {
      _portal.show();
      if (native) _schedule();
    }
    if (!_open && _visual == null && !possible && _portal.isShowing) {
      _portal.hide();
    }
    if (native && !_open) {
      final overlay = _box(_overlayKey);
      final viewport = overlay == null ? null : Offset.zero & overlay.size;
      final sceneRect = supplied != null
          ? viewport
          : (overlay == null ||
                    frame == null ||
                    !frame.boundary.attached ||
                    !frame.boundary.hasSize ||
                    frame.boundary.size != frame.logicalSize
                ? null
                : _relative(frame.boundary, overlay));
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
      final anchorBox = _box(_anchorKey);
      final anchor = overlay == null || anchorBox == null
          ? null
          : _relative(anchorBox, overlay);
      // Transparent native route backgrounds cannot be restored after a
      // route has been pushed. Require source coverage of the entire
      // selected overlay and a bounded allocation before opting in.
      _setNativeReady(
        possible &&
            viewport != null &&
            sceneRect != null &&
            anchor != null &&
            _contains(sceneRect, anchor) &&
            // Unlike a pushed PopupMenu route, the anchored dropdown's
            // backing can be restored while open. It can safely wait for
            // the actual panel bounds before checking a partial scene.
            (isOpen != null ||
                (_contains(sceneRect, viewport) &&
                    viewport.width * viewport.height * dpr * dpr <= 4000000)),
      );
    }
    // The already-retained source is sufficient for the passive return.
    if ((_open && (!possible || !_eligible)) || !_enabled) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    if (!_portal.isShowing || (!_open && _visual == null)) return;
    final overlay = _box(_overlayKey);
    final anchorBox = _box(_anchorKey);
    final panelBox = _box(_panelKey);
    if (overlay == null || anchorBox == null) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    final anchor = _relative(anchorBox, overlay);
    if (!_open) {
      // Scrolling can dismiss a menu while moving its trigger. An optical
      // return to a stale position is worse than an immediate native close.
      if (anchor != _visual?.anchor && _visual != null) setState(_clear);
      return;
    }
    final panel = native
        ? _nativePanel(overlay)
        : (panelBox == null ? null : _relative(panelBox, overlay));
    // The native route might not have mounted its rows yet. A subsequent
    // probe notification retries; its native fallback stays readable.
    if (native && panel == null) {
      if (_isStretch && _visual != null && _stretchProbeRetries > 0) {
        _stretchProbeRetries--;
        _schedule();
        return;
      }
      if (_visual != null) {
        _eligible = false;
        setState(_clear);
      }
      return;
    }
    if (anchor == null || panel == null) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    // A native list can replace its measuring rows during an open animation.
    // Allow the next two frames to confirm the existing panel before dropping
    // its optics. Permanent loss still restores the native surface.
    _stretchProbeRetries = native && _isStretch ? 2 : 0;
    final viewport = Offset.zero & overlay.size;
    final sceneRect = supplied != null
        ? viewport
        : (frame == null ||
                  !frame.boundary.attached ||
                  !frame.boundary.hasSize ||
                  frame.boundary.size != frame.logicalSize
              ? null
              : _relative(frame.boundary, overlay));
    final image = supplied?.image ?? frame?.image;
    if (sceneRect == null || image == null || !_contains(sceneRect, anchor)) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    final overlap = sceneRect.intersect(panel);
    final panelArea = panel.width * panel.height;
    final overlapArea = overlap.isEmpty ? 0.0 : overlap.width * overlap.height;
    if (panelArea <= 0 || overlapArea < panelArea * 0.35) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    final bounds = DropletAnchoredUnfoldGeometry.envelope(
      anchor,
      panel,
    ).intersect(viewport);
    // Bound physical paint area independently from the scene capture budget.
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    if (bounds.isEmpty ||
        !_contains(bounds, anchor) ||
        !_contains(bounds, panel) ||
        bounds.width * bounds.height * dpr * dpr > 4000000) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    final base =
        supplied?.region ??
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final region = Rect.fromLTRB(
      (base.left +
              (bounds.left - sceneRect.left) / sceneRect.width * base.width)
          .clamp(base.left, base.right),
      (base.top + (bounds.top - sceneRect.top) / sceneRect.height * base.height)
          .clamp(base.top, base.bottom),
      (base.left +
              (bounds.right - sceneRect.left) / sceneRect.width * base.width)
          .clamp(base.left, base.right),
      (base.top +
              (bounds.bottom - sceneRect.top) / sceneRect.height * base.height)
          .clamp(base.top, base.bottom),
    );
    if (!DropletImageSource(image, rect: region).isValid) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    final previous = _visual;
    if (!_snapOpen &&
        previous != null &&
        identical(previous.original, image) &&
        previous.anchor == anchor &&
        previous.panel == panel &&
        previous.bounds == bounds &&
        previous.source.rect == region) {
      if (native) _observeForeground();
      if (!_ticker.isActive &&
          (_isStretch
              ? _stretch.needsOpening(_stretchItemCount)
              : _motion.lead.x != 1)) {
        _wake();
      }
      return;
    }
    // Retain our own source handle across the return, even when the scene
    // publishes another capture or the caller releases the original.
    late final ui.Image retained;
    try {
      retained = image.clone();
    } catch (_) {
      _eligible = false;
      if (_visual != null) setState(_clear);
      return;
    }
    setState(() {
      _visual = _UnfoldVisual(
        anchor,
        panel,
        bounds,
        image,
        DropletImageSource(retained, rect: region),
      );
      if (_snapOpen) {
        _snapOpen = false;
        _ticker.stop();
        if (_isStretch) {
          _stretch.snapOpen(_stretchItemCount);
        } else {
          _motion.snap(open: true);
        }
      } else if (previous == null) {
        _motion.snap(open: false);
        _stretch.reset();
        // The native panel has just consumed the first layout frame.
        _advance(1 / 60);
      }
    });
    if (native) {
      _publishNativeOpacity();
      _setNativeActive(true);
      _observeForeground();
    }
    previous?.source.image.dispose();
    if (_isStretch
        ? _stretch.needsOpening(_stretchItemCount)
        : _motion.lead.x != 1) {
      _wake();
    }
  }

  void _clear() {
    _ticker.stop();
    _motion.snap(open: false);
    _stretch.reset();
    _stretchProbeRetries = 0;
    _clearForeground();
    final previous = _visual;
    _visual = null;
    if (widget.nativeBuilder != null) {
      _setNativeActive(false);
      _publishNativeOpacity();
    }
    previous?.source.image.dispose();
  }

  DropletAnchoredUnfoldGeometry? get _geometry {
    final visual = _visual;
    if (visual == null) return null;
    // A return uses the same independent spring coordinates. The native
    // route owns its lifetime; any retained foreground is paint-only.
    return DropletAnchoredUnfoldGeometry(
      anchor: visual.anchor,
      panel: visual.panel,
      lead: _isStretch ? _stretch.frame.open : _motion.lead.x,
      cross: _motion.cross.x,
      calm: _motion.calm.x,
      drop: _motion.drop.x,
      recoil: _motion.recoil.x,
      opening: _open,
      fromTop: widget.nativeBuilder != null,
      kind: _isStretch && !_separateTrigger
          ? DropletAnchoredUnfoldKind.grow
          : widget.kind,
      panelRadius: widget.panelRadius ?? 26,
      anchorRadius: widget.nativeTriggerRadius,
      stretchBridge: _isStretch ? _stretch.frame.bridge : null,
      stretchRecoil: _isStretch ? _stretch.frame.recoil : 0,
    );
  }

  Widget _overlay(BuildContext context) {
    final visual = _visual;
    final geometry = _geometry;
    return SizedBox.expand(
      key: _overlayKey,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Stack(
            children: [
              if (visual != null &&
                  geometry != null &&
                  !widget.material.isSolid &&
                  geometry.shadowProgress > 0)
                Positioned.fromRect(
                  rect: visual.bounds,
                  child: CustomPaint(
                    painter: _PanelExteriorShadow(
                      RRect.fromRectAndRadius(
                        geometry.body.shift(-visual.bounds.topLeft),
                        Radius.circular(geometry.radius),
                      ),
                      DropletTheme.brightnessOf(context),
                      geometry.shadowProgress,
                    ),
                  ),
                ),
              if (visual != null && geometry != null)
                Positioned.fromRect(
                  rect: visual.bounds,
                  child: ClipPath(
                    clipper: _separateTrigger
                        ? _TriggerCutout(
                            visual.anchor.shift(-visual.bounds.topLeft),
                            widget.nativeTriggerRadius,
                          )
                        : null,
                    clipBehavior: _separateTrigger ? Clip.antiAlias : Clip.none,
                    child: DropletCohesionSurface(
                      outputSize: visual.bounds.size,
                      geometry: geometry.geometry(
                        origin: visual.bounds.topLeft,
                      ),
                      source: visual.source,
                      material: widget.material,
                      rim: widget.rim,
                      quality: DropletTheme.of(context).quality,
                      prefilterFrost: true,
                    ),
                  ),
                ),
              if (visual != null &&
                  !_open &&
                  _isStretch &&
                  _stretch.listOpacity > 0 &&
                  _closingForeground.isNotEmpty &&
                  _closingForeground.every((part) => !part.probe._attached))
                Positioned.fromRect(
                  rect: visual.panel,
                  child: ClipRect(
                    child: Stack(
                      children: [
                        for (final part in _closingForeground)
                          Positioned.fromRect(
                            rect: part.rect.shift(-visual.panel.topLeft),
                            child: _NativeForegroundMotion(
                              visual: DropletPopupEntryVisual.stretch(
                                listOpacity: _stretch.listOpacity,
                                reveal: _stretch.frame.reveal,
                                index: part.index,
                              ),
                              child: RawImage(
                                image: part.image,
                                debugImageLabel: 'liquid-popup-foreground',
                                fit: BoxFit.fill,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sizeWatch(Widget child) =>
      NotificationListener<SizeChangedLayoutNotification>(
        onNotification: (_) {
          _schedule();
          return false;
        },
        child: SizeChangedLayoutNotifier(child: child),
      );

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final geometry = _geometry;
    final active = geometry != null;
    final menu = widget.nativeBuilder != null
        ? _sizeWatch(
            Opacity(
              key: _anchorKey,
              opacity: active && !_separateTrigger ? 0 : 1,
              alwaysIncludeSemantics: true,
              child: widget.nativeBuilder!(context, _nativeHandle),
            ),
          )
        : DropletRawMenu(
            clip: active ? Clip.none : Clip.hardEdge,
            controller: widget.controller,
            focusNode: widget.childFocusNode,
            offset: widget.alignmentOffset,
            consumeOutsideTap: widget.consumeOutsideTap,
            useRootOverlay: widget.useRootOverlay,
            crossAxisUnconstrained: widget.crossAxisUnconstrained,
            matchWidth: widget.matchWidth,
            onOpen: _onOpen,
            onClose: _onClose,
            label: widget.semanticLabel,
            style: widget.style,
            builder: (context, controller, child) => _sizeWatch(
              Opacity(
                key: _anchorKey,
                // Keep the real native trigger mounted and its semantics/focus intact.
                // The passive body owns the pixels during the unfold and return.
                opacity: active ? 0 : 1,
                alwaysIncludeSemantics: true,
                child:
                    widget.builder?.call(context, controller, child) ??
                    child ??
                    const SizedBox.shrink(),
              ),
            ),
            panel: widget.content == null
                ? null
                : DropletTheme(
                    data: theme,
                    child: _sizeWatch(
                      DropletAnimatedGlassPanel(
                        key: _panelKey,
                        shape: widget.shape,
                        material: widget.material,
                        unfolding: active,
                        child: _UnfoldContent(
                          geometry: geometry,
                          origin: _visual?.panel.topLeft,
                          child: Padding(
                            padding: widget.padding,
                            child: widget.content!,
                          ),
                        ),
                      ),
                    ),
                  ),
            child: widget.child,
          );
    return widget.useRootOverlay
        // ignore: deprecated_member_use
        ? OverlayPortal.targetsRootOverlay(
            controller: _portal,
            overlayChildBuilder: _overlay,
            child: menu,
          )
        : OverlayPortal(
            controller: _portal,
            overlayChildBuilder: _overlay,
            child: menu,
          );
  }

  @override
  void dispose() {
    _disposing = true;
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeEarlyKeyEventHandler(_observeKey);
    if (_byKey) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_observePointer);
    }
    _frames?.removeListener(_schedule);
    _sceneGeometry?.removeListener(_schedule);
    _ticker.dispose();
    _clearForeground();
    _visual?.source.image.dispose();
    _nativeActive.dispose();
    _nativeOpacity.dispose();
    super.dispose();
  }
}

class _UnfoldVisual {
  const _UnfoldVisual(
    this.anchor,
    this.panel,
    this.bounds,
    this.original,
    this.source,
  );
  final Rect anchor, panel, bounds;
  final ui.Image original;
  final DropletImageSource source;
}

// Keep the editable/native trigger live and readable through the overlay.
// The connecting neck and panel remain a single shaded glass surface.
/// The original CSS card shadow belongs to the moving panel, not a fixed
/// rectangle or the entire trigger/menu union. Cut out the caster so no
/// duplicate dark fill is painted through the glass.
class _PanelExteriorShadow extends CustomPainter {
  const _PanelExteriorShadow(this.panel, this.brightness, this.opacity);
  final RRect panel;
  final Brightness brightness;
  final double opacity;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(panel),
    );
    for (final layer in DropletPopupGlass.boxShadows(brightness)) {
      final paint = Paint()
        ..color = layer.color.withValues(alpha: layer.color.a * opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, layer.blurRadius / 2);
      canvas.drawRRect(panel.shift(layer.offset), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PanelExteriorShadow old) =>
      panel != old.panel ||
      brightness != old.brightness ||
      opacity != old.opacity;
}

class _TriggerCutout extends CustomClipper<Path> {
  const _TriggerCutout(this.anchor, this.radius);
  final Rect anchor;
  final double? radius;

  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(
      RRect.fromRectAndRadius(
        anchor,
        Radius.circular(radius ?? anchor.shortestSide / 2),
      ),
    );

  @override
  bool shouldReclip(_TriggerCutout old) =>
      old.anchor != anchor || old.radius != radius;
}

/// A native route exposes individual rows, MenuAnchor exposes a whole panel.
/// Transform either around the same panel center without moving hit targets.
class _UnfoldContent extends StatelessWidget {
  const _UnfoldContent({
    required this.geometry,
    required this.origin,
    required this.child,
  });
  final DropletAnchoredUnfoldGeometry? geometry;
  final Offset? origin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final g = geometry;
    final opacity = g?.contentOpacity ?? 1.0;
    final blur = g?.contentBlur ?? 0.0;
    final local = origin ?? g?.panel.topLeft ?? Offset.zero;
    final morph = g?.kind == DropletAnchoredUnfoldKind.morph;
    final scale = g?.contentScale ?? const Offset(1, 1);
    final delta = morph ? g!.body.center - g.panel.center : Offset.zero;
    return ClipPath(
      clipBehavior: g == null ? Clip.none : Clip.antiAlias,
      clipper: g == null
          ? null
          : _UnfoldPanelClipper(g.body.shift(-local), g.radius),
      child: Opacity(
        opacity: opacity,
        alwaysIncludeSemantics: true,
        child: Transform(
          transformHitTests: false,
          origin: g == null ? null : g.panel.center - local,
          transform: Matrix4.translationValues(delta.dx, delta.dy, 0)
            ..scaleByDouble(scale.dx, scale.dy, 1, 1),
          child: ImageFiltered(
            // Upstream SOFT_MIN is measured in physical pixels.
            enabled:
                opacity > 0 &&
                blur * MediaQuery.devicePixelRatioOf(context) >= 2,
            imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _UnfoldPanelClipper extends CustomClipper<Path> {
  const _UnfoldPanelClipper(this.body, this.radius);
  final Rect body;
  final double radius;

  @override
  Path getClip(Size size) =>
      Path()..addRRect(RRect.fromRectAndRadius(body, Radius.circular(radius)));

  @override
  bool shouldReclip(_UnfoldPanelClipper oldClipper) =>
      oldClipper.body != body || oldClipper.radius != radius;
}

/// Internal adapter for native popup routes and select-only dropdowns.
/// Nothing here handles selection or closes the menu on a user's behalf.
/// Row probes only observe the marked Widgets panel's laid-out bounds.
class DropletNativeUnfoldHandle {
  DropletNativeUnfoldHandle._(this._state);

  final _DropletAnchoredUnfoldState _state;
  bool get ready => !_state._disposing && _state._nativeReady;
  bool get active => !_state._disposing && _state._visual != null;

  // The select highlights the active keyboard choice with its own
  // background. Fade that layer on the same clock as the probed label.
  double rowOpacity(int index) {
    if (active) return _state._stretch.rowOpacity(index);
    return ready && (!_state._open || _state._eligible) ? 0 : 1;
  }

  void opened() => _state._onOpen();
  void closed() => _state._onClose();

  /// Stable logical count (including separators) for the reveal queue.
  void setEntryCount(int count) => _state._stretchItemCount = count;

  /// Keep the native trigger and its focus/text state mounted across optical
  /// frames. Only its independent decorative backing is suppressed.
  Widget trigger({
    required Widget child,
    required ShapeBorder shape,
    DropletMaterial? material,
  }) => DropletGlassTrigger(
    shape: shape,
    material: material,
    hidden: active && !_state._separateTrigger,
    child: child,
  );

  /// A select probe is inside a DropletMenuItemButton; a route probe
  /// wraps an entire DropletPopupMenuEntry. The latter may require a per-row fallback
  /// because the route's transparent panel decoration is fixed at push.
  Widget probe(
    Widget child, {
    required bool menuItem,
    Color? fallback,
    int? index,
    bool measurePanel = true,
  }) => _NativeUnfoldProbe(
    handle: this,
    menuItem: menuItem,
    fallback: fallback,
    index: index,
    measurePanel: measurePanel,
    child: child,
  );
}

/// Cohesion only supports circular equal-radius corners. Caller-defined
/// asymmetric, elliptical or stroked shapes keep their native presentation.
double? dropletUnfoldUniformRadius(
  ShapeBorder? shape,
  TextDirection direction, {
  double defaultRadius = 24,
}) {
  if (shape == null) return defaultRadius;
  if (shape is! RoundedRectangleBorder ||
      shape.side.style != BorderStyle.none) {
    return null;
  }
  final corners = shape.borderRadius.resolve(direction);
  final radius = corners.topLeft.x;
  if (!radius.isFinite || radius < 0) return null;
  return [
        corners.topLeft,
        corners.topRight,
        corners.bottomLeft,
        corners.bottomRight,
      ].every((r) => r.x == radius && r.y == radius)
      ? radius
      : null;
}

class _NativeUnfoldProbe extends StatefulWidget {
  const _NativeUnfoldProbe({
    required this.handle,
    required this.menuItem,
    required this.fallback,
    required this.index,
    required this.measurePanel,
    required this.child,
  });

  final DropletNativeUnfoldHandle handle;
  final bool menuItem;
  final Color? fallback;
  final int? index;
  final bool measurePanel;
  final Widget child;

  @override
  State<_NativeUnfoldProbe> createState() => _NativeUnfoldProbeState();
}

class _NativeUnfoldProbeState extends State<_NativeUnfoldProbe> {
  bool _attached = false;
  Offset? _rowOrigin;
  bool _measuring = true;
  final _foregroundKey = GlobalKey();

  _RenderNativeForegroundBoundary? get foregroundBox {
    final box = _foregroundKey.currentContext?.findRenderObject();
    return box is _RenderNativeForegroundBoundary && box.attached && box.hasSize
        ? box
        : null;
  }

  _NativeForegroundBoundary? get foregroundWidget {
    final w = _foregroundKey.currentWidget;
    return w is _NativeForegroundBoundary ? w : null;
  }

  void _attach() {
    final host = widget.handle._state;
    if (host._disposing) return;
    _attached = true;
    host._nativeProbes.add(this);
    host._schedule();
  }

  void _detach(DropletNativeUnfoldHandle handle) {
    _attached = false;
    final host = handle._state;
    host._nativeProbes.remove(this);
    host._schedule();
  }

  @override
  void initState() {
    super.initState();
    _attach();
    // The native route lays out one frame before its optical bounds exist.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _measuring = false);
    });
  }

  @override
  void didUpdateWidget(_NativeUnfoldProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.handle != widget.handle) {
      _detach(oldWidget.handle);
      _attach();
    }
  }

  @override
  void activate() {
    super.activate();
    _attach();
  }

  @override
  void deactivate() {
    _detach(widget.handle);
    super.deactivate();
  }

  RenderBox? panelBox() {
    if (!mounted || !_attached) return null;
    RenderBox? result;
    var foundRow = !widget.menuItem;
    var hidden = false;
    context.visitAncestorElements((element) {
      final w = element.widget;
      if (w is Offstage && w.offstage || w is Visibility && !w.visible) {
        hidden = true;
        return false;
      }
      if (w is DropletMenuItemButton) foundRow = true;
      if (w is Overlay) return false;
      if (foundRow && result == null && w is DropletPopupPanelMarker) {
        final object = element.findRenderObject();
        if (object is RenderBox &&
            object.attached &&
            object.hasSize &&
            object.size.isFinite &&
            !object.size.isEmpty) {
          result = object;
        }
      }
      return true;
    });
    return hidden ? null : result;
  }

  @override
  Widget build(BuildContext context) {
    final fallback = widget.fallback;
    final host = widget.handle._state;
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        host._schedule();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: host._disposing
            ? widget.child
            : ValueListenableBuilder<bool>(
                valueListenable: host._nativeActive,
                child: widget.child,
                builder: (context, active, child) => ColoredBox(
                  color: active || _measuring
                      ? const Color(0x00000000)
                      : fallback ?? const Color(0x00000000),
                  child: ValueListenableBuilder<(double, double?, Rect?)>(
                    valueListenable: host._nativeOpacity,
                    child: child,
                    builder: (context, fade, child) {
                      if (!active && _measuring && widget.handle.ready) {
                        return Opacity(
                          opacity: 0,
                          alwaysIncludeSemantics: true,
                          child: child,
                        );
                      }
                      final stretch =
                          active && fade.$2 != null && widget.index != null;
                      if (!host._isStretch) {
                        return _UnfoldContent(
                          geometry: active ? host._geometry : null,
                          origin: _rowOrigin,
                          child: child!,
                        );
                      }
                      final visual = stretch
                          ? DropletPopupEntryVisual.stretch(
                              listOpacity: fade.$1,
                              reveal: fade.$2!,
                              index: widget.index!,
                            )
                          : DropletPopupEntryVisual.settled;
                      return _NativeForegroundMotion(
                        visual: visual,
                        child: _NativeForegroundBoundary(
                          key: _foregroundKey,
                          optical: stretch,
                          opacity: visual.opacity,
                          child: child!,
                        ),
                      );
                    },
                  ),
                ),
              ),
      ),
    );
  }

  @override
  void dispose() {
    if (_attached) _detach(widget.handle);
    super.dispose();
  }
}

/// Preserve layout and native hit targets while painting the authored rise.
class _NativeForegroundMotion extends StatelessWidget {
  const _NativeForegroundMotion({required this.visual, required this.child});

  final DropletPopupEntryVisual visual;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: visual.opacity,
    alwaysIncludeSemantics: true,
    child: Transform.translate(
      offset: Offset(0, visual.dy),
      transformHitTests: false,
      child: child,
    ),
  );
}

class _NativeForegroundBoundary extends SingleChildRenderObjectWidget {
  const _NativeForegroundBoundary({
    super.key,
    required this.optical,
    required this.opacity,
    required super.child,
  });

  final bool optical;
  final double opacity;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNativeForegroundBoundary();
}

class _RenderNativeForegroundBoundary extends RenderRepaintBoundary {
  OffsetLayer? get paintedLayer {
    final current = layer;
    return current is OffsetLayer &&
            current.attached &&
            current.hasChildren &&
            current.supportsRasterization()
        ? current
        : null;
  }
}

class _NativeForegroundObservation {
  _NativeForegroundObservation(
    this.probe,
    this.rect,
    this.index,
    this.dpr,
    OffsetLayer layer,
  ) : layer = LayerHandle<OffsetLayer>(layer);
  final _NativeUnfoldProbeState probe;
  final Rect rect;
  final int index;
  final double dpr;
  final LayerHandle<OffsetLayer> layer;
}

class _NativeForegroundImage {
  const _NativeForegroundImage(this.probe, this.rect, this.index, this.image);
  final _NativeUnfoldProbeState probe;
  final Rect rect;
  final int index;
  final ui.Image image;
}
