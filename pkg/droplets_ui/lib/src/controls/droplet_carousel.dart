import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerPanZoomEndEvent, PointerPanZoomStartEvent;

import 'package:flutter/rendering.dart' show RenderProxyBox, ScrollDirection;
import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_button.dart';
import 'droplet_carousel_edge.dart';

export 'droplet_carousel_edge.dart'
    show DropletCarouselBend, DropletCarouselFade;

/// The critically damped glide a slide is shown arriving on, from upstream
/// `CAROUSEL.glide` (glass-carousel.tsx, omega 5 rad/s).
///
/// The analytic trajectory is `1 - (1 + w t) e^(-w t)`. [duration] is the
/// point where the residual reaches the source's rest threshold for a full
/// slide step (under 0.1 px and 1 px/s), so an animation over [duration] with
/// [curve] follows the source spring to that threshold before snapping to the
/// final page. A drag release keeps PageView's own spring.
abstract final class DropletCarouselGlide {
  static const double omega = 5;

  /// Long enough for a 324 px step to pass the source's 0.05 px / 1 px/s rest.
  static const Duration duration = Duration(milliseconds: 2300);

  static const Curve curve = _CriticallyDampedGlideCurve(omega, duration);
}

class _CriticallyDampedGlideCurve extends Curve {
  const _CriticallyDampedGlideCurve(this.omega, this.duration);

  final double omega;
  final Duration duration;

  @override
  double transformInternal(double t) {
    final x = omega * (duration.inMicroseconds / 1e6) * t;
    return 1 - (1 + x) * math.exp(-x);
  }
}

/// Source UI SDK carousel release physics (`sheetPhysics.ios`):
/// response 0.34 s, critically damped at rest and momentum-damped (0.88)
/// once release velocity reaches 0.5 px/ms (500 px/s).
SpringDescription _carouselReleaseSpring({required bool momentum}) {
  const omega = 2 * math.pi / 0.34;
  final zeta = momentum ? 0.88 : 1.0;
  return SpringDescription(
    mass: 1,
    stiffness: omega * omega,
    damping: 2 * zeta * omega,
  );
}

/// Source UI SDK snap target selection (`chooseSnapTarget` in projection.js,
/// carousel-api.js uses `projectionRate: .99`, `minFlingVelocity: .5` px/ms,
/// `skipSnapPoints: true`). Velocity is logical px/s; page positions are
/// multiples of [viewportDimension] * [viewportFraction].
@visibleForTesting
double? carouselReleaseTargetPixels({
  required double pixels,
  required double velocity,
  required double minScrollExtent,
  required double maxScrollExtent,
  required double viewportDimension,
  required double viewportFraction,
}) {
  if (!pixels.isFinite ||
      !velocity.isFinite ||
      !minScrollExtent.isFinite ||
      !maxScrollExtent.isFinite ||
      maxScrollExtent < minScrollExtent ||
      !viewportDimension.isFinite ||
      viewportDimension <= 0 ||
      !viewportFraction.isFinite ||
      viewportFraction <= 0) {
    return null;
  }
  final unit = math.max(1.0, viewportDimension * viewportFraction);
  final span = maxScrollExtent - minScrollExtent;
  final count = math.max(1, (span / unit).round() + 1);
  final candidates = <double>[
    for (var i = 0; i < count; i++)
      math.min(maxScrollExtent, minScrollExtent + i * unit),
  ];
  if (candidates.last < maxScrollExtent - 0.5) {
    candidates.add(maxScrollExtent);
  }
  int nearest(double value) {
    var best = 0;
    for (var i = 1; i < candidates.length; i++) {
      if ((candidates[i] - value).abs() < (candidates[best] - value).abs()) {
        best = i;
      }
    }
    return best;
  }

  const minFlingVelocity = 500.0; // .5 px/ms in Flutter px/s
  if (velocity.abs() < minFlingVelocity) {
    return candidates[nearest(pixels)];
  }
  const projectRate = .99;
  final projected =
      pixels + velocity * projectRate / (1 - projectRate) / 1000.0;
  var target = nearest(projected);
  final direction = velocity.sign;
  final next = direction > 0
      ? candidates.indexWhere((c) => c > pixels + 0.5)
      : candidates.lastIndexWhere((c) => c < pixels - 0.5);
  final isBehind = direction > 0
      ? candidates[target] <= pixels + 0.5
      : candidates[target] >= pixels - 0.5;
  if (isBehind && next != -1) target = next;
  return candidates[target];
}

class _DropletCarouselPhysics extends ScrollPhysics {
  const _DropletCarouselPhysics({super.parent});

  @override
  _DropletCarouselPhysics applyTo(ScrollPhysics? ancestor) =>
      _DropletCarouselPhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => _carouselReleaseSpring(momentum: false);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final fraction = position is PageMetrics ? position.viewportFraction : 1.0;
    final target = carouselReleaseTargetPixels(
      pixels: position.pixels,
      velocity: velocity,
      minScrollExtent: position.minScrollExtent,
      maxScrollExtent: position.maxScrollExtent,
      viewportDimension: position.viewportDimension,
      viewportFraction: fraction,
    );
    if (target == null) {
      return super.createBallisticSimulation(position, velocity);
    }
    if ((target - position.pixels).abs() <= 1e-9) return null;
    return ScrollSpringSimulation(
      _carouselReleaseSpring(momentum: velocity.abs() >= 500.0),
      position.pixels,
      target,
      velocity,
      tolerance: const Tolerance(velocity: 20.0, distance: 0.5),
    );
  }
}

/// Logical controller for [DropletCarousel].
///
/// Mirrors Flutter's page-controller ergonomics without exposing physical
/// page rotation. Logical pages are always `0..itemCount-1`; [index] is the
/// selected logical page (updated at selection time for programmatic moves,
/// matching UI SDK's page state), [page] is the continuous cyclic scroll
/// position modulo `itemCount` (used by slide scale/dim/progress), and
/// [progress] is `page / itemCount` in `0..1`.
class DropletCarouselController extends ChangeNotifier {
  DropletCarouselController({this.initialPage = 0, this.viewportFraction = 1.0})
    : assert(initialPage >= 0),
      assert(viewportFraction > 0 && viewportFraction < double.infinity);

  final int initialPage;
  final double viewportFraction;

  _DropletCarouselState? _state;
  bool _disposed = false;

  /// Whether this controller is attached to a mounted carousel.
  bool get hasClients => _state != null && _state!.mounted;

  /// Selected logical page, or null before attachment/disposal.
  int? get index => _state?._index;

  /// Continuous cyclic logical position in `[0, itemCount)`.
  double? get page => _state?._controllerPage;

  /// Normalized cyclic progress `page / itemCount` in `[0, 1]`.
  double get progress => _state?._controllerProgress ?? 0;

  void _requireAttached() {
    if (_disposed) {
      throw StateError('DropletCarouselController has been disposed.');
    }
    if (_state == null) {
      throw StateError(
        'DropletCarouselController is not attached to a DropletCarousel.',
      );
    }
  }

  void _attach(_DropletCarouselState state) {
    if (_disposed) {
      throw StateError('Cannot attach a disposed DropletCarouselController.');
    }
    if (_state != null && !identical(_state, state)) {
      throw StateError(
        'DropletCarouselController is already attached to another carousel.',
      );
    }
    _state = state;
  }

  void _detach(_DropletCarouselState state) {
    if (identical(_state, state)) _state = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Animates to logical [page]. The returned future completes when the
  /// transition settles, is superseded by another controller action, or the
  /// carousel/controller is disposed or detached.
  Future<void> animateToPage(
    int page, {
    Duration duration = DropletCarouselGlide.duration,
    Curve curve = DropletCarouselGlide.curve,
  }) {
    _requireAttached();
    return _state!._animateToPageFromController(page, duration, curve);
  }

  /// Immediately selects logical [page].
  void jumpToPage(int page) {
    _requireAttached();
    _state!._jumpToPageFromController(page);
  }

  Future<void> nextPage({
    Duration duration = DropletCarouselGlide.duration,
    Curve curve = DropletCarouselGlide.curve,
  }) {
    _requireAttached();
    final state = _state!;
    final target = _nextLogical(state._index, 1, state.widget);
    if (target == null) return Future<void>.value();
    return state._animateToPageFromController(target, duration, curve);
  }

  Future<void> previousPage({
    Duration duration = DropletCarouselGlide.duration,
    Curve curve = DropletCarouselGlide.curve,
  }) {
    _requireAttached();
    final state = _state!;
    final target = _nextLogical(state._index, -1, state.widget);
    if (target == null) return Future<void>.value();
    return state._animateToPageFromController(target, duration, curve);
  }

  int? _nextLogical(int current, int step, DropletCarousel widget) {
    final count = widget.itemCount;
    if (count <= 1) return null;
    final next = current + step;
    if (next >= 0 && next < count) return next;
    if (!widget.loop) return null;
    return (next + count) % count;
  }

  @override
  void dispose() {
    _disposed = true;
    final state = _state;
    _state = null;
    if (state != null) state._handleControllerDisposed(this);
    super.dispose();
  }
}

int _controllerLogicalIndex(
  DropletCarouselController controller, {
  int? itemCount,
}) {
  var page = controller.index ?? controller.initialPage;
  if (itemCount != null && itemCount > 0) {
    page = page.clamp(0, itemCount - 1);
  }
  return page;
}

int? _stepTarget(
  DropletCarouselController controller,
  int? itemCount,
  bool loop,
  bool previous,
) {
  final current = _controllerLogicalIndex(controller, itemCount: itemCount);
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
  DropletCarouselController controller,
  int target,
  BuildContext context,
  Duration duration,
  Curve curve,
) {
  if (!controller.hasClients) return;
  final reduced = dropletReducedMotion(context);
  if (reduced || duration.inMicroseconds <= 0) {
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
/// requested, and while the application is not resumed. Pausing preserves the
/// unspent part of the interval; a selection or turning autoplay on gives the
/// current page a full interval. The interval starts when an advance is
/// selected (not when its glide finishes), rotation wraps only when [loop] is
/// true and stops at the last page otherwise, and a tick arriving while a
/// previous glide is still in flight is skipped and re-armed.
///
/// An optional [controller] remains owned by the caller. Logical page changes
/// made through [DropletCarouselController.jumpToPage] and
/// [DropletCarouselController.animateToPage] are reflected by the carousel and
/// reported through [onPageChanged] at selection time (source UI SDK page
/// state semantics); [controller] reports continuous visual position through
/// [DropletCarouselController.page] while settling.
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
    this.duration = DropletCarouselGlide.duration,
    this.curve = DropletCarouselGlide.curve,
    this.loop = true,
    this.bend,
    this.fade,
    this.slideGap = 0,
  }) : assert(itemCount >= 0),
       assert(autoplayInterval > Duration.zero),
       assert(slideGap >= 0);

  /// Number of lazily built pages.
  final int itemCount;

  /// Builds the page at the requested logical index.
  final IndexedWidgetBuilder itemBuilder;

  /// Optional caller-owned logical controller. It is never disposed here.
  final DropletCarouselController? controller;

  /// Called when the selected logical page changes: immediately at target
  /// selection for programmatic moves, or when a drag/scroll centers on a new
  /// logical page. This mirrors UI SDK's page-state change (not settle).
  final ValueChanged<int>? onPageChanged;

  /// Axis along which pages are scrolled.
  final Axis scrollDirection;

  /// Overrides paging input behavior. By default mouse dragging is enabled
  /// alongside the inherited touch, stylus and trackpad behavior.
  final ScrollBehavior? scrollBehavior;

  /// Whether the carousel advances on its own.
  final bool autoplay;

  /// Delay between automatic advances. Rotation wraps; an interruption pauses
  /// the unspent part of the interval and resuming continues from there.
  final Duration autoplayInterval;

  /// Duration of a page transition. Reduced motion always jumps immediately.
  final Duration duration;

  /// Easing of a page transition.
  final Curve curve;

  /// Whether controls and autoplay wrap from the last page to the first and
  /// from the first page to the last.
  final bool loop;

  /// Optional thick glass on the two ends, with the source's push, swell and
  /// chromatic split. Off by default; [DropletCarouselBend.standard] is the
  /// kit's tuned glass (used by the pinned demos).
  final DropletCarouselBend? bend;

  /// Optional progressive fade/blur at the two ends, matching the source
  /// `fade` prop. Off by default; combined with [bend] both layers apply.
  final DropletCarouselFade? fade;

  /// Space between slide faces inside each page extent, in logical pixels.
  /// Only used to size [bend]'s glass from the middle slide; a PageView page
  /// that pads its child by half the gap each side passes the same value.
  final double slideGap;

  @override
  State<DropletCarousel> createState() => _DropletCarouselState();
}

class _DropletCarouselState extends State<DropletCarousel>
    with WidgetsBindingObserver {
  late DropletCarouselController _carouselController;
  bool _ownsController = false;
  PageController? _physical;
  int _rotation = 0;
  int _neighborRadius = 0;
  bool _loopActive = false;
  bool _suppressPhysicalPage = false;
  bool _suppressScrollNotifications = false;
  bool _suppressEdgeScrollNotifications = false;
  int _jumpSuppressionDepth = 0;
  Completer<void>? _pendingAnimation;
  int _animationSerial = 0;

  final ValueNotifier<int> _contentRevision = ValueNotifier<int>(0);
  final FocusNode _focusNode = FocusNode(
    debugLabel: 'DropletCarousel',
    canRequestFocus: false,
    skipTraversal: true,
  );
  final Set<int> _pointers = <int>{};
  Timer? _autoplayTimer;
  Stopwatch? _autoplayWatch;
  Duration _autoplayRemaining = Duration.zero;
  Duration _autoplayArmed = Duration.zero;
  bool _autoplayArmedRunning = false;
  int _index = 0;
  int _reportedIndex = 0;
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
  bool _disposed = false;
  bool _autoplayRestartPending = false;

  void _handlePagePaint() {
    if (!_disposed) _contentRevision.value++;
  }

  int _clampIndex(int value) =>
      widget.itemCount <= 0 ? 0 : value.clamp(0, widget.itemCount - 1);

  static int _mod(int value, int count) =>
      count <= 0 ? 0 : ((value % count) + count) % count;

  static double _modDouble(double value, int count) {
    if (count <= 0) return 0;
    final wrapped = value % count;
    final result = wrapped < 0 ? wrapped + count : wrapped;
    return result >= count ? 0 : result;
  }

  static int _neighborRadiusFor(double fraction) {
    if (!fraction.isFinite || fraction <= 0) return 0;
    final value = 1 / (2 * fraction) - 0.5;
    if (value <= 0) return 0;
    if (!value.isFinite || value > (1 << 20)) return 1 << 20;
    return value.ceil();
  }

  /// Maximum number of page cells a viewport can intersect at a fractional
  /// scroll position. A viewport covering `m` page extents still overlaps one
  /// extra cell at either end unless aligned exactly to page boundaries.
  static int _maxViewportSlotsFor(double fraction) {
    if (!fraction.isFinite || fraction <= 0) return 0;
    final pages = 1 / fraction;
    if (!pages.isFinite) return 1 << 30;
    final nearest = pages.roundToDouble();
    final whole = (pages - nearest).abs() < 1e-9;
    return (whole ? nearest.ceil() : pages.ceil()) + 1;
  }

  /// Mirrors source `canLoop`: maxScroll >= 2 * step - 1 requires at least
  /// three pages for integer page steps of at least one pixel. A single
  /// one-page drag in either direction must also stay fully inside the
  /// physical ring: with `r` neighbors visible around a centered page, the
  /// center needs `r + 1` slots of room on both sides (`2r + 3` slots total).
  /// Finally, every shortest programmatic glide (up to `count ~/ 2` pages)
  /// must fit between two fully-covered integer slots. Otherwise the loop
  /// falls back to a finite track rather than exposing blank edges or
  /// duplicating pages.
  static bool _canLoopFor(int count, double fraction) {
    if (count < 3) return false;
    if (!fraction.isFinite || fraction <= 0) return false;
    final radius = _neighborRadiusFor(fraction);
    final coverage = math.max(2 * radius + 3, _maxViewportSlotsFor(fraction));
    if (count < coverage) return false;
    final safeWindow = count - 1 - 2 * radius;
    return safeWindow >= count ~/ 2;
  }

  int _logicalForSlot(int slot) {
    final count = widget.itemCount;
    if (count <= 0) return 0;
    if (!_loopActive) return slot.clamp(0, count - 1);
    return _mod(slot + _rotation, count);
  }

  int _slotForLogical(int logical) {
    final count = widget.itemCount;
    if (count <= 0) return 0;
    if (!_loopActive) return logical.clamp(0, count - 1);
    return _mod(logical - _rotation, count);
  }

  double _continuousLogicalPage(double physicalPage) {
    final count = widget.itemCount;
    if (count <= 0) return 0;
    if (!_loopActive) return physicalPage.clamp(0.0, count - 1.0).toDouble();
    return _modDouble(physicalPage + _rotation, count);
  }

  double get _controllerPage {
    final count = widget.itemCount;
    if (count <= 0) return 0;
    final physical = _physical;
    if (physical == null || !physical.hasClients) return _index.toDouble();
    final page = physical.page;
    if (page == null || !page.isFinite) return _index.toDouble();
    return _continuousLogicalPage(page);
  }

  double get _controllerProgress {
    final count = widget.itemCount;
    return count <= 0 ? 0 : _controllerPage / count;
  }

  double _visualPixels(PageController controller) {
    if (!controller.hasClients || controller.positions.length != 1) return 0;
    final position = controller.position;
    final pixels = position.pixels;
    if (!_loopActive || widget.itemCount <= 1) return pixels;
    final unit =
        position.viewportDimension * _carouselController.viewportFraction;
    if (!unit.isFinite || unit <= 0) return pixels;
    return pixels + _rotation * unit;
  }

  void _handlePhysicalScroll() {
    if (_disposed) return;
    _carouselController._notify();
  }

  PageController _createPhysical(int logicalInitial) {
    final count = widget.itemCount;
    final fraction = _carouselController.viewportFraction;
    _neighborRadius = _neighborRadiusFor(fraction);
    _loopActive = widget.loop && _canLoopFor(count, fraction);
    _index = _clampIndex(logicalInitial);
    int initialSlot;
    if (_loopActive) {
      final center = count ~/ 2;
      _rotation = _mod(_index - center, count);
      initialSlot = center;
    } else {
      _rotation = 0;
      initialSlot = _index;
    }
    final physical = PageController(
      viewportFraction: fraction,
      initialPage: initialSlot,
    );
    physical.addListener(_handlePhysicalScroll);
    return physical;
  }

  void _replacePhysical(int logicalInitial) {
    // The old PageView is torn down without a ScrollEndNotification, so any
    // in-progress scroll state it owned must be cleared before autoplay can
    // resume.
    _scrollInProgress = false;
    _userScrolling = false;
    _autoplayRestartPending = false;
    _jumpSuppressionDepth = 0;
    _suppressScrollNotifications = false;
    _suppressEdgeScrollNotifications = false;
    _suppressPhysicalPage = false;
    final old = _physical;
    old?.removeListener(_handlePhysicalScroll);
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _physical = _createPhysical(logicalInitial);
  }

  void _completePendingAnimation() {
    _animationSerial++;
    final pending = _pendingAnimation;
    _pendingAnimation = null;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  void _handleControllerDisposed(DropletCarouselController controller) {
    if (!identical(_carouselController, controller)) return;
    _completePendingAnimation();
    _navigating = false;
  }

  @override
  void initState() {
    super.initState();
    _playing = widget.autoplay;
    _autoplayRemaining = widget.autoplayInterval;
    final supplied = widget.controller;
    _carouselController =
        supplied ??
        DropletCarouselController(initialPage: 0, viewportFraction: 1.0);
    _ownsController = supplied == null;
    _carouselController._attach(this);
    _physical = _createPhysical(_carouselController.initialPage);
    _reportedIndex = _index;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _focusNode.addListener(_handleFocusChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _handleFocusChange();
    });
  }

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
      _completePendingAnimation();
      _navigating = false;
      final previous = _carouselController;
      final previousOwned = _ownsController;
      previous._detach(this);
      if (previousOwned) {
        WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
      }
      final currentIndex = _index;
      final supplied = widget.controller;
      _carouselController =
          supplied ??
          DropletCarouselController(
            initialPage: _clampIndex(currentIndex),
            viewportFraction: 1.0,
          );
      _ownsController = supplied == null;
      _carouselController._attach(this);
      final initial = supplied == null
          ? _clampIndex(currentIndex)
          : _clampIndex(supplied.initialPage);
      _replacePhysical(initial);
      _reportedIndex = _index;
      resync = true;
    }
    if (oldWidget.itemCount != widget.itemCount) {
      _completePendingAnimation();
      _navigating = false;
      final clamped = _clampIndex(_index);
      if (clamped != _index) {
        _index = clamped;
        if (widget.itemCount > 0) _pendingClamp = clamped;
      }
      _replacePhysical(_index);
      _scheduleReconcile();
      resync = true;
    }
    if (oldWidget.loop != widget.loop) {
      _completePendingAnimation();
      _navigating = false;
      _replacePhysical(_index);
      resync = true;
    }
    var restart = false;
    if (oldWidget.autoplay != widget.autoplay) {
      _playing = widget.autoplay;
      resync = true;
      restart = true;
    }
    if (oldWidget.autoplayInterval != widget.autoplayInterval) {
      resync = true;
      restart = true;
    }
    if (resync) _syncAutoplay(restart: restart);
  }

  int? _pendingClamp;

  void _scheduleReconcile() {
    if (_reconcileScheduled) return;
    _reconcileScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reconcileScheduled = false;
      if (!mounted || _disposed) return;
      if (_pendingClamp == _index && widget.itemCount > 0) {
        _notifyPageChanged(_index);
        _carouselController._notify();
      }
      _pendingClamp = null;
    });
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

  void _handlePointerPanZoomStart(PointerPanZoomStartEvent event) {
    if (_pointers.add(event.pointer)) _syncAutoplay();
  }

  void _handlePointerEnd(PointerEvent event) {
    if (_pointers.remove(event.pointer)) _syncAutoplay();
  }

  void _handlePointerPanZoomEnd(PointerPanZoomEndEvent event) {
    if (_pointers.remove(event.pointer)) _syncAutoplay();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (_suppressScrollNotifications) return false;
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
      if (changed) {
        _syncAutoplay();
        _scheduleUserScrollRecenter();
      }
    }
    return false;
  }

  bool _isIdleForRecenter() {
    final physical = _physical;
    if (physical == null || !physical.hasClients) return false;
    if (_pointers.isNotEmpty) return false;
    if (physical.position.isScrollingNotifier.value) return false;
    return true;
  }

  void _scheduleUserScrollRecenter() {
    if (_navigating) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _disposed || _navigating || _scrollInProgress) return;
      if (!_isIdleForRecenter()) return;
      final physical = _physical;
      if (physical == null || !physical.hasClients) return;
      final raw = physical.page;
      if (raw == null || !raw.isFinite) return;
      final slot = raw.round().clamp(0, widget.itemCount - 1);
      final logical = _logicalForSlot(slot);
      if (logical != _index) {
        setState(() => _index = logical);
        _notifyPageChanged(logical);
        _carouselController._notify();
      }
      _recenterAtRest(logical: logical);
      if (_autoplayRestartPending) {
        _autoplayRestartPending = false;
        _syncAutoplay(restart: true);
      }
    });
  }

  void _jumpPhysical(int page, {bool suppressEdge = false}) =>
      _jumpPhysicalPage(page.toDouble(), suppressEdge: suppressEdge);

  void _jumpPhysicalPage(double page, {bool suppressEdge = false}) {
    final physical = _physical;
    if (physical == null ||
        !physical.hasClients ||
        physical.positions.length != 1) {
      return;
    }
    final position = physical.position;
    if (!position.hasPixels || !position.hasViewportDimension) return;
    final currentPage = physical.page;
    if (currentPage == null || !currentPage.isFinite) return;
    final unit =
        position.viewportDimension * _carouselController.viewportFraction;
    if (!unit.isFinite || unit <= 0) return;
    final count = widget.itemCount;
    final target = count <= 0 ? 0.0 : page.clamp(0.0, (count - 1).toDouble());
    final targetPixels = position.pixels + (target - currentPage) * unit;
    _jumpPixels(targetPixels, suppressEdge: suppressEdge);
  }

  void _jumpPixels(double pixels, {bool suppressEdge = false}) {
    final physical = _physical;
    if (physical == null ||
        !physical.hasClients ||
        physical.positions.length != 1) {
      return;
    }
    // Suppress only the synchronous notifications dispatched by jumpTo.
    // Restoring immediately (with a nesting depth for safety) avoids stale
    // post-frame callbacks clearing a later jump's suppression early, and
    // leaves the following animateToPage's ScrollStart/End visible.
    _jumpSuppressionDepth++;
    final previousEdgeSuppression = _suppressEdgeScrollNotifications;
    _suppressScrollNotifications = true;
    _suppressPhysicalPage = true;
    _suppressEdgeScrollNotifications = previousEdgeSuppression || suppressEdge;
    try {
      physical.position.jumpTo(pixels);
    } finally {
      _jumpSuppressionDepth--;
      _suppressEdgeScrollNotifications = previousEdgeSuppression;
      if (_jumpSuppressionDepth == 0) {
        _suppressScrollNotifications = false;
        _suppressPhysicalPage = false;
      }
    }
  }

  void _recenterAtRest({required int logical}) {
    if (!_loopActive || !mounted || _disposed || _navigating) return;
    if (!_isIdleForRecenter()) return;
    final physical = _physical;
    final count = widget.itemCount;
    if (physical == null || !physical.hasClients || count <= 0) return;
    final raw = physical.page;
    if (raw == null || !raw.isFinite) return;
    final center = count ~/ 2;
    final current = raw.round().clamp(0, count - 1);
    final newRotation = _mod(logical - center, count);
    if (current == center &&
        newRotation == _rotation &&
        (raw - center).abs() < 1e-6) {
      return;
    }
    setState(() {
      _rotation = newRotation;
    });
    _jumpPhysical(center, suppressEdge: true);
    _carouselController._notify();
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
    if (_focusWithin) return false;
    if (!widget.loop && _index >= widget.itemCount - 1) return false;
    return true;
  }

  /// Pauses or resumes autoplay. Pausing preserves the unspent interval, as
  /// UI SDK's createAutoplay does; [restart] gives the page a full interval.
  void _syncAutoplay({bool restart = false}) {
    if (restart) {
      _cancelAutoplayTimers();
      _autoplayRemaining = widget.autoplayInterval;
    }
    if (_canAutoplay) {
      if (!_autoplayArmedRunning) {
        var remaining = _autoplayRemaining;
        if (remaining <= Duration.zero || remaining > widget.autoplayInterval) {
          remaining = widget.autoplayInterval;
        }
        _armAutoplay(remaining);
      }
      return;
    }
    if (_autoplayArmedRunning) {
      final elapsed = _autoplayWatch?.elapsed ?? Duration.zero;
      final spent = elapsed > _autoplayArmed ? _autoplayArmed : elapsed;
      _autoplayRemaining = _autoplayArmed - spent;
      _cancelAutoplayTimers();
    }
  }

  void _armAutoplay(Duration remaining) {
    _cancelAutoplayTimers();
    _autoplayRemaining = remaining;
    _autoplayArmed = remaining;
    _autoplayArmedRunning = true;
    _autoplayWatch = Stopwatch()..start();
    _autoplayTimer = Timer(remaining, _onAutoplayTick);
  }

  void _cancelAutoplayTimers() {
    _autoplayTimer?.cancel();
    _autoplayTimer = null;
    _autoplayWatch?.stop();
    _autoplayWatch = null;
    _autoplayArmedRunning = false;
  }

  void _notifyPageChanged(int index) {
    if (index == _reportedIndex) return;
    _reportedIndex = index;
    widget.onPageChanged?.call(index);
  }

  void _onAutoplayTick() {
    _cancelAutoplayTimers();
    _autoplayRemaining = widget.autoplayInterval;
    if (!mounted || _disposed || !_canAutoplay) return;
    final count = widget.itemCount;
    if (count <= 1) return;
    if (_navigating) {
      // A glide is still arriving (only possible when interval < glide):
      // skip this turn and give the settled slide a fresh interval.
      _armAutoplay(widget.autoplayInterval);
      return;
    }
    final target = widget.loop ? (_index + 1) % count : _index + 1;
    if (target >= count) return;
    unawaited(_goToIndex(target, autoplay: true));
  }

  void _validateTarget(int page) {
    final count = widget.itemCount;
    if (count <= 0) {
      throw RangeError.range(page, 0, 0, 'page', 'Carousel has no pages.');
    }
    if (page < 0 || page >= count) {
      throw RangeError.range(page, 0, count - 1, 'page');
    }
  }

  Future<void> _goToIndex(int target, {bool autoplay = false}) =>
      _startProgrammatic(widget.duration, widget.curve, target);

  Future<void> _animateToPageFromController(
    int page,
    Duration duration,
    Curve curve,
  ) {
    _validateTarget(page);
    return _startProgrammatic(duration, curve, page);
  }

  void _jumpToPageFromController(int page) {
    _validateTarget(page);
    _jumpToPageInternal(page);
  }

  void _jumpToPageInternal(int page) {
    if (!mounted || _disposed) return;
    final count = widget.itemCount;
    if (count <= 0) return;
    _completePendingAnimation();
    _navigating = false;
    final stopAtEnd =
        !widget.loop && count > 1 && _playing && page >= count - 1;
    if (page != _index || stopAtEnd) {
      setState(() {
        _index = page;
        if (stopAtEnd) _playing = false;
      });
    }
    _notifyPageChanged(page);
    _carouselController._notify();
    _syncAutoplay(restart: true);
    if (_physical == null || !_physical!.hasClients) {
      _replacePhysical(page);
      return;
    }
    if (_loopActive) {
      final center = count ~/ 2;
      final newRotation = _mod(page - center, count);
      setState(() => _rotation = newRotation);
      _jumpPhysical(center);
    } else {
      _jumpPhysical(page);
    }
  }

  ({double start, int targetSlot, int rotation})? _planLoopGlide({
    required double physicalPage,
    required int targetLogical,
  }) {
    final count = widget.itemCount;
    final fraction = _carouselController.viewportFraction;
    if (count <= 0 || !fraction.isFinite || fraction <= 0) return null;
    final halfViewport = 1 / (2 * fraction);
    final safeLow = math.max(0.0, halfViewport - 0.5);
    final safeHigh = math.min(
      (count - 1).toDouble(),
      count - halfViewport - 0.5,
    );
    if (safeHigh < safeLow) return null;
    final firstSafeSlot = _neighborRadius;
    final lastSafeSlot = count - 1 - _neighborRadius;
    if (firstSafeSlot > lastSafeSlot) return null;
    final centerLogical = _modDouble(physicalPage + _rotation, count);
    const epsilon = 1e-7;

    double? bestStart;
    int? bestTargetSlot;
    int? bestRotation;
    var bestTravel = double.infinity;
    var bestForward = false;
    var bestRotationDistance = 1 << 30;
    var bestJump = double.infinity;
    for (var slot = firstSafeSlot; slot <= lastSafeSlot; slot++) {
      final rotation = _mod(targetLogical - slot, count);
      final start = _modDouble(centerLogical - rotation, count);
      if (start < safeLow - epsilon || start > safeHigh + epsilon) continue;
      final travel = (slot - start).abs();
      final forward = slot >= start;
      var rotationDistance = (rotation - _rotation).abs();
      if (rotationDistance > count ~/ 2) {
        rotationDistance = count - rotationDistance;
      }
      final jump = (start - physicalPage).abs();
      final sameTravel = (travel - bestTravel).abs() <= epsilon;
      final better =
          travel < bestTravel - epsilon ||
          (sameTravel &&
              ((forward && !bestForward) ||
                  (forward == bestForward &&
                      (rotationDistance < bestRotationDistance ||
                          (rotationDistance == bestRotationDistance &&
                              jump < bestJump - epsilon)))));
      if (better) {
        bestStart = start;
        bestTargetSlot = slot;
        bestRotation = rotation;
        bestTravel = travel;
        bestForward = forward;
        bestRotationDistance = rotationDistance;
        bestJump = jump;
      }
    }
    if (bestStart == null || bestTargetSlot == null || bestRotation == null) {
      return null;
    }
    return (
      start: bestStart,
      targetSlot: bestTargetSlot,
      rotation: bestRotation,
    );
  }

  Future<void> _startProgrammatic(Duration duration, Curve curve, int target) {
    if (!mounted || _disposed) return Future<void>.value();
    final count = widget.itemCount;
    if (count <= 0) return Future<void>.value();
    final bounded = target.clamp(0, count - 1);
    _completePendingAnimation();
    final wasNavigating = _navigating;
    _navigating = false;
    final physical = _physical;
    final hadClients =
        physical != null &&
        physical.hasClients &&
        physical.positions.length == 1;
    double? rawPage;
    if (hadClients) {
      final raw = physical.page;
      if (raw != null && raw.isFinite) rawPage = raw;
    }
    final stopAtEnd =
        !widget.loop && count > 1 && _playing && bounded >= count - 1;
    if (bounded != _index || stopAtEnd || wasNavigating) {
      setState(() {
        _index = bounded;
        if (stopAtEnd) _playing = false;
      });
    }
    _notifyPageChanged(bounded);
    _carouselController._notify();
    _syncAutoplay(restart: true);
    final completer = Completer<void>();
    _pendingAnimation = completer;
    _navigating = true;
    final serial = _animationSerial;
    if (!hadClients) {
      _replacePhysical(bounded);
      _navigating = false;
      if (identical(_pendingAnimation, completer)) _pendingAnimation = null;
      if (!completer.isCompleted) completer.complete();
      return completer.future;
    }
    if (_reduced || duration.inMicroseconds <= 0) {
      if (_loopActive) {
        final center = count ~/ 2;
        final newRotation = _mod(bounded - center, count);
        if (newRotation != _rotation) {
          setState(() => _rotation = newRotation);
        }
        _jumpPhysical(center);
      } else {
        _jumpPhysical(bounded);
      }
      _finishProgrammatic(serial, bounded, completer);
      return completer.future;
    }
    if (_loopActive) {
      final fromPage = rawPage ?? (count ~/ 2).toDouble();
      final plan = _planLoopGlide(
        physicalPage: fromPage,
        targetLogical: bounded,
      );
      if (plan != null) {
        if (plan.rotation != _rotation) {
          setState(() => _rotation = plan.rotation);
        }
        if ((plan.start - fromPage).abs() > 1e-6) {
          _jumpPhysicalPage(plan.start, suppressEdge: true);
        }
        _runProgrammaticAnimation(
          physical,
          serial,
          bounded,
          completer,
          targetSlot: plan.targetSlot,
          duration: duration,
          curve: curve,
        );
        return completer.future;
      }
    }
    _runProgrammaticAnimation(
      physical,
      serial,
      bounded,
      completer,
      targetSlot: _loopActive ? _slotForLogical(bounded) : bounded,
      duration: duration,
      curve: curve,
    );
    return completer.future;
  }

  Future<void> _runProgrammaticAnimation(
    PageController physical,
    int serial,
    int targetLogical,
    Completer<void> completer, {
    required int targetSlot,
    required Duration duration,
    required Curve curve,
  }) async {
    try {
      await physical.animateToPage(
        targetSlot,
        duration: duration,
        curve: curve,
      );
    } catch (_) {
      // Superseded/disposed animations complete their pending future below.
    }
    if (!completer.isCompleted) {
      _finishProgrammatic(serial, targetLogical, completer);
    }
  }

  void _finishProgrammatic(
    int serial,
    int targetLogical,
    Completer<void> completer,
  ) {
    if (!mounted || _disposed || serial != _animationSerial) {
      if (!completer.isCompleted) completer.complete();
      return;
    }
    _navigating = false;
    if (_loopActive) {
      final physical = _physical;
      final count = widget.itemCount;
      if (physical != null && physical.hasClients && count > 0) {
        final raw = physical.page;
        if (raw != null && raw.isFinite) {
          final current = raw.round().clamp(0, count - 1);
          final center = count ~/ 2;
          final centerRotation = _mod(targetLogical - center, count);
          if (current != center || centerRotation != _rotation) {
            setState(() => _rotation = centerRotation);
            _jumpPhysical(center, suppressEdge: true);
          }
        }
      }
    }
    _syncAutoplay();
    _carouselController._notify();
    if (identical(_pendingAnimation, completer)) _pendingAnimation = null;
    if (!completer.isCompleted) completer.complete();
  }

  void _handlePhysicalPageChanged(int physicalIndex) {
    if (!mounted || _disposed || _navigating || _suppressPhysicalPage) return;
    final count = widget.itemCount;
    if (count <= 0 || physicalIndex < 0 || physicalIndex >= count) return;
    final logical = _logicalForSlot(physicalIndex);
    var stopAtEnd = false;
    if (!widget.loop && count > 1 && _playing && logical >= count - 1) {
      _playing = false;
      stopAtEnd = true;
    }
    final changed = logical != _index || stopAtEnd;
    if (changed) {
      setState(() {
        _index = logical;
        if (stopAtEnd) _playing = false;
      });
      _notifyPageChanged(logical);
      _carouselController._notify();
      _autoplayRestartPending = true;
      _syncAutoplay(restart: true);
    }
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
      _syncAutoplay(restart: true);
      return;
    }
    setState(() => _playing = true);
    if (!widget.loop && _index >= widget.itemCount - 1) {
      unawaited(_goToIndex(0));
    } else {
      _syncAutoplay(restart: true);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _completePendingAnimation();
    _cancelAutoplayTimers();
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _contentRevision.dispose();
    final physical = _physical;
    _physical = null;
    physical?.removeListener(_handlePhysicalScroll);
    physical?.dispose();
    _carouselController._detach(this);
    if (_ownsController) _carouselController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final behavior =
        widget.scrollBehavior ??
        ScrollConfiguration.of(context).copyWith(
          scrollbars: false,
          overscroll: false,
          dragDevices: {
            ...ScrollConfiguration.of(context).dragDevices,
            PointerDeviceKind.mouse,
          },
        );
    final physical = _physical!;
    Widget pages = PageView.custom(
      key: ObjectKey(physical),
      controller: physical,
      scrollDirection: widget.scrollDirection,
      scrollBehavior: behavior,
      physics: _DropletCarouselPhysics(
        parent: behavior.getScrollPhysics(context),
      ),
      // Snapping is provided by _DropletCarouselPhysics with the source UI
      // SDK projection/min-fling target law rather than PageScrollPhysics's
      // fixed half-page velocity threshold.
      pageSnapping: false,
      onPageChanged: _handlePhysicalPageChanged,
      childrenDelegate: SliverChildBuilderDelegate(
        (context, slot) {
          final logical = _logicalForSlot(slot);
          Widget page = widget.itemBuilder(context, logical);
          if (widget.bend != null) {
            page = _CarouselPagePaintObserver(
              onPaint: _handlePagePaint,
              child: page,
            );
          }
          return KeyedSubtree(key: ValueKey<int>(logical), child: page);
        },
        childCount: widget.itemCount,
        findChildIndexCallback: (Key key) {
          if (key is ValueKey<int>) return _slotForLogical(key.value);
          return null;
        },
        semanticIndexCallback: (Widget _, int slot) => _logicalForSlot(slot),
      ),
    );
    if (widget.bend != null || widget.fade != null) {
      pages = DropletCarouselEdge(
        bend: widget.bend,
        fade: widget.fade,
        axis: widget.scrollDirection,
        slideGap: widget.slideGap,
        controller: physical,
        itemCount: widget.itemCount,
        contentRevision: widget.bend == null ? null : _contentRevision,
        visualOffset: _loopActive ? () => _visualPixels(physical) : null,
        scrollNotificationsSuppressed: () => _suppressEdgeScrollNotifications,
        child: pages,
      );
    }
    return _DropletCarouselScope(
      state: this,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handlePointerDown,
        onPointerPanZoomStart: _handlePointerPanZoomStart,
        onPointerUp: _handlePointerEnd,
        onPointerCancel: _handlePointerEnd,
        onPointerPanZoomEnd: _handlePointerPanZoomEnd,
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

class _CarouselPagePaintObserver extends SingleChildRenderObjectWidget {
  const _CarouselPagePaintObserver({
    required this.onPaint,
    required super.child,
  });

  final VoidCallback onPaint;

  @override
  _RenderCarouselPagePaintObserver createRenderObject(BuildContext context) =>
      _RenderCarouselPagePaintObserver(onPaint);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderCarouselPagePaintObserver renderObject,
  ) {
    renderObject.onPaint = onPaint;
  }
}

class _RenderCarouselPagePaintObserver extends RenderProxyBox {
  _RenderCarouselPagePaintObserver(this.onPaint);

  VoidCallback onPaint;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    onPaint();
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
    this.duration = DropletCarouselGlide.duration,
    this.curve = DropletCarouselGlide.curve,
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
  final DropletCarouselController? controller;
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
    this.duration = DropletCarouselGlide.duration,
    this.curve = DropletCarouselGlide.curve,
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
  final DropletCarouselController? controller;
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
  final DropletCarouselController? controller;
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
  int? _controllerIndexSnapshot;

  @override
  void initState() {
    super.initState();
    _controllerIndexSnapshot = widget.controller?.index;
    widget.controller?.addListener(_changed);
    _refreshAfterFrame();
  }

  void _changed() {
    final index = widget.controller?.index;
    if (index == _controllerIndexSnapshot) return;
    _controllerIndexSnapshot = index;
    if (mounted) setState(() {});
  }

  void _refreshAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controllerIndexSnapshot = widget.controller?.index;
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(_CarouselStepButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_changed);
      widget.controller?.addListener(_changed);
      _controllerIndexSnapshot = widget.controller?.index;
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
    this.duration = DropletCarouselGlide.duration,
    this.curve = DropletCarouselGlide.curve,
  }) : assert(spacing >= 0),
       assert(dotSize > 0),
       assert(activeWidth > 0);

  final DropletCarouselController? controller;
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
  int? _controllerIndexSnapshot;

  @override
  void initState() {
    super.initState();
    _controllerIndexSnapshot = widget.controller?.index;
    widget.controller?.addListener(_changed);
    _refreshAfterFrame();
  }

  void _changed() {
    final index = widget.controller?.index;
    if (index == _controllerIndexSnapshot) return;
    _controllerIndexSnapshot = index;
    if (mounted) setState(() {});
  }

  void _refreshAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _controllerIndexSnapshot = widget.controller?.index;
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(DropletCarouselIndicators oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_changed);
      widget.controller?.addListener(_changed);
      _controllerIndexSnapshot = widget.controller?.index;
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
                    ? _controllerLogicalIndex(
                        widget.controller!,
                        itemCount: count,
                      )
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

  final DropletCarouselController? controller;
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
