part of 'droplet_toast.dart';

enum DropletToastSide { top, bottom }

enum DropletToastAlign { start, center, end }

/// Which surface warps and ripples when a toast arrives in [DropletToastScope].
enum DropletToastRippleTarget {
  /// Ripples the nearest enclosing [DropletPageOpticsHost], falling back to the
  /// scope's own child if no host is mounted.
  nearestHost,

  /// Ripples the outermost [DropletPageOpticsHost] (the full page/viewport),
  /// falling back to the scope's own child if no host is mounted.
  rootHost,

  /// Always ripples strictly this [DropletToastScope]'s own child.
  localScope,

  /// Disables the arrival ripple.
  none,
}

/// Lifetime of one notification, including its time waiting for a visible
/// slot. Its completion uses the same reason vocabulary as native SnackBars.
class DropletToastHandle {
  DropletToastHandle._(this._entry);
  final _ScopedToast _entry;

  Future<DropletSnackBarClosedReason> get closed => _entry.completion.future;

  void close([
    DropletSnackBarClosedReason reason = DropletSnackBarClosedReason.hide,
  ]) => _entry.owner?._dismiss(_entry, reason);

  /// Replace a loading notification in place without adding another item.
  /// Restarts its timer using the replacement's duration/persistence.
  void replace(DropletToast toast) => _entry.owner?._replace(_entry, toast);
}

/// Explicit owner of one local stack. A controller may attach to one scope
/// at a time. Handles become inert and complete when that scope is removed.
class DropletToastController {
  _DropletToastScopeState? _state;

  DropletToastHandle show(
    DropletToast toast, {
    AnimationStyle? animationStyle,
  }) {
    final state = _state;
    if (state == null || !state.mounted) {
      throw StateError(
        'DropletToastController has no mounted DropletToastScope.',
      );
    }
    return state._show(toast, animationStyle);
  }

  void clear() => _state?._clear();
}

/// A bounded notification region above a live child. It owns its own queue,
/// unlike [DropletToast.show], and never alters a DropletNotificationHost's queue.
///
/// The scope captures only its child, never the notification overlay, for
/// optional Gather arrivals. Place it around the actual page or demo to
/// which the notifications belong. The child must have finite dimensions.
class DropletToastScope extends StatefulWidget {
  const DropletToastScope({
    super.key,
    required this.child,
    this.controller,
    this.side = DropletToastSide.top,
    this.align = DropletToastAlign.end,
    this.maxVisible = 3,
    this.offset = 16,
    this.width = 360,
    this.expanded = false,
    this.gather = true,
    this.rippleTarget = DropletToastRippleTarget.nearestHost,
    this.useOverlay = false,
    this.title,
    this.showLessLabel = 'Show less',
    this.clearLabel = 'Clear',
    this.expandLabel = 'Expand notifications',
  }) : assert(maxVisible >= 1 && maxVisible <= 8),
       assert(offset >= 0 && offset < double.infinity),
       assert(width > 0 && width < double.infinity);

  final Widget child;
  final DropletToastController? controller;
  final DropletToastSide side;
  final DropletToastAlign align;
  final int maxVisible;
  final double offset, width;
  final bool expanded, gather;

  /// Controls which enclosing surface ripples on toast arrival (nearest
  /// [DropletPageOpticsHost], root page host, local scope, or none).
  final DropletToastRippleTarget rippleTarget;

  /// When true, renders the toast stack in an [OverlayPortal] pinned to the
  /// viewport edge (matching upstream fixed-viewport toasts) and dismisses
  /// competing overlay corners automatically.
  final bool useOverlay;
  final Widget? title;
  final String showLessLabel, clearLabel, expandLabel;

  static DropletToastController of(BuildContext context) {
    final result = maybeOf(context);
    if (result == null) {
      throw FlutterError('No DropletToastScope above this context.');
    }
    return result;
  }

  static DropletToastController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_ToastScopeAccess>()?.controller;

  @override
  State<DropletToastScope> createState() => _DropletToastScopeState();
}

class _ToastScopeAccess extends InheritedWidget {
  const _ToastScopeAccess({required this.controller, required super.child});
  final DropletToastController controller;

  @override
  bool updateShouldNotify(_ToastScopeAccess oldWidget) =>
      oldWidget.controller != controller;
}

class _ScopedToast {
  _ScopedToast(this.owner, this.toast, this.style);

  _DropletToastScopeState? owner;
  DropletToast toast;
  final AnimationStyle? style;
  final completion = Completer<DropletSnackBarClosedReason>();
  final focus = FocusNode(debugLabel: 'Liquid toast');
  final layoutKey = GlobalKey();
  final activeTime = WidgetsBinding.instance.samplingClock.stopwatch();
  Duration get remaining => toast.duration - activeTime.elapsed;
  bool arrived = false, leaving = false;
  bool waitForGather = false;
  bool actionTaken = false;
  double height = 72;
  DropletSnackBarClosedReason? reason;
  Offset swipeTarget = Offset.zero;
  _ToastPlacement? held;

  bool get persistent => toast.persist ?? toast.action != null;

  void complete(DropletSnackBarClosedReason reason) {
    owner = null;
    if (!completion.isCompleted) completion.complete(reason);
  }
}

/// The measured stack geometry (pinned PLACE/FROM_TOP/FROM_BOTTOM).
class _ToastPlacement {
  const _ToastPlacement(this.top, this.height, this.scale, this.index);
  final double top, height, scale;
  final int index;
}

class _DropletToastScopeState extends State<DropletToastScope>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _owned = DropletToastController();
  final _page = GlobalKey();
  final _stackKey = GlobalKey();
  final _regionFocus = FocusNode(debugLabel: 'Liquid notifications');
  final _visible = <_ScopedToast>[];
  final _waiting = <_ScopedToast>[];
  final _placements = <_ScopedToast, _ToastPlacement>{};
  final _dragging = <_ScopedToast>{};
  final _scroll = ScrollController();
  final _overlayPortal = OverlayPortalController();
  // Pinned useOneStand behavior is per viewport and placement. Two queues
  // on one corner coexist; an arrival elsewhere dismisses both.
  static final _stands = Expando<Set<_DropletToastScopeState>>();
  OverlayState? _standOverlay;

  void _leaveStand() {
    final overlay = _standOverlay;
    if (overlay != null) _stands[overlay]?.remove(this);
    _standOverlay = null;
  }

  void _presentOverlay({required bool newArrival}) {
    final overlay = Overlay.of(context);
    if (!identical(_standOverlay, overlay)) {
      _leaveStand();
      _standOverlay = overlay;
      (_stands[overlay] ??= <_DropletToastScopeState>{}).add(this);
    }
    if (newArrival) {
      for (final other in _stands[overlay]!) {
        if (other._visible.isNotEmpty &&
            (other.widget.side != widget.side ||
                other.widget.align != widget.align)) {
          other._clear();
        }
      }
    }
    if (!_overlayPortal.isShowing) _overlayPortal.show();
  }

  late final AnimationController _gatherClock;
  Timer? _timer, _gatherLead, _gatherDeadline;
  ui.Image? _gatherImage;
  PageGatherField? _field;
  double _gatherFrom = 0;
  Size _viewport = Size.zero;
  bool _listed = false, _hovered = false, _focused = false;
  bool _collapsedByUser = false, _tickerEnabled = true;
  bool _foreground = true, _reduced = false, _ready = false;
  bool _preparing = false, _captureAllowed = true, _disposing = false;
  bool _inDeadline = false;
  int _generation = 0;
  _ScopedToast? _candidate;

  DropletToastController get _controller => widget.controller ?? _owned;
  List<_ScopedToast> get _active =>
      _visible.where((entry) => !entry.leaving).toList(growable: false);
  bool get _open => widget.expanded || (_listed && _visible.length > 1);
  bool get _paused =>
      !_foreground ||
      !_tickerEnabled ||
      _hovered ||
      _focused ||
      _dragging.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _attach(_controller);
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _gatherClock = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1460),
    )..addListener(_gatherTick);
  }

  void _attach(DropletToastController controller) {
    if (controller._state != null && controller._state != this) {
      throw StateError('A toast controller cannot own two mounted scopes.');
    }
    controller._state = this;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reduced = dropletReducedMotion(context);
    _captureAllowed =
        widget.gather &&
        _tickerEnabled &&
        !_reduced &&
        !(MediaQuery.maybeHighContrastOf(context) ?? false);
    if (!_captureAllowed) _cancelGather();
    if (_captureAllowed && !_ready && !_preparing) {
      _preparing = true;
      DropletGatherSurface.precache().then<void>(
        (_) {
          if (mounted && !_disposing) {
            _preparing = false;
            _ready = true;
          }
        },
        onError: (Object _, StackTrace _) {
          if (mounted) _preparing = false;
        },
      );
    }
    _syncTimer();
  }

  @override
  void didUpdateWidget(DropletToastScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.useOverlay != widget.useOverlay) {
      if (!widget.useOverlay) {
        _leaveStand();
      } else if (_visible.isNotEmpty) {
        // The new portal attaches after this build. Moving a live queue
        // changes its presentation, not its handles or arrival sequence.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && widget.useOverlay && _visible.isNotEmpty) {
            _presentOverlay(newArrival: false);
          }
        });
      }
    }
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _owned)._state = null;
      _attach(_controller);
    }
    if (!widget.gather ||
        oldWidget.side != widget.side ||
        oldWidget.align != widget.align ||
        oldWidget.width != widget.width ||
        oldWidget.offset != widget.offset) {
      _cancelGather();
    }
    if (widget.maxVisible < oldWidget.maxVisible) {
      final keep = _active;
      for (final entry in keep.skip(widget.maxVisible).toList().reversed) {
        entry.activeTime.stop();
        _visible.remove(entry);
        _placements.remove(entry);
        _dragging.remove(entry);
        if (identical(_candidate, entry)) _cancelGather();
        entry.waitForGather = false;
        entry.arrived = false;
        _waiting.insert(0, entry);
      }
    }
    _promote();
    _syncTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground && (_gatherImage != null || _candidate != null)) {
      setState(_cancelGather);
    }
    _syncTimer();
  }

  DropletToastHandle _show(DropletToast toast, AnimationStyle? style) {
    if (widget.useOverlay) _presentOverlay(newArrival: true);
    final entry = _ScopedToast(this, toast, style);
    setState(() {
      // Bound pending storage as well as optical/visible work. A saturated
      // queue discards the oldest still-waiting entry, completing its handle.
      if (_waiting.length >= 64) {
        final dropped = _waiting.removeAt(0);
        dropped.complete(DropletSnackBarClosedReason.remove);
        dropped.focus.dispose();
      }
      _waiting.add(entry);
      _promote();
    });
    _syncTimer();
    return DropletToastHandle._(entry);
  }

  void _promote() {
    while (_waiting.isNotEmpty && _visible.length < widget.maxVisible) {
      final next = _waiting.removeAt(0);
      next.waitForGather = false;
      _visible.insert(0, next);
      _requestGather(next);
    }
  }

  void _replace(_ScopedToast entry, DropletToast toast) {
    if (entry.owner != this || entry.leaving) return;
    setState(() {
      entry.toast = toast;
      entry.activeTime.reset();
      entry.actionTaken = false;
    });
    _syncTimer();
  }

  void _clear() {
    if (_disposing || !mounted) return;
    setState(() {
      _cancelGather();
      for (final entry in _waiting) {
        entry.complete(DropletSnackBarClosedReason.dismiss);
        entry.focus.dispose();
      }
      _waiting.clear();
      for (final entry in _active) {
        _markLeaving(entry, DropletSnackBarClosedReason.dismiss);
      }
    });
    _syncTimer();
  }

  void _markLeaving(_ScopedToast entry, DropletSnackBarClosedReason reason) {
    entry.activeTime.stop();
    final placement = _placements[entry];
    final card = entry.layoutKey.currentContext?.findRenderObject();
    final stack = _stackKey.currentContext?.findRenderObject();
    // Freeze the currently laid-out position even during an unfolding
    // transition rather than sending an exiting card to its destination.
    entry.held =
        placement != null &&
            card is RenderBox &&
            card.attached &&
            card.hasSize &&
            stack is RenderBox &&
            stack.attached &&
            stack.hasSize
        ? _ToastPlacement(
            stack.globalToLocal(card.localToGlobal(Offset.zero)).dy,
            card.size.height,
            placement.scale,
            placement.index,
          )
        : placement;
    entry.leaving = true;
    entry.reason = reason;
    _dragging.remove(entry);
    if (identical(_candidate, entry)) _cancelGather();
    if (entry.held == null ||
        _cardWidth(_viewport) < 1 ||
        _viewport.height - 2 * widget.offset < 1) {
      // Show and close may occur in the same event before the first layout.
      _visible.remove(entry);
      _placements.remove(entry);
      entry.complete(reason);
      if (card == null) {
        entry.focus.dispose();
      } else {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => entry.focus.dispose(),
        );
      }
    }
  }

  void _dismiss(
    _ScopedToast entry,
    DropletSnackBarClosedReason reason, {
    Offset swipe = Offset.zero,
  }) {
    if (_disposing || !mounted || entry.owner != this || entry.leaving) return;
    if (_waiting.remove(entry)) {
      entry.complete(reason);
      entry.focus.dispose();
      return;
    }
    setState(() {
      entry.swipeTarget = swipe;
      _markLeaving(entry, reason);
      _promote();
    });
    _syncTimer();
  }

  void _gone(_ScopedToast entry) {
    if (!mounted || _disposing || !_visible.contains(entry)) return;
    setState(() {
      _visible.remove(entry);
      _placements.remove(entry);
      _dragging.remove(entry);
      entry.complete(entry.reason ?? DropletSnackBarClosedReason.hide);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => entry.focus.dispose(),
      );
      _promote();
      if (_visible.length < 2) _listed = false;
      if (_visible.isEmpty) {
        _hovered = false;
        _focused = false;
      }
    });
    _syncTimer();
  }

  void _arrived(_ScopedToast entry) {
    if (!mounted ||
        _disposing ||
        entry.leaving ||
        entry.owner != this ||
        entry.arrived) {
      return;
    }
    entry.arrived = true;
    _syncTimer();
  }

  void _onDeadline() {
    _timer = null;
    if (_disposing) return;
    _inDeadline = true;
    try {
      final expired = _active
          .where(
            (entry) =>
                entry.arrived &&
                !entry.persistent &&
                entry.remaining <= Duration.zero,
          )
          .toList(growable: false);
      for (final entry in expired) {
        if (entry.owner == this && !entry.leaving) {
          _dismiss(entry, DropletSnackBarClosedReason.timeout);
        }
      }
    } finally {
      _inDeadline = false;
    }
    _syncTimer();
  }

  // Each arrival has its own active time, but only the earliest expiry
  // needs a timer. Recompute once after a batch of simultaneous dismissals.
  void _syncTimer() {
    if (_inDeadline) return;
    _timer?.cancel();
    _timer = null;
    if (_disposing) return;
    final paused = _paused;
    Duration? earliest;
    for (final entry in _visible) {
      if (paused || entry.leaving || !entry.arrived || entry.persistent) {
        entry.activeTime.stop();
        continue;
      }
      entry.activeTime.start();
      final left = entry.remaining;
      if (earliest == null || left < earliest) earliest = left;
    }
    if (earliest == null) return;
    // Timer truncates sub-millisecond durations. Round up to avoid waking
    // just before a deadline and rearming with a zero delay.
    final ms = (earliest.inMicroseconds + 999) ~/ 1000;
    _timer = Timer(Duration(milliseconds: ms), _onDeadline);
  }

  void _setHovered(bool value) {
    _hovered = value;
    _syncTimer();
  }

  void _setFocused(bool value) {
    _focused = value;
    if (!value) _collapsedByUser = false;
    if (value &&
        !_collapsedByUser &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional) {
      _expand();
    }
    _syncTimer();
  }

  void _setDragging(_ScopedToast entry, bool value) {
    if (value) {
      _dragging.add(entry);
    } else {
      _dragging.remove(entry);
    }
    _syncTimer();
  }

  void _expand() {
    if (_open || _active.length < 2 || _disposing) return;
    _collapsedByUser = false;
    setState(() => _listed = true);
  }

  void _collapse() {
    if (widget.expanded || !_listed || _disposing) return;
    // The rear content is about to become inaccessible; keep keyboard
    // focus on the front rather than a disappearing action or header.
    _collapsedByUser = true;
    _active.firstOrNull?.focus.requestFocus();
    setState(() => _listed = false);
  }

  void _focusNotifications() {
    if (_active.isEmpty) return;
    _expand();
    _active.first.focus.requestFocus();
  }

  void _measure(_ScopedToast entry, double height) {
    if (!mounted ||
        _disposing ||
        entry.leaving ||
        entry.owner != this ||
        !height.isFinite ||
        height <= 0 ||
        (height - entry.height).abs() < .1) {
      return;
    }
    setState(() => entry.height = height);
  }

  void _releaseImage() {
    final image = _gatherImage;
    _gatherImage = null;
    _field = null;
    if (image != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
    }
  }

  void _cancelGather() {
    _generation++;
    _gatherLead?.cancel();
    _gatherLead = null;
    _gatherDeadline?.cancel();
    _gatherDeadline = null;
    _candidate = null;
    _gatherClock.stop();
    _gatherFrom = 0;
    _releaseImage();
  }

  void _gatherTick() {
    if (!mounted || _disposing || _gatherImage == null) return;
    setState(() {
      if (_gatherClock.isCompleted) {
        _candidate = null;
        _gatherFrom = 0;
        _releaseImage();
      }
    });
  }

  DropletPageOpticsHostState? _resolveOpticsHost() {
    if (!widget.gather ||
        widget.rippleTarget == DropletToastRippleTarget.none ||
        widget.rippleTarget == DropletToastRippleTarget.localScope) {
      return null;
    }
    return DropletPageOpticsHost.maybeOf(
      context,
      root: widget.rippleTarget == DropletToastRippleTarget.rootHost,
    );
  }

  void _requestGather(_ScopedToast entry) {
    if (!widget.gather ||
        widget.rippleTarget == DropletToastRippleTarget.none ||
        !_captureAllowed ||
        !_foreground ||
        entry.style?.duration == Duration.zero) {
      _cancelGather();
      return;
    }
    final host = _resolveOpticsHost();
    if (host != null) {
      _cancelGather();
      entry.waitForGather = true;
      _candidate = entry;
      final epoch = _generation;
      _gatherLead = Timer(const Duration(milliseconds: 48), () {
        if (!mounted || _disposing || _generation != epoch || entry.leaving) {
          return;
        }
        final globalCenter = _globalLandingCenter(entry);
        if (globalCenter != null) {
          // The pinned implementation excludes the live toaster region. An
          // overlay above this host already paints in front. For an inline
          // stack (or a nested overlay below the host), never sample OVER the
          // visible cards with the pre-arrival page image. Use actual card
          // bounds, not the full-height transparent interaction region.
          final keep = _liveStackInside(host);
          unawaited(
            host.gatherAt(
              globalCenter,
              haze: 40,
              keepGlobal: keep,
              keepRadius: keep == null ? 0 : 22,
            ),
          );
        }
      });
      return;
    }

    // Local scope gather fallback with seamless handoff from any in-flight
    // gather depth (matches glass-gather.ts:520).
    final prevField = _field;
    final prevGather = prevField != null && _gatherImage != null
        ? (PageGatherFrame.at(
                Duration(microseconds: (_gatherClock.value * 1460000).round()),
                prevField.reach,
                from: _gatherFrom,
              )?.gather ??
              0.0)
        : 0.0;
    _cancelGather();
    _gatherFrom = prevGather;
    if (!_ready || _viewport.isEmpty || !_viewport.isFinite) {
      return;
    }
    entry.waitForGather = true;
    _candidate = entry;
    final epoch = _generation;
    _gatherLead = Timer(const Duration(milliseconds: 48), () {
      unawaited(_capture(entry, epoch));
    });
    // Never begin a stale lean after the card has already begun to rise.
    _gatherDeadline = Timer(const Duration(milliseconds: 228), () {
      if (mounted && _generation == epoch && _gatherImage == null) {
        _cancelGather();
      }
    });
  }

  Rect? _liveStackInside(DropletPageOpticsHostState host) {
    final surface = host.context.findRenderObject();
    if (surface == null) return null;
    Rect? kept;
    for (final notice in _visible) {
      final card = notice.layoutKey.currentContext?.findRenderObject();
      if (card is! RenderBox || !card.attached || !card.hasSize) continue;
      // A portalled card may be a descendant in the Element tree but paints
      // outside this host. The RenderObject chain distinguishes those cases.
      RenderObject? ancestor = card;
      while (ancestor != null && ancestor != surface) {
        ancestor = ancestor.parent;
      }
      if (ancestor == null) continue;
      final box = MatrixUtils.transformRect(
        card.getTransformTo(null),
        Offset.zero & card.size,
      );
      if (!box.isFinite || box.isEmpty) continue;
      kept = kept?.expandToInclude(box) ?? box;
    }
    return kept;
  }

  Offset? _globalLandingCenter(_ScopedToast entry) {
    final space = widget.useOverlay
        ? _standOverlay?.context.findRenderObject()
        : _page.currentContext?.findRenderObject();
    if (space is! RenderBox || !space.attached || !space.hasSize) return null;
    final size = widget.useOverlay ? space.size : _viewport;
    if (size.isEmpty || !size.isFinite) return null;
    final width = _cardWidth(size);
    final left = _cardLeft(size, width);
    final placement = _placements[entry];
    final available = math.max(0.0, size.height - 2 * widget.offset);
    final top = placement != null
        ? widget.offset + placement.top + placement.height / 2
        : widget.side == DropletToastSide.bottom
        ? widget.offset + available - 36
        : widget.offset + 36;
    final local = Offset(left + width / 2, top.clamp(0.0, size.height));
    return space.localToGlobal(local);
  }

  bool _captureValid(_ScopedToast entry, int epoch, Size size) =>
      mounted &&
      !_disposing &&
      _generation == epoch &&
      _candidate == entry &&
      _foreground &&
      !entry.leaving &&
      !entry.arrived &&
      _captureAllowed &&
      widget.gather &&
      size == _viewport;

  // Do NOT cancel active gathers when child controls (such as DropletButton)
  // repaint their press-release springs; upstream glass-gather.ts only
  // cancels on scroll/resize.
  Future<void> _capture(_ScopedToast entry, int epoch) async {
    final size = _viewport;
    if (!_captureValid(entry, epoch, size)) return;
    final boundary = _page.currentContext?.findRenderObject();
    if (boundary is! _RenderToastPageBoundary ||
        !boundary.canCapture ||
        !boundary.attached ||
        !boundary.hasSize ||
        boundary.size != size ||
        size.shortestSide < 8 ||
        size.longestSide > pageMaxExtent) {
      return;
    }
    final ratio = math.min(
      math.min(1.5, MediaQuery.devicePixelRatioOf(context)),
      math.sqrt(2000000 / (size.width * size.height)),
    );
    if (ratio < .5 ||
        (size.width * ratio).ceil() * (size.height * ratio).ceil() > 2000000) {
      return;
    }
    ui.Image? image;
    try {
      image = await boundary.toImage(pixelRatio: ratio);
      if (!_captureValid(entry, epoch, size)) {
        return;
      }
      final placement = _placements[entry];
      if (placement == null) return;
      final width = _cardWidth(size);
      final x = _cardLeft(size, width) + width / 2;
      final y = (widget.offset + placement.top + placement.height / 2).clamp(
        0.0,
        size.height,
      );
      final field = PageGatherField(
        viewportWidth: size.width,
        viewportHeight: size.height,
        origin: (x: x, y: y),
        haze: 40,
      );
      if (field.bounds == null) return;
      final captured = image;
      setState(() {
        _releaseImage();
        _gatherImage = captured;
        _field = field;
      });
      image = null;
      _gatherDeadline?.cancel();
      _gatherDeadline = null;
      _gatherClock.forward(from: 0);
    } catch (_) {
      // Capture failure leaves the real live child and the toast intact.
    } finally {
      image?.dispose();
    }
  }

  double _cardWidth(Size size) =>
      math.min(widget.width, math.max(0.0, size.width - 2 * widget.offset));

  double _cardLeft(Size size, double width) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return switch (widget.align) {
      DropletToastAlign.center => (size.width - width) / 2,
      DropletToastAlign.start =>
        rtl ? size.width - width - widget.offset : widget.offset,
      DropletToastAlign.end =>
        rtl ? widget.offset : size.width - width - widget.offset,
    };
  }

  void _resize(Size size) {
    if (_viewport == size) return;
    _viewport = size;
    final generation = _generation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_disposing && generation == _generation) {
        if (_field != null || _candidate != null) setState(_cancelGather);
      }
    });
  }

  double _layout(Size size, double cardCap) {
    final active = _active;
    if (active.isEmpty) {
      return _visible.fold<double>(0, (height, e) {
        final p = e.held;
        return p == null ? height : math.max(height, p.top + p.height);
      });
    }
    final head = _open && active.length > 1 ? 54.0 : 0.0;
    final frontHeight = active.first.height.clamp(1.0, cardCap);
    double total = head;
    if (_open) {
      for (var i = 0; i < active.length; i++) {
        final height = active[i].height.clamp(1.0, cardCap);
        _placements[active[i]] = _ToastPlacement(total, height, 1, i);
        total += height + (i == active.length - 1 ? 0 : 10);
      }
    } else {
      total = frontHeight + (active.length - 1) * 10;
      for (var i = 0; i < active.length; i++) {
        _placements[active[i]] = _ToastPlacement(
          i * 10,
          frontHeight,
          1 - i * .05,
          i,
        );
      }
    }
    final available = math.max(0.0, size.height - 2 * widget.offset);
    final origin = widget.side == DropletToastSide.bottom
        ? math.max(0.0, available - total)
        : 0.0;
    for (final entry in active) {
      final p = _placements[entry]!;
      _placements[entry] = _ToastPlacement(
        p.top + origin,
        p.height,
        p.scale,
        p.index,
      );
    }
    return total;
  }

  Widget _header() {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final pillBg = dark ? const Color(0xD91A1B1E) : const Color(0xE6FFFFFF);
    final pillFg = dark ? const Color(0xffffffff) : const Color(0xFF171717);
    final pillBorder = dark ? const Color(0x33FFFFFF) : const Color(0x18000000);
    Widget pill({
      required VoidCallback onPressed,
      required Widget child,
      String? tooltip,
    }) {
      final btn = Semantics(
        button: true,
        child: FocusableActionDetector(
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                onPressed();
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: onPressed,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: ShapeDecoration(
                  color: pillBg,
                  shape: StadiumBorder(
                    side: BorderSide(color: pillBorder, width: 0.5),
                  ),
                  shadows: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 12,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: pillFg,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: pillFg, size: 16),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return tooltip == null ? btn : DropletTooltip(label: tooltip, child: btn);
    }

    return SizedBox(
      height: 44,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              constraints.maxWidth < 260 ||
              MediaQuery.textScalerOf(context).scale(14) > 19;
          return Row(
            children: [
              Expanded(
                child: ClipRect(child: widget.title ?? const SizedBox.shrink()),
              ),
              if (!widget.expanded) ...[
                if (compact)
                  pill(
                    tooltip: widget.showLessLabel,
                    onPressed: _collapse,
                    child: const DropletSymbol(DropletGlyph.up),
                  )
                else
                  pill(onPressed: _collapse, child: Text(widget.showLessLabel)),
                const SizedBox(width: 6),
              ],
              if (compact)
                pill(
                  tooltip: widget.clearLabel,
                  onPressed: _clear,
                  child: const DropletSymbol(DropletGlyph.close),
                )
              else
                pill(onPressed: _clear, child: Text(widget.clearLabel)),
            ],
          );
        },
      ),
    );
  }

  Widget _stack(Size size) {
    final width = _cardWidth(size);
    final available = math.max(0.0, size.height - widget.offset * 2);
    if (width < 1 || available < 1 || _visible.isEmpty) {
      return const SizedBox.shrink();
    }
    final cardCap = math.max(
      1.0,
      available - (_open ? 0 : math.max(0, _active.length - 1) * 10),
    );
    final total = _layout(size, cardCap);
    final origin = widget.side == DropletToastSide.bottom
        ? math.max(0.0, available - total)
        : 0.0;
    final heldBottom = _visible.fold<double>(0, (bottom, entry) {
      final held = entry.held;
      return held == null ? bottom : math.max(bottom, held.top + held.height);
    });
    final extent = math.max(math.max(total, available), heldBottom);
    final active = _active;
    final front = active.firstOrNull;
    final stack = Stack(
      key: _stackKey,
      clipBehavior: Clip.none,
      children: [
        for (final entry in _visible.reversed)
          if ((entry.leaving ? entry.held : _placements[entry]) case final p?)
            AnimatedPositioned(
              key: ObjectKey(entry),
              top: p.top,
              left: 0,
              right: 0,
              height: p.height,
              duration: _reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              curve: const Cubic(.22, 1, .36, 1),
              child: SizedBox(
                key: entry.layoutKey,
                child: _ToastTile(
                  entry: entry,
                  scale: p.scale,
                  contentVisible: _open || front == entry,
                  canExpand: !_open && active.length > 1,
                  expanded: _open,
                  maxHeight: cardCap,
                  reduced: _reduced,
                  side: widget.side,
                  expandLabel: widget.expandLabel,
                  onExpand: _expand,
                  onMeasured: (height) => _measure(entry, height),
                  onArrived: () => _arrived(entry),
                  onGone: () => _gone(entry),
                  onDragging: (value) => _setDragging(entry, value),
                  onDismiss: (reason, offset) =>
                      _dismiss(entry, reason, swipe: offset),
                ),
              ),
            ),
        if (_open && active.length > 1)
          Positioned(top: origin, left: 0, right: 0, child: _header()),
      ],
    );
    // The full region must not be a hit target: a blank area above/below
    // a toast continues to interact with the child. Only a constrained
    // scrolling expanded list occupies the region.
    return Positioned(
      left: _cardLeft(size, width),
      top: widget.offset,
      width: width,
      height: available,
      child: Focus(
        focusNode: _regionFocus,
        onFocusChange: _setFocused,
        canRequestFocus: false,
        child: MouseRegion(
          onEnter: (_) => _setHovered(true),
          onExit: (_) => _setHovered(false),
          opaque: false,
          hitTestBehavior: HitTestBehavior.deferToChild,
          child: _open && extent > available
              ? SingleChildScrollView(
                  controller: _scroll,
                  child: SizedBox(height: extent, child: stack),
                )
              : stack,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final childBody = Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.hardEdge,
      children: [
        _ToastPageBoundary(key: _page, child: widget.child),
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              if (!size.isFinite || size.isEmpty) {
                return const SizedBox.shrink();
              }
              _resize(size);
              final field = _field, image = _gatherImage;
              final frame = field == null
                  ? null
                  : PageGatherFrame.at(
                      Duration(
                        microseconds: (_gatherClock.value * 1460000).round(),
                      ),
                      field.reach,
                      from: _gatherFrom,
                    );
              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  if (field != null &&
                      image != null &&
                      frame != null &&
                      field.viewportWidth == size.width &&
                      field.viewportHeight == size.height)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DropletGatherSurface(
                          field: field,
                          frame: frame,
                          source: DropletImageSource(image),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  if (!widget.useOverlay) _stack(size),
                ],
              );
            },
          ),
        ),
      ],
    );

    final body = widget.useOverlay
        ? OverlayPortal(
            controller: _overlayPortal,
            overlayChildBuilder: (context) => LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                if (!size.isFinite || size.isEmpty || _visible.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Stack(clipBehavior: Clip.none, children: [_stack(size)]);
              },
            ),
            child: childBody,
          )
        : childBody;

    return _ToastScopeAccess(
      controller: _controller,
      child: CallbackShortcuts(
        bindings: {
          if (_active.isNotEmpty)
            const SingleActivator(LogicalKeyboardKey.f6): _focusNotifications,
          if (_open && !widget.expanded)
            const SingleActivator(LogicalKeyboardKey.escape): _collapse,
        },
        child: body,
      ),
    );
  }

  @override
  void dispose() {
    _disposing = true;
    _leaveStand();
    WidgetsBinding.instance.removeObserver(this);
    _controller._state = null;
    _timer?.cancel();
    _timer = null;
    _cancelGather();
    _gatherClock.dispose();
    for (final entry in [..._visible, ..._waiting]) {
      entry.activeTime.stop();
      entry.complete(entry.reason ?? DropletSnackBarClosedReason.remove);
      entry.focus.dispose();
    }
    _regionFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }
}

/// Observe real page paints so an already captured page is not knowingly
/// left over a changing child. Separately composited descendants can still
/// repaint without repainting this boundary; no live recapture is implied.
class _ToastPageBoundary extends SingleChildRenderObjectWidget {
  const _ToastPageBoundary({super.key, required super.child});

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _RenderToastPageBoundary();
}

class _RenderToastPageBoundary extends RenderRepaintBoundary {
  bool _painted = false;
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
  }
}

typedef _ToastDismiss = void Function(
  DropletSnackBarClosedReason reason,
  Offset target,
);

class _ToastTile extends StatefulWidget {
  const _ToastTile({
    required this.entry,
    required this.scale,
    required this.contentVisible,
    required this.canExpand,
    required this.expanded,
    required this.maxHeight,
    required this.reduced,
    required this.side,
    required this.expandLabel,
    required this.onExpand,
    required this.onMeasured,
    required this.onArrived,
    required this.onGone,
    required this.onDragging,
    required this.onDismiss,
  });

  final _ScopedToast entry;
  final double scale, maxHeight;
  final bool contentVisible, canExpand, expanded, reduced;
  final DropletToastSide side;
  final String expandLabel;
  final VoidCallback onExpand, onArrived, onGone;
  final ValueChanged<double> onMeasured;
  final ValueChanged<bool> onDragging;
  final _ToastDismiss onDismiss;

  @override
  State<_ToastTile> createState() => _ToastTileState();
}

class _ToastTileState extends State<_ToastTile> with TickerProviderStateMixin {
  final _measureKey = GlobalKey();
  late final AnimationController _phase, _return;
  bool _leaving = false, _measuring = false, _tileHovered = false;
  Offset _drag = Offset.zero,
      _returnFrom = Offset.zero,
      _exitFrom = Offset.zero;
  double _leaveScale = 1, _leaveOpacity = 1;
  Duration _wait = Duration.zero, _arrival = const Duration(milliseconds: 647);

  bool get _instant =>
      widget.reduced || widget.entry.style?.duration == Duration.zero;

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.entry.focus.addListener(_focusChanged);
    _phase = AnimationController(vsync: this)..addStatusListener(_phaseStatus);
    _return =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 300),
        )..addListener(() {
          _drag = Offset.lerp(
            _returnFrom,
            Offset.zero,
            const Cubic(.32, .72, 0, 1).transform(_return.value),
          )!;
          setState(() {});
        });
    if (widget.entry.leaving) {
      _beginExit();
    } else if (widget.entry.arrived || _instant) {
      _phase.value = 1;
      _afterFrame(widget.onArrived);
    } else {
      _arrival = widget.entry.style?.duration ?? _arrival;
      _wait = widget.entry.waitForGather
          ? const Duration(milliseconds: 228)
          : Duration.zero;
      _phase.duration = _wait + _arrival;
      _phase.forward();
    }
  }

  void _afterFrame(VoidCallback callback) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _phaseStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _afterFrame(_leaving ? widget.onGone : widget.onArrived);
  }

  @override
  void didUpdateWidget(_ToastTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.entry.focus, widget.entry.focus)) {
      oldWidget.entry.focus.removeListener(_focusChanged);
      widget.entry.focus.addListener(_focusChanged);
    }
    if (widget.entry.leaving && !_leaving) {
      _beginExit();
    } else if (widget.reduced && !oldWidget.reduced) {
      _return.stop();
      _drag = Offset.zero;
      _phase.stop();
      _phase.value = 1;
    }
  }

  double get _arrivalTime {
    final duration = _phase.duration;
    if (duration == null || _arrival == Duration.zero) return 1;
    return ((duration.inMicroseconds * _phase.value - _wait.inMicroseconds) /
            _arrival.inMicroseconds)
        .clamp(0.0, 1.0);
  }

  double get _arrivalOpacity => _instant || _phase.isCompleted
      ? 1
      : Curves.easeOut.transform(
          (_arrivalTime * _arrival.inMilliseconds / 200).clamp(0.0, 1.0),
        );

  double get _arrivalScale {
    if (_instant || _phase.isCompleted) return 1;
    // Pinned ARRIVE spring: omega 16, zeta .6, 24 sampled points.
    final time = _arrivalTime * math.log(500) / 9.6;
    final p =
        1 -
        math.exp(-9.6 * time) *
            (math.cos(12.8 * time) + .75 * math.sin(12.8 * time));
    return .8 + .2 * p;
  }

  void _beginExit() {
    _leaveScale = _arrivalScale;
    _leaveOpacity = _arrivalOpacity;
    _exitFrom = _drag;
    _leaving = true;
    _return.stop();
    _phase.stop();
    final swiped = widget.entry.reason == DropletSnackBarClosedReason.swipe;
    final duration = widget.reduced
        ? Duration.zero
        : widget.entry.style?.reverseDuration ??
              Duration(milliseconds: swiped ? 300 : 150);
    _phase.duration = duration;
    if (duration == Duration.zero) {
      _phase.value = 1;
      _afterFrame(widget.onGone);
    } else {
      _phase.forward(from: 0);
    }
  }

  void _startDrag(DragStartDetails _) {
    if (_leaving) return;
    _return.stop();
    widget.onDragging(true);
  }

  void _moveDrag(DragUpdateDetails details) {
    if (_leaving) return;
    setState(() {
      _drag += details.delta;
      // Vertical swipes leave toward the region's own screen edge.
      final y = widget.side == DropletToastSide.top
          ? math.min(0.0, _drag.dy)
          : math.max(0.0, _drag.dy);
      _drag = Offset(_drag.dx, y);
    });
  }

  void _endDrag(DragEndDetails details) {
    if (_leaving) return;
    widget.onDragging(false);
    final velocity = details.velocity.pixelsPerSecond;
    final size = context.size ?? Size.zero;
    final horizontal = _drag.dx.abs() >= _drag.dy.abs();
    final distance = horizontal ? _drag.dx : _drag.dy;
    final speed = horizontal ? velocity.dx : velocity.dy;
    if (distance.abs() > 45 ||
        (distance.abs() > 8 &&
            speed.abs() > 500 &&
            speed.sign == distance.sign)) {
      final target = horizontal
          ? Offset(distance.sign * size.width * 1.1, 0)
          : Offset(0, distance.sign * size.height * 1.1);
      widget.onDismiss(DropletSnackBarClosedReason.swipe, target);
    } else {
      _resetDrag();
    }
  }

  void _cancelDrag() {
    widget.onDragging(false);
    _resetDrag();
  }

  void _resetDrag() {
    if (_drag == Offset.zero || _leaving) return;
    if (widget.reduced) {
      setState(() => _drag = Offset.zero);
    } else {
      _returnFrom = _drag;
      _return.forward(from: 0);
    }
  }

  void _scheduleMeasure() {
    if (_measuring || _leaving) return;
    _measuring = true;
    _afterFrame(() {
      _measuring = false;
      final object = _measureKey.currentContext?.findRenderObject();
      if (object is RenderBox && object.attached && object.hasSize) {
        widget.onMeasured(object.size.height);
      }
    });
  }

  void _act() {
    final entry = widget.entry;
    final action = entry.toast.action;
    if (action == null || entry.leaving || entry.actionTaken) return;
    entry.actionTaken = true;
    widget.onDismiss(DropletSnackBarClosedReason.action, Offset.zero);
    action.onPressed();
  }

  DropletMaterial _material(BuildContext context) =>
      widget.entry.toast.material ??
      DropletMaterial(
        tint: DropletTheme.brightnessOf(context) == Brightness.dark
            ? const Color(0x99000000)
            : const Color(0x99FFFFFF),
        blurSigma: 10.25,
        optics: const DropletOptics(
          bendMode: DropletBendMode.radial,
          frostMix: .89,
          frostEdge: 1.15,
          saturation: 1.5,
          refraction: 1,
          bendDepth: .7,
          bendCurve: 12,
          dispersion: 0,
          magnify: 0,
          light: 0,
        ),
      );

  Widget _content(Color ink) {
    final toast = widget.entry.toast;
    final action = toast.action;
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _scheduleMeasure();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: ConstrainedBox(
          key: _measureKey,
          constraints: const BoxConstraints(minHeight: 52),
          child: SingleChildScrollView(
            primary: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  color: ink,
                  fontSize: 14,
                  height: 1.375,
                  letterSpacing: 0,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(color: ink, size: 20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final inline =
                          action != null &&
                          constraints.maxWidth >= 240 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 19;
                      final button = action == null
                          ? null
                          : DropletControlAction(
                              key: action.key,
                              onPressed: widget.entry.actionTaken ? null : _act,
                              minHeight: 32,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              shape: const StadiumBorder(),
                              background: widget.entry.actionTaken
                                  ? action.disabledBackgroundColor
                                  : action.backgroundColor ??
                                        ink.withValues(alpha: .1),
                              child: Text(
                                action.label,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.375,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0,
                                  color: widget.entry.actionTaken
                                      ? action.disabledTextColor
                                      : action.textColor ?? ink,
                                ),
                              ),
                            );
                      final message = Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (toast.icon != null) ...[
                            toast.icon!,
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  DefaultTextStyle.merge(
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    child: toast.title,
                                  ),
                                  if (toast.description != null) ...[
                                    const SizedBox(height: 2),
                                    DefaultTextStyle.merge(
                                      style: TextStyle(
                                        color: ink.withValues(alpha: .7),
                                      ),
                                      child: toast.description!,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (inline && button != null) ...[
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: constraints.maxWidth * .43,
                              ),
                              child: button,
                            ),
                          ],
                        ],
                      );
                      if (inline || button == null) return message;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          message,
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: button,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(Color ink, DropletMaterial material) {
    final interactive = widget.contentVisible && !_leaving;
    final closeVisible = _tileHovered || widget.entry.focus.hasFocus;
    final toast = widget.entry.toast;
    return Semantics(
      container: true,
      liveRegion: interactive,
      customSemanticsActions: widget.canExpand && interactive
          ? {CustomSemanticsAction(label: widget.expandLabel): widget.onExpand}
          : null,
      child: ExcludeSemantics(
        excluding: !interactive,
        child: ExcludeFocus(
          excluding: !interactive,
          child: Focus(
            focusNode: widget.entry.focus,
            child: GestureDetector(
              excludeFromSemantics: true,
              behavior: HitTestBehavior.opaque,
              onTap: widget.canExpand && !_leaving ? widget.onExpand : null,
              onPanStart: !widget.expanded && interactive ? _startDrag : null,
              onPanUpdate: !widget.expanded && interactive ? _moveDrag : null,
              onPanEnd: !widget.expanded && interactive ? _endDrag : null,
              onPanCancel: !widget.expanded && interactive ? _cancelDrag : null,
              onHorizontalDragStart: widget.expanded && interactive
                  ? _startDrag
                  : null,
              onHorizontalDragUpdate: widget.expanded && interactive
                  ? _moveDrag
                  : null,
              onHorizontalDragEnd: widget.expanded && interactive
                  ? _endDrag
                  : null,
              onHorizontalDragCancel: widget.expanded && interactive
                  ? _cancelDrag
                  : null,
              child: MouseRegion(
                onEnter: (_) {
                  if (!_tileHovered) setState(() => _tileHovered = true);
                },
                onExit: (_) {
                  if (_tileHovered) setState(() => _tileHovered = false);
                },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1A000000),
                                blurRadius: 30,
                                offset: Offset(0, 10),
                              ),
                            ],
                          ),
                          child: DropletSurface(
                            material: material,
                            shape: RoundedRectangleBorder(
                              borderRadius: const BorderRadius.all(
                                Radius.circular(22),
                              ),
                              side: BorderSide(
                                color:
                                    DropletTheme.brightnessOf(context) ==
                                        Brightness.dark
                                    ? const Color(0xC9FFFFFF)
                                    : const Color(0x14000000),
                                width: 0.3,
                              ),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: IgnorePointer(
                          ignoring: !interactive,
                          child: AnimatedOpacity(
                            opacity: widget.contentVisible ? 1 : 0,
                            duration: widget.reduced
                                ? Duration.zero
                                : const Duration(milliseconds: 200),
                            child: AnimatedBuilder(
                              animation: _phase,
                              child: OverflowBox(
                                alignment: Alignment.topCenter,
                                minHeight: 0,
                                maxHeight: widget.maxHeight,
                                child: _content(ink),
                              ),
                              builder: (context, child) {
                                final leave =
                                    (_phase.value *
                                            (widget.entry.reason ==
                                                    DropletSnackBarClosedReason
                                                        .swipe
                                                ? 2
                                                : 1))
                                        .clamp(0.0, 1.0);
                                return ImageFiltered(
                                  enabled: _leaving && !widget.reduced,
                                  imageFilter: ui.ImageFilter.blur(
                                    sigmaX: 2 + leave * 8,
                                    sigmaY: 2 + leave * 8,
                                  ),
                                  child: child,
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (toast.showCloseIcon && interactive)
                      PositionedDirectional(
                        start: -6,
                        top: -6,
                        child: IgnorePointer(
                          ignoring: !closeVisible,
                          child: AnimatedOpacity(
                            opacity: closeVisible ? 1.0 : 0.0,
                            duration: widget.reduced
                                ? Duration.zero
                                : const Duration(milliseconds: 140),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                onTap: () => widget.onDismiss(
                                  DropletSnackBarClosedReason.dismiss,
                                  Offset.zero,
                                ),
                                child: Semantics(
                                  button: true,
                                  label: DropletOverlayLabels.of(context).close,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color:
                                          DropletTheme.brightnessOf(context) ==
                                              Brightness.dark
                                          ? const Color(0xE626272B)
                                          : const Color(0xF2FFFFFF),
                                      border: Border.all(
                                        color:
                                            DropletTheme.brightnessOf(
                                                  context,
                                                ) ==
                                                Brightness.dark
                                            ? const Color(0x33FFFFFF)
                                            : const Color(0x1A000000),
                                        width: 0.5,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x1F000000),
                                          blurRadius: 8,
                                          offset: Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: DropletSymbol(
                                      DropletGlyph.close,
                                      size: 12,
                                      color: ink,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasure();
    final material = _material(context);
    final tint = material.tint;
    final ink = noticeUsesLightInk(tint, DropletPalette.of(context).surface)
        ? const Color(0xffffffff)
        : const Color(0xFF171717);
    return AnimatedScale(
      scale: widget.scale,
      alignment: Alignment.bottomCenter,
      duration: widget.reduced
          ? Duration.zero
          : const Duration(milliseconds: 450),
      curve: const Cubic(.22, 1, .36, 1),
      child: AnimatedBuilder(
        animation: _phase,
        child: _card(ink, material),
        builder: (context, child) {
          final exit = _leaving ? _phase.value : 0.0;
          final fade = _leaving
              ? Curves.easeOut.transform(
                  (exit *
                          (widget.entry.reason ==
                                  DropletSnackBarClosedReason.swipe
                              ? 2
                              : 1))
                      .clamp(0.0, 1.0),
                )
              : 0.0;
          final shift = _leaving
              ? Offset.lerp(
                  _exitFrom,
                  widget.entry.swipeTarget,
                  const Cubic(.32, .72, 0, 1).transform(exit),
                )!
              : _drag;
          final scale = _leaving
              ? ui.lerpDouble(_leaveScale, 1.03, fade)!
              : _arrivalScale;
          return IgnorePointer(
            ignoring: _leaving,
            child: Transform.translate(
              offset: shift,
              child: Transform.scale(
                scale: widget.reduced ? 1 : scale,
                child: Opacity(
                  opacity: _leaving
                      ? _leaveOpacity * (1 - fade)
                      : _arrivalOpacity,
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    widget.entry.focus.removeListener(_focusChanged);
    _phase.dispose();
    _return.dispose();
    super.dispose();
  }
}
