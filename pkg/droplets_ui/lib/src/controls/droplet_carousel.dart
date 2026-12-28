import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_button.dart';

bool _controllerAttached(PageController controller) =>
    controller.hasClients && controller.positions.length == 1;

int _controllerPageIndex(PageController controller, {int? itemCount}) {
  int page;
  if (_controllerAttached(controller)) {
    final current = controller.page;
    page = current == null || !current.isFinite
        ? controller.initialPage
        : current.round();
  } else {
    page = controller.initialPage;
  }
  if (itemCount != null && itemCount > 0) {
    page = page.clamp(0, itemCount - 1);
  }
  return page;
}

int? _stepTarget(
  PageController controller,
  int? itemCount,
  bool loop,
  bool previous,
) {
  final current = _controllerPageIndex(controller, itemCount: itemCount);
  final count = itemCount;
  if (count != null) {
    if (count <= 1) return null;
    if (previous) {
      if (loop) return (current - 1 + count) % count;
      return current > 0 ? current - 1 : null;
    }
    if (loop) return (current + 1) % count;
    return current < count - 1 ? current + 1 : null;
  }
  if (previous) return current > 0 ? current - 1 : null;
  return current + 1;
}

void _goToControllerPage(
  PageController controller,
  int target,
  BuildContext context,
  Duration duration,
  Curve curve,
) {
  if (!_controllerAttached(controller)) return;
  final reduced = dropletReducedMotion(context);
  if (reduced ||
      duration.inMicroseconds <= 0 ||
      (target - _controllerPageIndex(controller)).abs() > 1) {
    controller.jumpToPage(target);
  } else {
    unawaited(
      controller.animateToPage(target, duration: duration, curve: curve),
    );
  }
}

/// A lazy, paged carousel with optional autoplay and composable controls.
///
/// Only the pages around the viewport are built through [itemBuilder].
/// Autoplay starts when [autoplay] is true and is suspended while the user is
/// touching or scrolling the carousel, while focus is inside it, when its route
/// is not current, when [TickerMode] is disabled, when reduced motion is
/// requested, and while the application is not resumed. Autoplay resumes from
/// a fresh interval once the interruption clears.
///
/// An optional [controller] remains owned by the caller. Page changes made
/// through that controller, including [PageController.jumpToPage] and
/// [PageController.animateToPage], are reflected by the carousel and reported
/// through [onPageChanged].
class DropletCarousel extends StatefulWidget {
  const DropletCarousel.builder({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.controller,
    this.onPageChanged,
    this.scrollDirection = Axis.horizontal,
    this.scrollBehavior,
    this.autoplay = false,
    this.autoplayInterval = const Duration(seconds: 4),
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
    this.loop = true,
  }) : assert(itemCount >= 0),
       assert(autoplayInterval > Duration.zero);

  /// Number of lazily built pages.
  final int itemCount;

  /// Builds the page at the requested index.
  final IndexedWidgetBuilder itemBuilder;

  /// Optional caller-owned page controller. It is never disposed here.
  final PageController? controller;

  /// Called after the centered page changes, including external controller
  /// changes and indicator jumps.
  final ValueChanged<int>? onPageChanged;

  /// Axis along which pages are scrolled.
  final Axis scrollDirection;

  /// Overrides paging input behavior. By default mouse dragging is enabled
  /// alongside the inherited touch, stylus and trackpad behavior.
  final ScrollBehavior? scrollBehavior;

  /// Whether the carousel advances on its own.
  final bool autoplay;

  /// Delay between automatic advances, measured after the previous advance
  /// and any interruption have settled.
  final Duration autoplayInterval;

  /// Duration of a page transition. Reduced motion always jumps immediately.
  final Duration duration;

  /// Easing of a page transition.
  final Curve curve;

  /// Whether controls and autoplay wrap from the last page to the first and
  /// from the first page to the last.
  final bool loop;

  @override
  State<DropletCarousel> createState() => _DropletCarouselState();
}

class _DropletCarouselState extends State<DropletCarousel>
    with WidgetsBindingObserver {
  late PageController _controller;
  bool _ownsController = false;
  final FocusNode _focusNode = FocusNode(
    debugLabel: 'DropletCarousel',
    canRequestFocus: false,
    skipTraversal: true,
  );
  final Set<int> _pointers = <int>{};
  Timer? _timer;
  int _index = 0;
  bool _playing = false;
  bool _reduced = false;
  bool _tickerMode = true;
  bool _routeCurrent = true;
  bool _foreground = true;
  bool _focusWithin = false;
  bool _userScrolling = false;
  bool _scrollInProgress = false;
  bool _navigating = false;
  bool _dependenciesSynced = false;
  bool _reconcileScheduled = false;
  int _navigation = 0;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _playing = widget.autoplay;
    _controller = widget.controller ?? PageController();
    _ownsController = widget.controller == null;
    _index = _clampIndex(_controllerPageIndex(_controller));
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _focusNode.addListener(_handleFocusChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _handleFocusChange();
      _reconcileController();
    });
  }

  int _clampIndex(int value) =>
      widget.itemCount <= 0 ? 0 : value.clamp(0, widget.itemCount - 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final tickerMode = TickerMode.valuesOf(context).enabled;
    final reduced = dropletReducedMotion(context);
    final changed =
        !_dependenciesSynced ||
        routeCurrent != _routeCurrent ||
        tickerMode != _tickerMode ||
        reduced != _reduced;
    _dependenciesSynced = true;
    _routeCurrent = routeCurrent;
    _tickerMode = tickerMode;
    _reduced = reduced;
    if (changed) _syncAutoplay();
  }

  @override
  void didUpdateWidget(DropletCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    var resync = false;
    if (oldWidget.controller != widget.controller) {
      final previous = _controller;
      final previousOwned = _ownsController;
      _controller = widget.controller ?? PageController(initialPage: _index);
      _ownsController = widget.controller == null;
      if (previousOwned) _retireController(previous);
      _index = _clampIndex(_controllerPageIndex(_controller));
      _scheduleReconcile();
      resync = true;
    }
    if (oldWidget.itemCount != widget.itemCount) {
      final clamped = _clampIndex(_index);
      if (clamped != _index) {
        _index = clamped;
        // PageView may clamp its position silently during layout.
        // Report the corrected selection once, outside the build phase.
        if (widget.itemCount > 0) {
          _pendingClamp = clamped;
        }
      }
      _scheduleReconcile();
      resync = true;
    }
    if (oldWidget.autoplay != widget.autoplay) {
      _playing = widget.autoplay;
      resync = true;
    }
    if (oldWidget.autoplayInterval != widget.autoplayInterval ||
        oldWidget.loop != widget.loop) {
      resync = true;
    }
    if (resync) _syncAutoplay();
  }

  void _retireController(PageController controller) {
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }

  int? _pendingClamp;

  void _scheduleReconcile() {
    if (_reconcileScheduled) return;
    _reconcileScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reconcileScheduled = false;
      if (!mounted) return;
      _reconcileController();
      if (_pendingClamp == _index && widget.itemCount > 0) {
        widget.onPageChanged?.call(_index);
      }
      _pendingClamp = null;
    });
  }

  void _reconcileController() {
    if (!mounted || _disposed) return;
    final count = widget.itemCount;
    if (count <= 0 || !_controllerAttached(_controller)) return;
    final page = _controller.page;
    if (page == null || !page.isFinite) return;
    final current = page.round();
    if (current < 0 || current >= count) {
      _controller.jumpToPage(count - 1);
    } else if (current != _index) {
      setState(() => _index = current);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    _syncAutoplay();
  }

  void _handleFocusChange() {
    final within = _focusNode.hasFocus;
    if (within == _focusWithin) return;
    _focusWithin = within;
    _syncAutoplay();
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_pointers.add(event.pointer)) _syncAutoplay();
  }

  void _handlePointerEnd(PointerEvent event) {
    if (_pointers.remove(event.pointer)) _syncAutoplay();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      var changed = false;
      if (!_scrollInProgress) {
        _scrollInProgress = true;
        changed = true;
      }
      if (notification.dragDetails != null && !_userScrolling) {
        _userScrolling = true;
        changed = true;
      }
      if (changed) _syncAutoplay();
    } else if (notification is UserScrollNotification &&
        notification.direction != ScrollDirection.idle) {
      if (!_userScrolling) {
        _userScrolling = true;
        _syncAutoplay();
      }
    } else if (notification is ScrollEndNotification) {
      final changed = _scrollInProgress || _userScrolling;
      _scrollInProgress = false;
      _userScrolling = false;
      if (changed) _syncAutoplay();
    }
    return false;
  }

  bool get _canAutoplay {
    if (_disposed || !_playing) return false;
    if (widget.itemCount <= 1) return false;
    if (_reduced || !_tickerMode || !_routeCurrent || !_foreground) {
      return false;
    }
    if (_pointers.isNotEmpty || _userScrolling || _scrollInProgress) {
      return false;
    }
    if (_focusWithin || _navigating) return false;
    if (!widget.loop && _index >= widget.itemCount - 1) return false;
    return true;
  }

  void _syncAutoplay() {
    _timer?.cancel();
    _timer = null;
    if (!_canAutoplay) return;
    _timer = Timer(widget.autoplayInterval, _onAutoplayTick);
  }

  void _onAutoplayTick() {
    _timer = null;
    if (!mounted || _disposed || !_canAutoplay) return;
    final count = widget.itemCount;
    if (count <= 1) return;
    final target = widget.loop ? (_index + 1) % count : _index + 1;
    if (target >= count) return;
    unawaited(_goToIndex(target));
  }

  Future<void> _goToIndex(int target) async {
    final count = widget.itemCount;
    if (count <= 0) return;
    final bounded = target.clamp(0, count - 1);
    final controller = _controller;
    if (!_controllerAttached(controller)) {
      _syncAutoplay();
      return;
    }
    _timer?.cancel();
    _timer = null;
    final request = ++_navigation;
    // A loop boundary is a single selection. Traversing the entire list
    // would report unrelated intermediate pages to the host.
    final animate =
        !_reduced &&
        (bounded - _index).abs() == 1 &&
        widget.duration.inMicroseconds > 0;
    if (!animate) {
      _navigating = false;
      controller.jumpToPage(bounded);
      if (request == _navigation && mounted && !_disposed) _syncAutoplay();
      return;
    }
    _navigating = true;
    try {
      await controller.animateToPage(
        bounded,
        duration: widget.duration,
        curve: widget.curve,
      );
    } finally {
      if (mounted && !_disposed && request == _navigation) {
        _navigating = false;
        _syncAutoplay();
      }
    }
  }

  void _handlePageChanged(int index) {
    if (!mounted || _disposed || widget.itemCount <= 0) return;
    if (index < 0 || index >= widget.itemCount) return;
    _pendingClamp = null;
    var stopAtEnd = false;
    if (!widget.loop &&
        widget.itemCount > 1 &&
        _playing &&
        index >= widget.itemCount - 1) {
      _playing = false;
      stopAtEnd = true;
    }
    if (index != _index || stopAtEnd) {
      setState(() => _index = index);
    }
    widget.onPageChanged?.call(index);
    _syncAutoplay();
  }

  int? get _previousIndex {
    final count = widget.itemCount;
    if (count <= 1) return null;
    if (widget.loop) return (_index - 1 + count) % count;
    return _index > 0 ? _index - 1 : null;
  }

  int? get _nextIndex {
    final count = widget.itemCount;
    if (count <= 1) return null;
    if (widget.loop) return (_index + 1) % count;
    return _index < count - 1 ? _index + 1 : null;
  }

  bool get _canTogglePlayback => widget.itemCount > 1 && !_reduced;

  void _togglePlayback() {
    if (!_canTogglePlayback) return;
    if (_playing) {
      setState(() => _playing = false);
      _syncAutoplay();
      return;
    }
    setState(() => _playing = true);
    if (!widget.loop && _index >= widget.itemCount - 1) {
      unawaited(_goToIndex(0));
    } else {
      _syncAutoplay();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = PageView.builder(
      key: ObjectKey(_controller),
      controller: _controller,
      scrollDirection: widget.scrollDirection,
      scrollBehavior:
          widget.scrollBehavior ??
          ScrollConfiguration.of(context).copyWith(
            scrollbars: false,
            dragDevices: {
              ...ScrollConfiguration.of(context).dragDevices,
              PointerDeviceKind.mouse,
            },
          ),
      itemCount: widget.itemCount,
      onPageChanged: _handlePageChanged,
      itemBuilder: widget.itemBuilder,
    );
    return _DropletCarouselScope(
      state: this,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handlePointerDown,
        onPointerUp: _handlePointerEnd,
        onPointerCancel: _handlePointerEnd,
        child: Focus(
          focusNode: _focusNode,
          canRequestFocus: false,
          skipTraversal: true,
          includeSemantics: false,
          child: NotificationListener<ScrollNotification>(
            onNotification: _handleScrollNotification,
            child: pages,
          ),
        ),
      ),
    );
  }
}

class _DropletCarouselScope extends InheritedWidget {
  const _DropletCarouselScope({required this.state, required super.child});

  final _DropletCarouselState state;

  static _DropletCarouselState? _maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_DropletCarouselScope>()
      ?.state;

  @override
  bool updateShouldNotify(_DropletCarouselScope oldWidget) => true;
}

/// A glass button that moves a [DropletCarousel] to its previous page.
///
/// Inside a carousel subtree the button connects to the nearest carousel
/// automatically. Outside one, provide either [onPressed], or [controller]
/// together with [itemCount], to compose the control anywhere.
class DropletCarouselPrevious extends StatelessWidget {
  const DropletCarouselPrevious({
    super.key,
    this.onPressed,
    this.controller,
    this.itemCount,
    this.loop = true,
    this.child,
    this.semanticLabel = 'Previous slide',
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
    this.size,
    this.variant,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.motion,
    this.statesController,
    this.glassId,
    this.pull = true,
    this.shadows = true,
  });

  /// Overrides the automatic previous-page action.
  final VoidCallback? onPressed;
  final PageController? controller;
  final int? itemCount;
  final bool loop;
  final Widget? child;
  final String? semanticLabel;
  final Duration duration;
  final Curve curve;
  final DropletSize? size;
  final DropletButtonVariant? variant;
  final DropletButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final DropletMotion? motion;
  final WidgetStatesController? statesController;
  final Object? glassId;
  final bool pull;
  final bool shadows;

  @override
  Widget build(BuildContext context) => _CarouselStepButton(
    previous: true,
    onPressed: onPressed,
    controller: controller,
    itemCount: itemCount,
    loop: loop,
    semanticLabel: semanticLabel ?? 'Previous slide',
    duration: duration,
    curve: curve,
    size: size,
    variant: variant,
    style: style,
    focusNode: focusNode,
    autofocus: autofocus,
    motion: motion,
    statesController: statesController,
    glassId: glassId,
    pull: pull,
    shadows: shadows,
    child: child ?? const Text('‹'),
  );
}

/// A glass button that moves a [DropletCarousel] to its next page.
///
/// Inside a carousel subtree the button connects to the nearest carousel
/// automatically. Outside one, provide either [onPressed], or [controller]
/// together with [itemCount], to compose the control anywhere.
class DropletCarouselNext extends StatelessWidget {
  const DropletCarouselNext({
    super.key,
    this.onPressed,
    this.controller,
    this.itemCount,
    this.loop = true,
    this.child,
    this.semanticLabel = 'Next slide',
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
    this.size,
    this.variant,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.motion,
    this.statesController,
    this.glassId,
    this.pull = true,
    this.shadows = true,
  });

  /// Overrides the automatic next-page action.
  final VoidCallback? onPressed;
  final PageController? controller;
  final int? itemCount;
  final bool loop;
  final Widget? child;
  final String? semanticLabel;
  final Duration duration;
  final Curve curve;
  final DropletSize? size;
  final DropletButtonVariant? variant;
  final DropletButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final DropletMotion? motion;
  final WidgetStatesController? statesController;
  final Object? glassId;
  final bool pull;
  final bool shadows;

  @override
  Widget build(BuildContext context) => _CarouselStepButton(
    previous: false,
    onPressed: onPressed,
    controller: controller,
    itemCount: itemCount,
    loop: loop,
    semanticLabel: semanticLabel ?? 'Next slide',
    duration: duration,
    curve: curve,
    size: size,
    variant: variant,
    style: style,
    focusNode: focusNode,
    autofocus: autofocus,
    motion: motion,
    statesController: statesController,
    glassId: glassId,
    pull: pull,
    shadows: shadows,
    child: child ?? const Text('›'),
  );
}

class _CarouselStepButton extends StatefulWidget {
  const _CarouselStepButton({
    required this.previous,
    required this.onPressed,
    required this.controller,
    required this.itemCount,
    required this.loop,
    required this.child,
    required this.semanticLabel,
    required this.duration,
    required this.curve,
    required this.size,
    required this.variant,
    required this.style,
    required this.focusNode,
    required this.autofocus,
    required this.motion,
    required this.statesController,
    required this.glassId,
    required this.pull,
    required this.shadows,
  });

  final bool previous;
  final VoidCallback? onPressed;
  final PageController? controller;
  final int? itemCount;
  final bool loop;
  final Widget child;
  final String semanticLabel;
  final Duration duration;
  final Curve curve;
  final DropletSize? size;
  final DropletButtonVariant? variant;
  final DropletButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final DropletMotion? motion;
  final WidgetStatesController? statesController;
  final Object? glassId;
  final bool pull;
  final bool shadows;

  @override
  State<_CarouselStepButton> createState() => _CarouselStepButtonState();
}

class _CarouselStepButtonState extends State<_CarouselStepButton> {
  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_changed);
    _refreshAfterFrame();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _refreshAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(_CarouselStepButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_changed);
      widget.controller?.addListener(_changed);
      _refreshAfterFrame();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _DropletCarouselScope._maybeOf(context);
    VoidCallback? action = widget.onPressed;
    if (action == null) {
      if (scope != null) {
        final target = widget.previous
            ? scope._previousIndex
            : scope._nextIndex;
        if (target != null) {
          action = () {
            final latest = widget.previous
                ? scope._previousIndex
                : scope._nextIndex;
            if (latest != null) unawaited(scope._goToIndex(latest));
          };
        }
      } else if (widget.controller != null) {
        final controller = widget.controller!;
        final target = _stepTarget(
          controller,
          widget.itemCount,
          widget.loop,
          widget.previous,
        );
        if (target != null) {
          final duration = widget.duration;
          final curve = widget.curve;
          action = () {
            final latest = _stepTarget(
              controller,
              widget.itemCount,
              widget.loop,
              widget.previous,
            );
            if (latest != null) {
              _goToControllerPage(controller, latest, context, duration, curve);
            }
          };
        }
      }
    }
    return DropletButton(
      onPressed: action,
      semanticLabel: widget.semanticLabel,
      size: widget.size,
      variant: widget.variant,
      style: widget.style,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      motion: widget.motion,
      statesController: widget.statesController,
      glassId: widget.glassId,
      pull: widget.pull,
      shadows: widget.shadows,
      child: widget.child,
    );
  }
}

/// A glass button that starts and pauses autoplay for a [DropletCarousel].
///
/// Inside a carousel subtree the button toggles that carousel and reflects its
/// play state. Outside one, pass [playing] and [onPressed] to control it
/// directly. The button is disabled when the carousel cannot autoplay, such as
/// with one page or under reduced motion.
class DropletCarouselPlayPause extends StatelessWidget {
  const DropletCarouselPlayPause({
    super.key,
    this.playing,
    this.onPressed,
    this.child,
    this.playChild,
    this.pauseChild,
    this.semanticLabel,
    this.size,
    this.variant,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.motion,
    this.statesController,
    this.glassId,
    this.pull = true,
    this.shadows = true,
  });

  /// Explicit play state. When null, the nearest carousel's state is used.
  final bool? playing;

  /// Explicit action. When null, the nearest carousel is toggled.
  final VoidCallback? onPressed;

  /// A fixed label used for both states. Prefer [playChild]/[pauseChild] when
  /// the visual should follow the state.
  final Widget? child;
  final Widget? playChild;
  final Widget? pauseChild;
  final String? semanticLabel;
  final DropletSize? size;
  final DropletButtonVariant? variant;
  final DropletButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final DropletMotion? motion;
  final WidgetStatesController? statesController;
  final Object? glassId;
  final bool pull;
  final bool shadows;

  @override
  Widget build(BuildContext context) {
    final scope = _DropletCarouselScope._maybeOf(context);
    final isPlaying = playing ?? scope?._playing ?? false;
    VoidCallback? action = onPressed;
    if (action == null && scope != null && scope._canTogglePlayback) {
      action = scope._togglePlayback;
    }
    final label = isPlaying ? 'Pause' : 'Play';
    final content =
        child ??
        (isPlaying ? pauseChild : playChild) ??
        Text(label, key: ValueKey<String>(label));
    return DropletButton(
      onPressed: action,
      semanticLabel: semanticLabel ?? label,
      size: size,
      variant: variant,
      style: style,
      focusNode: focusNode,
      autofocus: autofocus,
      motion: motion,
      statesController: statesController,
      glassId: glassId,
      pull: pull,
      shadows: shadows,
      child: content,
    );
  }
}

/// A row of selectable dots showing the active page of a [DropletCarousel].
///
/// Inside a carousel subtree the indicator reads its page count and active
/// page and jumps to a tapped page. Outside one, pass [index] and [onSelected]
/// for a controlled indicator, or [controller] with [itemCount] to follow and
/// drive a page controller directly.
class DropletCarouselIndicators extends StatefulWidget {
  const DropletCarouselIndicators({
    super.key,
    this.controller,
    this.itemCount,
    this.index,
    this.onSelected,
    this.semanticLabel = 'Slides',
    this.semanticLabelBuilder,
    this.alignment = WrapAlignment.center,
    this.spacing = 4,
    this.dotSize = 8,
    this.activeWidth = 20,
    this.activeColor,
    this.inactiveColor,
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
  }) : assert(spacing >= 0),
       assert(dotSize > 0),
       assert(activeWidth > 0);

  final PageController? controller;
  final int? itemCount;

  /// Explicit active page. When null, the nearest carousel or [controller]
  /// supplies the active page.
  final int? index;

  /// Overrides the automatic jump when a dot is selected.
  final ValueChanged<int>? onSelected;
  final String? semanticLabel;
  final String Function(int index, int count)? semanticLabelBuilder;
  final WrapAlignment alignment;
  final double spacing;
  final double dotSize;
  final double activeWidth;
  final Color? activeColor;
  final Color? inactiveColor;
  final Duration duration;
  final Curve curve;

  @override
  State<DropletCarouselIndicators> createState() =>
      _DropletCarouselIndicatorsState();
}

/// Singular alias for [DropletCarouselIndicators].
typedef DropletCarouselIndicator = DropletCarouselIndicators;

class _DropletCarouselIndicatorsState extends State<DropletCarouselIndicators> {
  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_changed);
    _refreshAfterFrame();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _refreshAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(DropletCarouselIndicators oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_changed);
      widget.controller?.addListener(_changed);
      _refreshAfterFrame();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _DropletCarouselScope._maybeOf(context);
    final count = widget.itemCount ?? scope?.widget.itemCount ?? 0;
    if (count <= 1) return const SizedBox.shrink();
    final active =
        (widget.index ??
                (scope != null
                    ? scope._index
                    : widget.controller != null
                    ? _controllerPageIndex(widget.controller!, itemCount: count)
                    : 0))
            .clamp(0, count - 1);
    ValueChanged<int>? handler = widget.onSelected;
    if (handler == null) {
      if (scope != null) {
        handler = (value) => unawaited(scope._goToIndex(value));
      } else if (widget.controller != null) {
        final controller = widget.controller!;
        final duration = widget.duration;
        final curve = widget.curve;
        handler = (value) =>
            _goToControllerPage(controller, value, context, duration, curve);
      }
    }
    final palette = DropletPalette.of(context);
    final activeColor = widget.activeColor ?? palette.primary;
    final inactiveColor =
        widget.inactiveColor ?? palette.onSurface.withValues(alpha: .32);
    final dots = <Widget>[];
    for (var i = 0; i < count; i++) {
      final selected = i == active;
      final label =
          widget.semanticLabelBuilder?.call(i, count) ??
          'Slide ${i + 1} of $count';
      final onTap = handler == null ? null : () => handler!(i);
      dots.add(
        Semantics(
          container: true,
          button: true,
          selected: selected,
          enabled: onTap != null,
          label: label,
          onTap: onTap,
          excludeSemantics: true,
          child: DropletActionTarget.builder(
            onPressed: onTap,
            child: const SizedBox.shrink(),
            builder: (context, states, _) {
              final focused = states.contains(WidgetState.focused);
              final hovered = states.contains(WidgetState.hovered);
              final pressed = states.contains(WidgetState.pressed);
              final color = selected
                  ? activeColor
                  : inactiveColor.withValues(
                      alpha: (inactiveColor.a * (hovered || pressed ? 1.7 : 1))
                          .clamp(0.0, 1.0),
                    );
              return SizedBox(
                width: 32,
                height: 36,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(widget.dotSize),
                      border: focused
                          ? Border.all(color: palette.onSurface, width: 2)
                          : null,
                    ),
                    child: SizedBox(
                      width: selected ? widget.activeWidth : widget.dotSize,
                      height: widget.dotSize,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
    final row = Wrap(
      alignment: widget.alignment,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: widget.spacing,
      runSpacing: widget.spacing,
      children: dots,
    );
    final label = widget.semanticLabel;
    return label == null || label.isEmpty
        ? row
        : Semantics(container: true, label: label, child: row);
  }
}

/// A convenience row composing previous, indicator, next and play controls.
///
/// Inside a [DropletCarousel] subtree no wiring is required. Outside one, pass
/// [controller] and [itemCount] for page navigation and [playing] with
/// [onPlayPause] for the play control, or replace any piece with your own
/// widget through [previous], [indicators], [next] and [playPause].
class DropletCarouselControls extends StatelessWidget {
  const DropletCarouselControls({
    super.key,
    this.controller,
    this.itemCount,
    this.loop = true,
    this.playing,
    this.onPlayPause,
    this.showPrevious = true,
    this.showIndicators = true,
    this.showNext = true,
    this.showPlayPause = true,
    this.previous,
    this.indicators,
    this.next,
    this.playPause,
    this.alignment = WrapAlignment.center,
    this.spacing = 6,
    this.runSpacing = 6,
  });

  final PageController? controller;
  final int? itemCount;
  final bool loop;
  final bool? playing;
  final VoidCallback? onPlayPause;
  final bool showPrevious;
  final bool showIndicators;
  final bool showNext;
  final bool showPlayPause;
  final Widget? previous;
  final Widget? indicators;
  final Widget? next;
  final Widget? playPause;
  final WrapAlignment alignment;
  final double spacing;
  final double runSpacing;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: alignment,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: spacing,
    runSpacing: runSpacing,
    children: [
      if (showPrevious)
        previous ??
            DropletCarouselPrevious(
              controller: controller,
              itemCount: itemCount,
              loop: loop,
            ),
      if (showIndicators)
        indicators ??
            DropletCarouselIndicators(
              controller: controller,
              itemCount: itemCount,
            ),
      if (showNext)
        next ??
            DropletCarouselNext(
              controller: controller,
              itemCount: itemCount,
              loop: loop,
            ),
      if (showPlayPause)
        playPause ??
            DropletCarouselPlayPause(playing: playing, onPressed: onPlayPause),
    ],
  );
}

/// Alias for [DropletCarouselPrevious].
typedef DropletCarouselPreviousButton = DropletCarouselPrevious;

/// Alias for [DropletCarouselNext].
typedef DropletCarouselNextButton = DropletCarouselNext;

/// Alias for [DropletCarouselPlayPause].
typedef DropletCarouselPlayPauseButton = DropletCarouselPlayPause;
