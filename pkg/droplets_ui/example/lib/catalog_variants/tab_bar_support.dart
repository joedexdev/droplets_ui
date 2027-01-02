import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, KeyRepeatEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_icon.dart';
import '../catalog_icons.dart';

// The tab bar and vertical tabs share the pinned stage palette, the Hugeicons
// outlines used by the reference demos and a few small spring helpers.

const tabBarStageLight = Color(0xFFECECEE);
const tabBarStageDark = Color(0xFF121315);

const _accentLight = Color(0xFF0055B3);
const _accentDark = Color(0xFF7AC0FF);
const _inkLight = Color(0xFF171717);
const _inkDark = Color(0xFFFFFFFF);
const _focusRing = Color(0xFF3291FF);
const _pillLight = Color(0x13000000); // black / 7.5%
const _pillDark = Color(0x57000000); // black / 34%

Color tabBarStageColor(Brightness brightness) =>
    brightness == Brightness.dark ? tabBarStageDark : tabBarStageLight;

Color tabBarAccentColor(Brightness brightness) =>
    brightness == Brightness.dark ? _accentDark : _accentLight;

Color tabBarInkColor(Brightness brightness) =>
    brightness == Brightness.dark ? _inkDark : _inkLight;

/// The reference demo stages sit on the flat page colour. Paint it once as a
/// perceived scene source so the glass samples the same pixels it draws over.
class TabBarStageBackdrop extends CustomPainter {
  const TabBarStageBackdrop(this.brightness);
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    canvas.drawColor(tabBarStageColor(brightness), BlendMode.src);
    canvas.restore();
  }

  @override
  bool shouldRepaint(TabBarStageBackdrop oldDelegate) =>
      brightness != oldDelegate.brightness;
}

/// Hairline and top/bottom sheen drawn over a tab surface. Upstream's
/// `ring-1 ring-black/10 ring-inset` plus the frosted/hybrid face's shine.
@immutable
class TabBarRim {
  const TabBarRim({this.hairline, this.top = 0, this.bottom = 0});
  final Color? hairline;
  final double top, bottom;
}

/// A passive glass surface behind a bar's foreground content. The surface
/// paints only its own shape, so an optical lens may lift past the bar edge.
/// [shadows] use the same rounded contour behind the glass (upstream
/// `FROSTED.shadow`: floating 8/24/0.12, panel 7.4/6.3/0.032 here).
class TabBarGlassSurface extends StatelessWidget {
  const TabBarGlassSurface({
    super.key,
    required this.material,
    required this.shape,
    required this.child,
    this.shadows = const [],
    this.rim,
  });

  final DropletMaterial material;
  final ShapeBorder shape;
  final Widget child;
  final List<BoxShadow> shadows;
  final TabBarRim? rim;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: ExcludeSemantics(
            // Isolate the passive glass + Gaussian shadow blur from 60 Hz
            // lens travel and bar transform updates.
            child: RepaintBoundary(
              child: CustomPaint(
                painter: shadows.isEmpty
                    ? null
                    : _TabShadowPainter(shape, shadows),
                child: DropletSurface(
                  material: material,
                  shape: shape,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
      // Live hybrid/frosted faces draw their own face hairline and kitLight
      // rim in DropletSurface once the shader program is ready (upstream
      // GlassLayer clears the fallback ring-1 ring-inset). Keep the explicit
      // painter only for the solid no-shader fallback so live surfaces do not
      // get a second inset ring.
      if (rim != null && material.isSolid)
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _TabRimPainter(shape, rim!),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      child,
    ],
  );
}

class _TabShadowPainter extends CustomPainter {
  const _TabShadowPainter(this.shape, this.shadows);
  final ShapeBorder shape;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    for (final shadow in shadows) {
      final path = shape.getOuterPath(
        box.shift(shadow.offset).inflate(shadow.spreadRadius),
      );
      // Flutter's BoxShadow radius-to-sigma conversion (blurRadius * 0.57735
      // + 0.5; 0.57735 is Flutter's 1/sqrt(3) approximation, not sqrt(2/pi)).
      final sigma = math.max(0.0, shadow.blurRadius * 0.57735 + 0.5);
      canvas.drawPath(
        path,
        Paint()
          ..color = shadow.color
          ..maskFilter = sigma > 0
              ? MaskFilter.blur(BlurStyle.normal, sigma)
              : null,
      );
    }
  }

  @override
  bool shouldRepaint(_TabShadowPainter oldDelegate) =>
      oldDelegate.shape != shape || !listEquals(oldDelegate.shadows, shadows);
}

class _TabRimPainter extends CustomPainter {
  const _TabRimPainter(this.shape, this.rim);
  final ShapeBorder shape;
  final TabBarRim rim;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final outer = shape.getOuterPath(rect);
    canvas.save();
    canvas.clipPath(outer);
    if (rim.hairline != null) {
      // A 2 px stroke on the contour, clipped inside, leaves the 1 px inset ring.
      canvas.drawPath(
        outer,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = rim.hairline!,
      );
    }
    if (rim.top > 0 || rim.bottom > 0) {
      final inset = shape.getOuterPath(rect.deflate(1.0));
      final shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Color.fromRGBO(255, 255, 255, rim.top),
          const Color.fromRGBO(255, 255, 255, 0),
          const Color.fromRGBO(255, 255, 255, 0),
          Color.fromRGBO(255, 255, 255, rim.bottom),
        ],
        stops: const [0.0, 0.09, 0.91, 1.0],
      ).createShader(rect);
      canvas.drawPath(
        inset,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..shader = shader,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TabRimPainter oldDelegate) =>
      oldDelegate.shape != shape ||
      oldDelegate.rim.hairline != rim.hairline ||
      oldDelegate.rim.top != rim.top ||
      oldDelegate.rim.bottom != rim.bottom;
}

/// Hugeicons outlines pinned by the upstream demos. Three are already in the
/// repository's reference icon set; the rest are kept here as native paths.
enum TabBarGlyphIcon {
  musicNote03,
  library,
  favourite,
  user,
  home03,
  mail01,
  search01,
  crop,
  cursor01,
  layers01,
  text,
}

class TabBarGlyph extends StatelessWidget {
  const TabBarGlyph(this.glyph, {super.key, this.size, this.color});

  final TabBarGlyphIcon glyph;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final side = size ?? IconTheme.of(context).size ?? 24;
    final ink = color ?? IconTheme.of(context).color ?? const Color(0xFF171717);
    switch (glyph) {
      case TabBarGlyphIcon.library:
        return ReferenceIcon(
          CatalogIcons.library_books_outlined,
          size: side,
          color: ink,
        );
      case TabBarGlyphIcon.favourite:
        return ReferenceIcon(
          CatalogIcons.favorite_border,
          size: side,
          color: ink,
        );
      case TabBarGlyphIcon.search01:
        return ReferenceIcon(CatalogIcons.search, size: side, color: ink);
      default:
        return ExcludeSemantics(
          child: CustomPaint(
            size: Size.square(side),
            painter: _HugeGlyphPainter(_glyphShapes[glyph]!, ink),
          ),
        );
    }
  }
}

@immutable
class _GlyphShape {
  const _GlyphShape({required this.paths, required this.circles});
  final List<Path> paths;
  final List<_GlyphCircle> circles;
}

@immutable
class _GlyphCircle {
  const _GlyphCircle(this.cx, this.cy, this.r);
  final double cx, cy, r;
}

class _HugeGlyphPainter extends CustomPainter {
  const _HugeGlyphPainter(this.shape, this.color);
  final _GlyphShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    for (final path in shape.paths) {
      canvas.drawPath(path, paint);
    }
    for (final circle in shape.circles) {
      canvas.drawCircle(Offset(circle.cx, circle.cy), circle.r, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HugeGlyphPainter oldDelegate) =>
      color != oldDelegate.color || shape != oldDelegate.shape;
}

@immutable
class DropletFloatingTabBarItem {
  const DropletFloatingTabBarItem({
    required this.value,
    required this.label,
    required this.glyph,
  });
  final String value, label;
  final TabBarGlyphIcon glyph;
}

enum TabBarLensKind { frosted, liquid }

final class _Spring {
  _Spring(this.x);
  double x;
  double velocity = 0;

  void snap(double target) {
    x = target;
    velocity = 0;
  }

  /// Analytic damped spring in the same form as the reference motion. Returns
  /// true while the value has not yet come to rest.
  bool step(
    double target,
    double omega,
    double zeta,
    double dt, {
    required double threshold,
    required double velocityThreshold,
  }) {
    final d = x - target;
    if (dt > 0) {
      if (zeta > 0.9995) {
        final b = velocity + omega * d;
        final e = math.exp(-omega * dt);
        if (e == 0) {
          snap(target);
          return false;
        }
        x = target + (d + b * dt) * e;
        velocity = (velocity - omega * b * dt) * e;
      } else {
        final wd = omega * math.sqrt(1 - zeta * zeta);
        final e = math.exp(-zeta * omega * dt);
        if (e == 0) {
          snap(target);
          return false;
        }
        final b = (velocity + zeta * omega * d) / wd;
        final c = math.cos(wd * dt);
        final s = math.sin(wd * dt);
        final delta = (d * c + b * s) * e;
        x = target + delta;
        velocity = e * wd * (b * c - d * s) - zeta * omega * delta;
      }
    }
    // Upstream stepSpring internal scale-based snap (engine.ts:451-457).
    final scale = math.max(1.0, target.abs());
    if ((x - target).abs() < 5e-4 * scale && velocity.abs() < 0.005 * scale) {
      snap(target);
      return false;
    }
    if ((x - target).abs() < threshold && velocity.abs() < velocityThreshold) {
      snap(target);
      return false;
    }
    return true;
  }
}

double _tanh(double z) {
  if (z > 20) return 1;
  if (z < -20) return -1;
  final e = math.exp(2 * z);
  return (e - 1) / (e + 1);
}

/// Soft-limit ramp from `glass-tab-bar-motion.ts`: past `low` and `high` a
/// value advances progressively less toward the asymptotic tail.
double _soft(double x, double low, double high) {
  final edge = x.clamp(low, high).toDouble();
  final tail = (high - low) / 3;
  return tail > 0 ? edge + tail * _tanh((0.55 * (x - edge)) / tail) : edge;
}

/// Speed-driven lens flex (`createFlex` in upstream `glass-tab-bar-motion.ts`):
/// speeding up lengthens and thins the lens; slowing down gathers it.
final class _TabBarFlex {
  final width = _Spring(1);
  final height = _Spring(1);
  final drift = _Spring(0);
  double? _at;
  double _speed = 0;
  double _change = 0;
  bool _sampled = false;
  double _since = 0;
  double _toW = 1;
  double _toH = 1;
  double _toX = 0;
  double _toResponse = 0.444;
  double _toDamping = 0.56;

  void reset() {
    _at = null;
    _sampled = false;
    _speed = 0;
    _change = 0;
    _since = 0;
    width.snap(1);
    height.snap(1);
    drift.snap(0);
    _toW = 1;
    _toH = 1;
    _toX = 0;
  }

  /// `x`: the lens centre in the bar's coordinates (including bar pull/scale);
  /// `w`, `h`: the lens dimensions it is travelling toward.
  bool step(double dt, double x, double w, double h) {
    _since += dt;
    final drawn = x + drift.x * width.x;
    if (_at == null || _since > 0.05 + 1e-9) {
      _sampled = false;
      _at = drawn;
      _speed = 0;
      _change = 0;
      _since = 0;
    } else if (_since >= 0.4 / 120) {
      final next = _at! + 0.3 * (drawn - _at!);
      final weight = _sampled ? 0.3 : 1.0;
      final now = _speed + weight * ((next - _at!) / _since - _speed);
      _change += weight * ((now.abs() - _speed.abs()) / _since - _change);
      _speed = now;
      _at = next;
      _sampled = true;
      _since = 0;
    }
    final omega = 2 * math.pi / _toResponse;
    final safeW = math.max(1.0, w);
    final safeH = math.max(1.0, h);
    final a = width.step(
      _toW,
      omega,
      _toDamping,
      dt,
      threshold: 0.01 / safeW,
      velocityThreshold: 0.2 / safeW,
    );
    final b = height.step(
      _toH,
      omega,
      _toDamping,
      dt,
      threshold: 0.01 / safeH,
      velocityThreshold: 0.2 / safeH,
    );
    final c = drift.step(
      _toX,
      omega,
      _toDamping,
      dt,
      threshold: 0.01,
      velocityThreshold: 0.2,
    );
    final t = ((math.min(w, h) - 37) / 33).clamp(0.0, 1.0).toDouble();
    final room = 10 + 90 * t;
    final low = 0.9 - 0.15 * t;
    final high = 1.1 + 0.05 * t;
    final push = _change.abs() < 0.001 ? 0.0 : _change / (2000 + 500 * t);
    final widest = math.min(high, 1 + room / safeW);
    final thinnest = math.max(low, 1 - room / safeH);
    final sx = _soft(
      1 + push * (widest - 1),
      math.max(low, 1 - room / safeW),
      widest,
    );
    final sy = _soft(
      1 + push * (thinnest - 1),
      thinnest,
      math.min(high, 1 + room / safeH),
    );
    _toW = sx;
    _toH = sy;
    _toX = (((1 - sx) * w) / 2) * (_speed < -0.001 ? -1 : 1);
    _toResponse = 0.444 + 0.056 * t;
    _toDamping = 0.56 + 0.34 * t;
    return a ||
        b ||
        c ||
        (sx - width.x).abs() > 1e-4 ||
        (sy - height.x).abs() > 1e-4;
  }
}

final class _TabBarWeight {
  const _TabBarWeight({
    required this.scale,
    required this.threshold,
    required this.holdOmega,
    required this.holdZeta,
    required this.releaseOmega,
    required this.releaseZeta,
  });
  final double scale, threshold, holdOmega, holdZeta, releaseOmega, releaseZeta;
}

_TabBarWeight _weigh(double w, double h) {
  final long = math.max(w, h);
  final small = long < 120;
  final t = small
      ? 0.0
      : ((math.min(w, h) - 44) / 116).clamp(0.0, 1.0).toDouble();
  final s = small ? 0.0 : ((long - 44) / 116).clamp(0.0, 1.0).toDouble();
  return _TabBarWeight(
    scale: long > 0 ? 1 + (16 - 12 * t) / long : 1,
    threshold: small ? 2000 : 6000 + 18000 * t,
    holdOmega: 2 * math.pi / (0.262 + 0.052 * s),
    holdZeta: 0.625,
    releaseOmega: 2 * math.pi / (0.4 - 0.04 * s),
    releaseZeta: 0.375 + 0.225 * s,
  );
}

/// The bar uses the source-calibrated shared hybrid face.
DropletMaterial tabBarSurfaceMaterial(Brightness brightness) =>
    DropletMaterial.hybridFor(brightness);

const _floatingShadowDark = [
  BoxShadow(color: Color(0x2E000000), offset: Offset(0, 8), blurRadius: 40.8),
];

const _floatingShadowLight = [
  BoxShadow(color: Color(0x1F000000), offset: Offset(0, 8), blurRadius: 40.8),
];

const _panelShadow = [
  BoxShadow(color: Color(0x08000000), offset: Offset(0, 7.4), blurRadius: 10.0),
];

/// Upstream FROSTED.shadow: floating (a tab bar) is y 8, sigma 24,
/// alpha 0.12 light / 0.18 dark. The vertical track is ~104 x 184, so
/// panel = clamp((104 - 64) / 96) = 0.417 gives y 7.4, sigma 6.3, alpha
/// 0.032. BoxShadow.blurRadius = (sigma - 0.5) / 0.57735.
List<BoxShadow> tabBarShadow(Brightness brightness, {required bool floating}) {
  if (floating) {
    return brightness == Brightness.dark
        ? _floatingShadowDark
        : _floatingShadowLight;
  }
  return _panelShadow;
}

/// Source host inset ring. Face shine and hairline come from the material.
TabBarRim tabBarRim(Brightness brightness) => TabBarRim(
  hairline: brightness == Brightness.dark
      ? const Color(0x26FFFFFF)
      : const Color(0x1A000000),
);

DropletMaterial _lensMaterial(TabBarLensKind lens, Brightness brightness) =>
    lens == TabBarLensKind.liquid
    ? DropletMaterial.clear
    : DropletMaterial.frostedFor(brightness);

/// Shared pointer, hold/drag, keyboard and lens geometry state for the
/// horizontal and vertical pinned tab-track demos.
abstract class TabDemoTrackState<W extends StatefulWidget> extends State<W> {
  static const double _pad = 4;
  static const double _gap = 4;

  late int _selectedIndex;
  late List<FocusNode> _focusNodes;
  // Drives only DropletTabsOpticalLens during pointer hold/drag/apart/settle
  // so the track surface, focus scopes and static labels never rebuild.
  final _lensRevision = ValueNotifier<int>(0);

  int? _pointer;
  int? _pressIndex;
  double _down = 0, _move = 0;
  double? _lens;
  bool _active = false, _apart = false, _dragging = false, _moved = false;
  bool _reduced = false, _snapNext = false, _suppressTap = false;
  bool _settleNext = false;
  Timer? _holdTimer;
  Timer? _graceTimer;

  double get trackPad => _pad;
  double get trackGap => _gap;
  int get selectedIndex => _selectedIndex;
  List<FocusNode> get focusNodes => _focusNodes;
  bool get pressed => _active && _pointer != null;
  bool get dragging => _dragging && _active;
  bool get apart => _apart;
  bool get settle => _settleNext;
  bool get snapNext => _snapNext;

  Axis get trackAxis;
  double get trackWidth;
  double get trackHeight;
  bool get rtl => false;
  int get tabCount;
  int selectedIndexInWidget();
  String valueAt(int index);
  String focusDebugLabel(int index);
  void notifyChanged(int index);
  double startOf(int index);
  double itemMainExtent(int index);
  double itemCrossExtent(int index);
  double get crossAxisCenter;
  void onWidgetUpdated(W oldWidget) {}

  @override
  void initState() {
    super.initState();
    final selected = selectedIndexInWidget();
    _selectedIndex = selected < 0 ? 0 : selected;
    _focusNodes = [
      for (var i = 0; i < tabCount; i++)
        FocusNode(
          debugLabel: focusDebugLabel(i),
          skipTraversal: i != _selectedIndex,
        ),
    ];
  }

  @override
  void didUpdateWidget(covariant W oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = selectedIndexInWidget();
    if (next >= 0 && next != _selectedIndex) {
      // An owner-driven change (not one of our taps or keys, which already
      // updated the local index) takes upstream GlassLens' sync(true) path:
      // the lens travels there instead of jumping.
      _selectedIndex = next;
      _cancelGrace();
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lens = null;
    }
    onWidgetUpdated(oldWidget);
    _syncTabStops();
  }

  void rebuildFocusNodes() {
    for (final node in _focusNodes) {
      node.dispose();
    }
    _focusNodes = [
      for (var i = 0; i < tabCount; i++)
        FocusNode(
          debugLabel: focusDebugLabel(i),
          skipTraversal: i != _selectedIndex,
        ),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.maybeOf(context);
    final reduced =
        !DropletTheme.of(context).motion.enabled ||
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    if (reduced && !_reduced) {
      _holdTimer?.cancel();
      _holdTimer = null;
      _cancelGrace();
      _pointer = null;
      _pressIndex = null;
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lens = null;
    }
    _reduced = reduced;
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _graceTimer?.cancel();
    _lensRevision.dispose();
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _notifyLens() {
    if (mounted) _lensRevision.value++;
  }

  void _afterFrame(VoidCallback callback) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        callback();
        _notifyLens();
      }
    });
  }

  void _syncTabStops() {
    for (var i = 0; i < _focusNodes.length; i++) {
      _focusNodes[i].skipTraversal = i != _selectedIndex;
    }
  }

  double _minCenter() => centerOf(rtl ? tabCount - 1 : 0);
  double _maxCenter() => centerOf(rtl ? 0 : tabCount - 1);
  double centerOf(int index) => startOf(index) + itemMainExtent(index) / 2;

  int _indexAtMain(double position) {
    for (var i = 0; i < tabCount; i++) {
      final start = startOf(i);
      if (position >= start && position <= start + itemMainExtent(i)) {
        return i;
      }
    }
    return -1;
  }

  int _nearestIndex(double position) {
    var best = 0;
    var distance = double.infinity;
    for (var i = 0; i < tabCount; i++) {
      final d = (centerOf(i) - position).abs();
      if (d < distance) {
        distance = d;
        best = i;
      }
    }
    return best;
  }

  Rect _axisRect(int index) {
    final mainStart = startOf(index);
    final mainExtent = itemMainExtent(index);
    final crossExtent = itemCrossExtent(index);
    return trackAxis == Axis.vertical
        ? Rect.fromLTWH(_pad, mainStart, crossExtent, mainExtent)
        : Rect.fromLTWH(mainStart, _pad, mainExtent, crossExtent);
  }

  Rect get restRect {
    final index = _selectedIndex.clamp(0, tabCount - 1);
    return _axisRect(index);
  }

  Rect get lensRect {
    if (_active && _lens != null && tabCount > 0) {
      final main = _lens!.clamp(_minCenter(), _maxCenter()).toDouble();
      final idx = _nearestIndex(main);
      final mainExtent = itemMainExtent(idx);
      final crossExtent = itemCrossExtent(idx);
      return trackAxis == Axis.vertical
          ? Rect.fromCenter(
              center: Offset(crossAxisCenter, main),
              width: crossExtent,
              height: mainExtent,
            )
          : Rect.fromCenter(
              center: Offset(main, crossAxisCenter),
              width: mainExtent,
              height: crossExtent,
            );
    }
    return restRect;
  }

  bool lensSnaps(BuildContext context) =>
      _reduced ||
      !DropletTheme.of(context).motion.enabled ||
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
      (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  void _cancelGrace() {
    _graceTimer?.cancel();
    _graceTimer = null;
  }

  void _applyActionSelection(int index) {
    if (index == _selectedIndex) {
      // A click on the held option during the 80 ms grace confirms it; the
      // apart glass settles into the controlled selection.
      if (_apart) {
        _cancelGrace();
        _active = false;
        _apart = false;
        _dragging = false;
        _moved = false;
        _settleNext = false;
        _lens = null;
        _notifyLens();
      }
      return;
    }
    _cancelHold();
    _cancelGrace();
    setState(() {
      _selectedIndex = index;
      // A quick click sends the lens travelling as upstream GlassLens does:
      // DropletAnimatedLens opens on travel (> 6% of the target) and closes on
      // arrival, driven by the same slide spring (omega 14, zeta 0.75).
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lens = null;
      _pointer = null;
      _pressIndex = null;
    });
    _syncTabStops();
    notifyChanged(index);
  }

  void handleTap(int index) {
    if (_suppressTap) return;
    _applyActionSelection(index);
  }

  void _selectByKeyboard(int index) {
    if (index == _selectedIndex) return;
    _cancelHold();
    _cancelGrace();
    setState(() {
      _selectedIndex = index;
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lens = null;
      _snapNext = true;
    });
    _syncTabStops();
    notifyChanged(index);
    _afterFrame(() => _snapNext = false);
  }

  double _mainPosition(Offset position) =>
      trackAxis == Axis.vertical ? position.dy : position.dx;

  void _onDown(PointerDownEvent event) {
    if (event.buttons & kPrimaryButton == 0 || _reduced) return;
    _cancelGrace();
    _settleNext = false;
    if (_pointer != null) return;
    _suppressTap = false;
    final position = _mainPosition(event.localPosition);
    final index = _indexAtMain(position);
    if (index < 0) return;
    _pointer = event.pointer;
    _pressIndex = index;
    _down = position;
    _move = position;
    _moved = false;
    _dragging = false;
    _apart = false;
    _lens = null;
    _cancelHold();
    if (index == _selectedIndex || _active) {
      _active = true;
      _notifyLens();
    } else {
      _holdTimer = Timer(const Duration(milliseconds: 100), () {
        _holdTimer = null;
        if (!mounted ||
            _pointer == null ||
            _pressIndex == null ||
            _moved ||
            _pressIndex == _selectedIndex) {
          return;
        }
        _active = true;
        _apart = true;
        _dragging = false;
        _lens = _down.clamp(_minCenter(), _maxCenter()).toDouble();
        _notifyLens();
      });
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final position = _mainPosition(event.localPosition);
    _move = position;
    if (!_moved && (position - _down).abs() < 4) return;
    if (!_moved) {
      _moved = true;
      _holdTimer?.cancel();
      _holdTimer = null;
      if (!_active) {
        _active = true;
        _apart = _pressIndex != _selectedIndex;
      }
      _dragging = true;
      _lens = position;
      _notifyLens();
    } else if (_active) {
      _dragging = true;
      _lens = position;
      _notifyLens();
    }
  }

  void _onUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    final cancelled = event is PointerCancelEvent;
    final old = _selectedIndex;
    final wasActive = _active;
    final wasApart = _apart;
    final wasMoved = _moved;
    final wasDragging = _dragging;
    final lens = _lens;
    _pointer = null;
    _pressIndex = null;
    _cancelHold();

    if (cancelled) {
      // Pointer-cancel chooses nothing; the apart glass shrinks back into
      // the press point on the press spring (GlassLens leave()).
      _cancelGrace();
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lens = null;
      _notifyLens();
      return;
    }
    if (!wasActive) {
      // A quick click on another option: the native action selects it and the
      // travelling lens opens on the way (upstream quick-click path).
      _moved = false;
      _dragging = false;
      _apart = false;
      _settleNext = false;
      _lens = null;
      return;
    }

    if (wasApart && !wasMoved) {
      // Let go where it appeared: the click that follows chooses the option.
      // pressed drops now (pointer released), while apart holds the glass up;
      // if no click arrives inside GRACE (80 ms), it fades back out.
      _cancelGrace();
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _notifyLens();
      _graceTimer = Timer(const Duration(milliseconds: 80), () {
        _graceTimer = null;
        if (!mounted || _pointer != null || !_apart) return;
        _active = false;
        _apart = false;
        _dragging = false;
        _moved = false;
        _settleNext = false;
        _lens = null;
        _notifyLens();
      });
      return;
    }
    final int? chosen = (wasMoved && wasDragging)
        ? _nearestIndex(lens ?? _move)
        : null;
    final settleBack = wasMoved && wasDragging && wasApart && chosen == old;
    _cancelGrace();
    _suppressTap = true;
    scheduleMicrotask(() => _suppressTap = false);

    if (chosen != null && chosen != old) {
      setState(() {
        _selectedIndex = chosen;
        _active = false;
        _apart = false;
        _dragging = false;
        _moved = false;
        _settleNext = false;
        _lens = null;
      });
      _syncTabStops();
      notifyChanged(chosen);
    } else {
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = settleBack;
      _lens = null;
      _notifyLens();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    int? next;
    if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = tabCount - 1;
    } else if (trackAxis == Axis.vertical) {
      if (key == LogicalKeyboardKey.arrowUp) next = _selectedIndex - 1;
      if (key == LogicalKeyboardKey.arrowDown) next = _selectedIndex + 1;
    } else {
      final forward = rtl ? -1 : 1;
      if (key == LogicalKeyboardKey.arrowLeft) next = _selectedIndex - forward;
      if (key == LogicalKeyboardKey.arrowRight) {
        next = _selectedIndex + forward;
      }
    }
    if (next == null) return KeyEventResult.ignored;
    next = next.clamp(0, tabCount - 1);
    if (next != _selectedIndex) {
      _selectByKeyboard(next);
      _focusNodes[next].requestFocus();
    }
    return KeyEventResult.handled;
  }

  Widget buildTrack({
    required BuildContext context,
    required String semanticLabel,
    required ShapeBorder shape,
    required List<BoxShadow> shadows,
    required double trackRadius,
    required Widget items,
  }) {
    final brightness = DropletTheme.brightnessOf(context);
    final dark = brightness == Brightness.dark;
    final reduced = lensSnaps(context);
    final width = trackWidth;
    final height = trackHeight;
    final track = SizedBox(
      width: width,
      height: height,
      child: AnimatedBuilder(
        animation: _lensRevision,
        builder: (context, items) => DropletTabsOpticalLens(
          target: lensRect,
          selectedTarget: restRect,
          axis: trackAxis,
          trackColor: dark ? const Color(0xFF25272B) : const Color(0xFFF3F3F5),
          surfaceColor: tabBarStageColor(brightness),
          material: DropletMaterial.clear,
          restingColor: dark ? _pillDark : _pillLight,
          pressed: pressed,
          dragging: dragging,
          apart: _apart,
          settle: _settleNext,
          snap: reduced || _snapNext,
          paintTrack: false,
          trackInset: EdgeInsets.zero,
          trackRadius: trackRadius,
          child: items!,
        ),
        child: SizedBox(
          width: width,
          height: height,
          child: Padding(padding: const EdgeInsets.all(_pad), child: items),
        ),
      ),
    );
    final surface = TabBarGlassSurface(
      material: tabBarSurfaceMaterial(brightness),
      shape: shape,
      shadows: shadows,
      rim: tabBarRim(brightness),
      child: track,
    );
    final draggable = trackAxis == Axis.vertical
        ? GestureDetector(
            behavior: HitTestBehavior.translucent,
            onVerticalDragStart: (_) {},
            onVerticalDragUpdate: (_) {},
            onVerticalDragEnd: (_) {},
            child: surface,
          )
        : GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) {},
            onHorizontalDragUpdate: (_) {},
            onHorizontalDragEnd: (_) {},
            child: surface,
          );
    return SizedBox(
      width: width,
      height: height,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: semanticLabel,
        child: FocusTraversalGroup(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onKey,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: draggable,
            ),
          ),
        ),
      ),
    );
  }
}

/// A floating glass tab bar matching the pinned GlassTabBar: icon over a
/// short label, a translucent resting pill that lifts into an optical lens,
/// and a bar that follows a pull past either end before springing back.
class DropletFloatingTabBar extends StatefulWidget {
  const DropletFloatingTabBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
    this.lens = TabBarLensKind.frosted,
  }) : assert(items.length > 0);

  final List<DropletFloatingTabBarItem> items;
  final String selected;
  final ValueChanged<String> onChanged;
  final String semanticLabel;
  final TabBarLensKind lens;

  @override
  State<DropletFloatingTabBar> createState() => _DropletFloatingTabBarState();
}

class _DropletFloatingTabBarState extends State<DropletFloatingTabBar>
    with SingleTickerProviderStateMixin {
  static const double _barHeight = 62;
  static const double _rowIn = 8;
  static const double _pillOver = 4;
  static const double _maxBarWidth = 360;
  static const double _lift = 16;
  // Upstream glass-tab-bar-motion.ts TAB_BAR.magnify = 0.16: magnified about
  // the lifted lens centre inside the front accent label layer.
  static const double _magnify = 0.16;
  // Upstream glass-tab-bar.tsx COVERS = 0.25: once the lifted lens covers the
  // resting pill, the selected tab switches from accent ink to base ink.
  static const double _coversThreshold = 0.25;

  late List<FocusNode> _focusNodes;
  late int _selectedIndex;
  final _tabsCaptureKey = GlobalKey();
  final _frame = ValueNotifier<int>(0);
  final _lensFrame = ValueNotifier<int>(0);
  final _covers = ValueNotifier<bool>(false);
  ui.Image? _accentLabelsImage;
  _AccentLabelKey? _accentLabelsKey;
  _AccentLabelKey? _requestedAccentKey;
  _AccentLabelKey? _failedAccentKey;
  bool _capturingAccent = false;
  bool _captureAccentScheduled = false;
  int _accentCaptureCount = 0;
  int _accentCaptureAttempts = 0;
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  bool _tickerRunning = false;

  final _grow = _Spring(1);
  final _pullX = _Spring(0);
  final _pullY = _Spring(0);
  final _strain = _Spring(0);
  final _lensX = _Spring(0);
  final _lensW = _Spring(0);
  final _lensLift = _Spring(0);
  final _lensClear = _Spring(0);
  final _flex = _TabBarFlex();
  bool _barMoving = false;
  bool _lensMoving = false;
  bool _flexBending = false;
  bool _lensInitialized = false;
  double _targetGrow = 1, _targetX = 0, _targetY = 0, _targetStrain = 0;

  // Read-only snapshots for deterministic motion/rect regression tests.
  @visibleForTesting
  double get debugLensX => _lensX.x;
  @visibleForTesting
  double get debugLensW => _lensW.x;
  @visibleForTesting
  double get debugLift => _lensLift.x;
  @visibleForTesting
  double get debugClear => _lensClear.x;
  @visibleForTesting
  double get debugFlexWidth => _flex.width.x;
  @visibleForTesting
  double get debugFlexHeight => _flex.height.x;
  @visibleForTesting
  double get debugFlexDrift => _flex.drift.x;
  @visibleForTesting
  bool get debugArriving => _arriving;
  @visibleForTesting
  bool get debugLowering => _lowering;
  @visibleForTesting
  int get debugBarFrameCount => _frame.value;
  @visibleForTesting
  int get debugLensFrameCount => _lensFrame.value;
  @visibleForTesting
  bool get debugCovers => _covers.value;
  @visibleForTesting
  int get debugAccentCaptureCount => _accentCaptureCount;
  @visibleForTesting
  int get debugAccentCaptureAttempts => _accentCaptureAttempts;
  @visibleForTesting
  bool get debugHasAccentSnapshot => _accentLabelsImage != null;
  @visibleForTesting
  Future<ui.Image> Function(RenderRepaintBoundary boundary, double ratio)?
  debugCaptureAccentImage;

  double _barWidth = _maxBarWidth;
  double _column = (_maxBarWidth - 2 * _rowIn) / 4;
  bool _reduced = false;

  int? _pointer;
  bool _held = false, _dragging = false, _holdMoved = false;
  int? _pressedIndex, _overIndex;
  double _downX = 0, _downY = 0, _moveX = 0;

  bool _raised = false;
  bool _arriving = false;
  bool _lowering = false;
  double _raisedFor = 0;
  bool _snapNext = false;
  bool _suppressTap = false;

  double get _pillWidth => _column + 2 * _pillOver;

  double _slotCenter(int index) => _rowIn + _column * (index + 0.5);

  @override
  void initState() {
    super.initState();
    _selectedIndex = math.max(
      0,
      widget.items.indexWhere((item) => item.value == widget.selected),
    );
    _focusNodes = [
      for (var i = 0; i < widget.items.length; i++)
        FocusNode(
          debugLabel: 'Tab ${widget.items[i].label}',
          skipTraversal: i != _selectedIndex,
        ),
    ];
    _ticker = createTicker(_tick);
  }

  void _setCovers(bool value) {
    if (_covers.value != value) _covers.value = value;
  }

  void _snapLens() {
    _lensX.snap(_slotCenter(_selectedIndex));
    _lensW.snap(_pillWidth);
    _lensLift.snap(0);
    _lensClear.snap(0);
    _setCovers(false);
    _flex.reset();
    _lensMoving = false;
    _flexBending = false;
    _lensInitialized = true;
  }

  @override
  void didUpdateWidget(DropletFloatingTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIndex = widget.items.indexWhere(
      (item) => item.value == widget.selected,
    );
    if (nextIndex >= 0) {
      if (nextIndex != _selectedIndex) {
        _selectedIndex = nextIndex;
        _raised = false;
        _arriving = false;
        _lowering = false;
        _raisedFor = 0;
        _snapNext = true;
        _snapLens();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _snapNext) setState(() => _snapNext = false);
        });
      }
    }
    if (oldWidget.items.length != widget.items.length) {
      for (final node in _focusNodes) {
        node.dispose();
      }
      _focusNodes = [
        for (var i = 0; i < widget.items.length; i++)
          FocusNode(
            debugLabel: 'Tab ${widget.items[i].label}',
            skipTraversal: i != _selectedIndex,
          ),
      ];
    }
    _syncTabStops();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.maybeOf(context);
    final reduced =
        !DropletTheme.of(context).motion.enabled ||
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false) ||
        !TickerMode.valuesOf(context).enabled;
    if (reduced && !_reduced) {
      _pointer = null;
      _held = false;
      _dragging = false;
      _holdMoved = false;
      _pressedIndex = null;
      _overIndex = null;
      _raised = false;
      _arriving = false;
      _lowering = false;
      _raisedFor = 0;
      _barMoving = false;
      _grow.snap(1);
      _pullX.snap(0);
      _pullY.snap(0);
      _strain.snap(0);
      _snapLens();
      _targetGrow = 1;
      _targetX = 0;
      _targetY = 0;
      _targetStrain = 0;
      if (_tickerRunning) {
        _ticker.stop();
        _tickerRunning = false;
      }
    }
    _reduced = reduced;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _lensFrame.dispose();
    _covers.dispose();
    _accentLabelsImage?.dispose();
    _accentLabelsImage = null;
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  Rect _currentExternalRect() {
    final restHeight = _barHeight - 2 * _pillOver;
    return Rect.fromCenter(
      center: Offset(_lensX.x + _flex.drift.x * _flex.width.x, _barHeight / 2),
      width: math.max(0.01, (_lensW.x + _lift * _lensLift.x) * _flex.width.x),
      height: math.max(
        0.01,
        (restHeight + _lift * _lensLift.x) * _flex.height.x,
      ),
    );
  }

  void _ensureAccentLabels(_AccentLabelKey key, {bool scheduleFrame = false}) {
    if (_reduced) {
      _requestedAccentKey = null;
      _accentLabelsKey = null;
      _failedAccentKey = null;
      _accentLabelsImage?.dispose();
      _accentLabelsImage = null;
      return;
    }
    if (_accentLabelsKey == key ||
        _failedAccentKey == key ||
        (_capturingAccent && _requestedAccentKey == key)) {
      return;
    }
    if (_requestedAccentKey != key) {
      _failedAccentKey = null;
    }
    _requestedAccentKey = key;
    if (_captureAccentScheduled || _capturingAccent) return;
    _captureAccentScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _captureAccentScheduled = false;
      if (mounted) unawaited(_captureAccentLabels());
    });
    if (scheduleFrame) WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _captureAccentLabels() async {
    final key = _requestedAccentKey;
    if (_capturingAccent ||
        _reduced ||
        key == null ||
        _accentLabelsKey == key) {
      return;
    }
    final object = _tabsCaptureKey.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary ||
        !object.attached ||
        !object.hasSize) {
      return;
    }
    if (object.size.isEmpty || !object.size.isFinite) return;
    _capturingAccent = true;
    _accentCaptureAttempts++;
    ui.Image? raw;
    ui.Image? tinted;
    try {
      final capture = debugCaptureAccentImage;
      raw = await (capture != null
          ? capture(object, key.ratio)
          : object.toImage(pixelRatio: key.ratio));
      if (!mounted || _reduced || _requestedAccentKey != key) return;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImage(
        raw,
        Offset.zero,
        Paint()..colorFilter = ui.ColorFilter.mode(key.accent, BlendMode.srcIn),
      );
      final picture = recorder.endRecording();
      try {
        tinted = await picture.toImage(raw.width, raw.height);
      } finally {
        picture.dispose();
      }
      if (!mounted || _reduced || _requestedAccentKey != key) return;
      final previous = _accentLabelsImage;
      _accentLabelsImage = tinted;
      tinted = null;
      _accentLabelsKey = key;
      _failedAccentKey = null;
      _accentCaptureCount++;
      previous?.dispose();
      _lensFrame.value++;
    } catch (_) {
      // Unsupported runtime capture: keep live base tab row & COVERS ink cut.
      if (mounted && _requestedAccentKey == key) {
        _failedAccentKey = key;
        if (_accentLabelsKey != key && _accentLabelsImage != null) {
          final previous = _accentLabelsImage;
          _accentLabelsImage = null;
          _accentLabelsKey = null;
          previous?.dispose();
          _lensFrame.value++;
        }
      }
    } finally {
      raw?.dispose();
      tinted?.dispose();
      _capturingAccent = false;
      final pendingKey = _requestedAccentKey;
      if (mounted &&
          !_reduced &&
          pendingKey != null &&
          pendingKey != key &&
          pendingKey != _accentLabelsKey &&
          pendingKey != _failedAccentKey) {
        _ensureAccentLabels(pendingKey, scheduleFrame: true);
      }
    }
  }

  void _syncTabStops() {
    for (var i = 0; i < _focusNodes.length; i++) {
      _focusNodes[i].skipTraversal = i != _selectedIndex;
    }
  }

  void _startTicker() {
    if (_tickerRunning || _reduced) return;
    _tickerRunning = true;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  void _setBarTargets(double grow, double x, double y, double strain) {
    if (_reduced) return;
    final changed =
        grow != _targetGrow ||
        x != _targetX ||
        y != _targetY ||
        strain != _targetStrain;
    _targetGrow = grow;
    _targetX = x;
    _targetY = y;
    _targetStrain = strain;
    if (changed || _held) _startTicker();
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _lastTick).inMicroseconds / 1000000).clamp(
      0.0,
      0.05,
    );
    _lastTick = elapsed;
    final weight = _weigh(_barWidth, _barHeight);
    final omega = _held ? weight.holdOmega : weight.releaseOmega;
    final zeta = _held ? weight.holdZeta : weight.releaseZeta;
    final growMoving = _grow.step(
      _targetGrow,
      omega,
      zeta,
      dt,
      threshold: 0.0005,
      velocityThreshold: 0.002,
    );
    final xMoving = _pullX.step(
      _targetX,
      omega,
      zeta,
      dt,
      threshold: 0.02,
      velocityThreshold: 0.2,
    );
    final yMoving = _pullY.step(
      _targetY,
      omega,
      zeta,
      dt,
      threshold: 0.02,
      velocityThreshold: 0.2,
    );
    final strainMoving = _strain.step(
      _targetStrain,
      omega,
      zeta,
      dt,
      threshold: 0.0005,
      velocityThreshold: 0.002,
    );
    final restHeight = _barHeight - 2 * _pillOver;
    // Upstream TAB_BAR.settle / follow / size / rise / fade springs are the
    // single authoritative source driving arrival, lowering, createFlex and
    // the painted rect (glass-tab-bar-motion.ts:285-311).
    final barSx = math.max(0.01, _grow.x + _strain.x);
    final lensGoal = _activeLensCenter();
    final lensOmega = _dragging ? 2 * math.pi / 0.2 : 2 * math.pi / 0.4;
    final lensXMoving = _lensX.step(
      lensGoal,
      lensOmega,
      0.85,
      dt,
      threshold: 0.01,
      velocityThreshold: 0.2,
    );
    final lensWMoving = _lensW.step(
      _pillWidth,
      2 * math.pi / 0.25,
      1.0,
      dt,
      threshold: 0.01,
      velocityThreshold: 0.2,
    );
    final wasRaised = _raised;
    if (_arriving && (_lensX.x - lensGoal).abs() < 8.0) {
      _arriving = false;
      _lowering = true;
    }
    if (_raised) _raisedFor += dt;
    if (_lowering && _raisedFor >= 0.22) {
      _raised = false;
      _lowering = false;
    }
    final liftMoving = _lensLift.step(
      _raised ? 1.0 : 0.0,
      2 * math.pi / 0.25,
      1.0,
      dt,
      threshold: 0.01 / _lift,
      velocityThreshold: 0.2 / _lift,
    );
    final clearMoving = _lensClear.step(
      _raised ? 1.0 : 0.0,
      2 * math.pi / (_raised ? 0.25 : 0.4),
      1.0,
      dt,
      threshold: 0.01 / 2,
      velocityThreshold: 0.2 / 2,
    );
    _setCovers(_lensClear.x >= _coversThreshold);
    final wasFlexBending = _flexBending;
    if (_raised || liftMoving || clearMoving || _flexBending) {
      _flexBending = _flex.step(
        dt,
        _barWidth / 2 + _pullX.x * barSx + (_lensX.x - _barWidth / 2) * barSx,
        _pillWidth + (_raised ? _lift : 0),
        restHeight + (_raised ? _lift : 0),
      );
      if (!_flexBending && !_raised && !liftMoving && !clearMoving) {
        _flex.reset();
      }
    } else {
      _flex.reset();
      _flexBending = false;
    }
    final wasBarMoving = _barMoving;
    _barMoving = growMoving || xMoving || yMoving || strainMoving;
    final wasLensMoving = _lensMoving;
    _lensMoving = lensXMoving || lensWMoving || liftMoving || clearMoving;
    final needsFrames =
        _barMoving ||
        _lensMoving ||
        _flexBending ||
        _arriving ||
        _lowering ||
        _held ||
        _raised;
    if (!needsFrames) {
      _ticker.stop();
      _tickerRunning = false;
    }
    // Notify the bar transform layer only while bar pull/swell/strain springs
    // move; lens/flex ticks notify only the lens layer, including the final
    // snapping tick (wasLensMoving / wasFlexBending / _raised transition).
    if (mounted) {
      if (_barMoving || wasBarMoving) _frame.value++;
      if (_lensMoving ||
          wasLensMoving ||
          _flexBending ||
          wasFlexBending ||
          _raised != wasRaised) {
        _lensFrame.value++;
      }
    }
  }

  double _along(double now, double start, double length, double threshold) {
    final way = now - start;
    final inside =
        now.clamp(0.0, length).toDouble() - start.clamp(0.0, length).toDouble();
    final pull = 32.0;
    final value = math.min(
      pull / math.max(1, length),
      (way.abs() - 0.75 * inside.abs()) / threshold,
    );
    return way.sign * value;
  }

  void _pullTo(Offset local) {
    final weight = _weigh(_barWidth, _barHeight);
    final dx = _along(local.dx, _downX, _barWidth, weight.threshold);
    final dy = _along(local.dy, _downY, _barHeight, weight.threshold);
    _setBarTargets(
      weight.scale,
      dx * _barWidth,
      dy * _barHeight,
      dx.abs() - dy.abs(),
    );
  }

  int _slotAt(double x, int priority) {
    final half = _pillWidth / 2;
    bool inside(int index) {
      final c = _slotCenter(index);
      return x >= c - half && x < c + half;
    }

    if (inside(priority)) return priority;
    for (var i = 0; i < widget.items.length; i++) {
      if (inside(i)) return i;
    }
    return -1;
  }

  int _nearestSlot(double x) {
    var best = 0;
    var distance = double.infinity;
    for (var i = 0; i < widget.items.length; i++) {
      final d = (_slotCenter(i) - x).abs();
      if (d < distance) {
        distance = d;
        best = i;
      }
    }
    return best;
  }

  double _activeLensCenter() {
    if (_held && _pressedIndex != null) {
      final base = _slotCenter(_pressedIndex!);
      if (!_holdMoved) return base;
      final half = _pillWidth / 2;
      return (base + (_moveX - _downX))
          .clamp(half, _barWidth - half)
          .toDouble();
    }
    return _slotCenter(_selectedIndex);
  }

  void _beginReleaseLowering(double goal) {
    if (_reduced) {
      _arriving = false;
      _lowering = false;
      _raised = false;
      _raisedFor = 0;
      _snapLens();
      _lensFrame.value++;
      return;
    }
    // Upstream glass-tab-bar-motion.ts:268-277: stay up until the
    // authoritative _lensX spring is within 8 px of goal and raisedFor >= 0.22.
    _arriving = (_lensX.x - goal).abs() >= 8.0;
    _lowering = !_arriving;
    _startTicker();
  }

  void _selectIndex(int index, {required bool keyboard}) {
    if (index < 0 || index >= widget.items.length) return;
    final old = _selectedIndex;
    if (index == old) return;
    _snapNext = keyboard;
    setState(() {
      _selectedIndex = index;
      _overIndex = index;
      if (keyboard || _reduced) {
        _raised = false;
        _arriving = false;
        _lowering = false;
        _raisedFor = 0;
        _snapLens();
      } else {
        _arriving = false;
        _lowering = false;
        _raised = true;
        _raisedFor = 0;
      }
    });
    _syncTabStops();
    widget.onChanged(widget.items[index].value);
    if (keyboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _snapNext) setState(() => _snapNext = false);
      });
    } else if (!_held && !_reduced) {
      _beginReleaseLowering(_slotCenter(index));
    }
  }

  void _handleTap(int index) {
    if (_suppressTap) return;
    if (index == _selectedIndex) return;
    _selectIndex(index, keyboard: false);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.buttons & kPrimaryButton == 0 || _reduced) return;
    if (_pointer != null) return;
    _suppressTap = false;
    final index = _slotAt(event.localPosition.dx, _selectedIndex);
    if (index < 0) return;
    _pointer = event.pointer;
    _held = true;
    _dragging = false;
    _holdMoved = false;
    _pressedIndex = index;
    _overIndex = index;
    _downX = event.localPosition.dx;
    _downY = event.localPosition.dy;
    _moveX = _downX;
    _arriving = false;
    _lowering = false;
    _raisedFor = 0;
    _raised = true;
    _lensFrame.value++;
    _setBarTargets(_weigh(_barWidth, _barHeight).scale, 0, 0, 0);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final local = event.localPosition;
    _moveX = local.dx;
    if (!_holdMoved && local.dx != _downX) _holdMoved = true;
    final at = _slotAt(local.dx, _selectedIndex);
    _overIndex = at >= 0 ? at : _nearestSlot(local.dx);
    _dragging = _holdMoved;
    // Only the lens wrapper listens to pointer-target changes; the tab row,
    // labels and glass never rebuild while dragging.
    _lensFrame.value++;
    _pullTo(local);
  }

  void _onPointerUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    final cancelled = event is PointerCancelEvent;
    final chosen = _overIndex ?? _selectedIndex;
    final old = _selectedIndex;
    final next = cancelled ? old : chosen;
    _pointer = null;
    _held = false;
    _dragging = false;
    _holdMoved = false;
    _pressedIndex = null;
    _suppressTap = true;
    scheduleMicrotask(() => _suppressTap = false);
    if (next != old) {
      setState(() {
        _selectedIndex = next;
        _overIndex = next;
        _raised = true;
      });
      _syncTabStops();
      widget.onChanged(widget.items[next].value);
    } else {
      _overIndex = next;
      _raised = true;
      _lensFrame.value++;
    }
    _setBarTargets(1, 0, 0, 0);
    _beginReleaseLowering(_slotCenter(next));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final key = event.logicalKey;
    int? next;
    if (key == LogicalKeyboardKey.arrowLeft) {
      next = _selectedIndex + (rtl ? 1 : -1);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      next = _selectedIndex + (rtl ? -1 : 1);
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = widget.items.length - 1;
    }
    if (next == null) return KeyEventResult.ignored;
    next = next.clamp(0, widget.items.length - 1);
    if (next != _selectedIndex) {
      _selectIndex(next, keyboard: true);
      _focusNodes[next].requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final dark = brightness == Brightness.dark;
    final accent = tabBarAccentColor(brightness);
    final baseInk = tabBarInkColor(brightness);
    final content = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? math.min(_maxBarWidth, constraints.maxWidth)
            : _maxBarWidth;
        final widthChanged = width != _barWidth;
        _barWidth = width;
        _column = (width - 2 * _rowIn) / widget.items.length;
        if (!_lensInitialized || (widthChanged && !_held)) {
          _snapLens();
        }
        final ratio =
            (MediaQuery.maybeDevicePixelRatioOf(context) ??
                    View.of(context).devicePixelRatio)
                .clamp(1.0, 2.0);
        final accentKey = _AccentLabelKey(
          width: width,
          brightness: brightness,
          accent: accent,
          direction: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          ratio: ratio,
          itemsSignature: Object.hashAll(
            widget.items.map(
              (item) => Object.hash(item.value, item.label, item.glyph),
            ),
          ),
        );
        _ensureAccentLabels(accentKey);
        return SizedBox(
          width: width,
          height: _barHeight,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerUp,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              // Claim horizontal drags so a dragged tab never fires its tap.
              onHorizontalDragStart: (_) {},
              onHorizontalDragUpdate: (_) {},
              onHorizontalDragEnd: (_) {},
              child: AnimatedBuilder(
                animation: _frame,
                builder: (context, child) {
                  final sx = math.max(0.01, _grow.x + _strain.x);
                  final sy = math.max(0.01, _grow.x - _strain.x);
                  return Transform.translate(
                    offset: Offset(_pullX.x * sx, _pullY.x * sy),
                    child: Transform.scale(
                      scaleX: sx,
                      scaleY: sy,
                      alignment: Alignment.center,
                      child: child,
                    ),
                  );
                },
                child: TabBarGlassSurface(
                  material: tabBarSurfaceMaterial(brightness),
                  shape: const StadiumBorder(),
                  shadows: tabBarShadow(brightness, floating: true),
                  rim: tabBarRim(brightness),
                  child: SizedBox(
                    width: width,
                    height: _barHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AnimatedBuilder(
                          animation: _lensFrame,
                          builder: (context, tabs) {
                            final restHeight = _barHeight - 2 * _pillOver;
                            // Single authoritative painted geometry from the bar's
                            // own settle/follow/size/rise/fade + createFlex springs
                            // (glass-tab-bar-motion.ts:304-311). No pressScale >= 1
                            // clamp and no second spring filtering drift.
                            final externalRect = _currentExternalRect();
                            return DropletAnimatedLens<String>(
                              target: Rect.fromCenter(
                                center: Offset(
                                  _activeLensCenter(),
                                  _barHeight / 2,
                                ),
                                width: _pillWidth,
                                height: restHeight,
                              ),
                              externalRect: externalRect,
                              externalOpen: _lensClear.x.clamp(0.0, 1.0),
                              cornerRadius: null,
                              material: _lensMaterial(widget.lens, brightness),
                              restingColor: dark ? _pillDark : _pillLight,
                              pressed: _raised,
                              dragging: _dragging && _held,
                              snap: _reduced || _snapNext,
                              child: tabs!,
                            );
                          },
                          child: RepaintBoundary(
                            key: _tabsCaptureKey,
                            child: SizedBox(
                              width: width,
                              height: _barHeight,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: _pillOver,
                                  horizontal: _rowIn,
                                ),
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      var i = 0;
                                      i < widget.items.length;
                                      i++
                                    )
                                      Expanded(
                                        child: _tab(
                                          i,
                                          widget.items[i],
                                          accent: accent,
                                          baseInk: baseInk,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Upstream glass-tab-bar.tsx selected-colour front
                        // label layer: clipped to the lifted lens capsule and
                        // magnified by 1 + TAB_BAR.magnify * size about the
                        // lens centre, reusing the single cached capture.
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: RepaintBoundary(
                                child: CustomPaint(
                                  painter: _TabBarAccentFrontPainter(
                                    repaint: _lensFrame,
                                    image: () => _accentLabelsImage,
                                    lensRect: _currentExternalRect,
                                    zoom: () =>
                                        1 +
                                        _magnify * _lensLift.x.clamp(0.0, 1.15),
                                    opacity: () => (_reduced || _snapNext)
                                        ? 0.0
                                        : _lensClear.x.clamp(0.0, 1.0),
                                    logicalSize: Size(width, _barHeight),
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
      },
    );

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      child: FocusTraversalGroup(
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: content,
        ),
      ),
    );
  }

  Widget _tab(
    int index,
    DropletFloatingTabBarItem item, {
    required Color accent,
    required Color baseInk,
  }) {
    final selected = index == _selectedIndex;
    Widget contentForInk(Color ink) => Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 28,
          height: 28,
          child: TabBarGlyph(item.glyph, size: 28, color: ink),
        ),
        const SizedBox(height: 1),
        Text(
          item.label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: 10,
            height: 1.2,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
            color: ink,
            decoration: TextDecoration.none,
          ),
        ),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: item.label,
      onTap: () => _handleTap(index),
      excludeSemantics: true,
      child: DropletActionTarget.builder(
        focusNode: _focusNodes[index],
        selected: selected,
        onPressed: () => _handleTap(index),
        builder: (context, states, child) {
          final focused = states.contains(WidgetState.focused);
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: focused ? Border.all(color: _focusRing, width: 2) : null,
            ),
            padding: const EdgeInsets.only(top: 1, left: 2, right: 2),
            alignment: Alignment.center,
            child: child,
          );
        },
        child: selected
            ? ValueListenableBuilder<bool>(
                valueListenable: _covers,
                builder: (context, covered, _) =>
                    contentForInk(covered ? baseInk : accent),
              )
            : contentForInk(baseInk),
      ),
    );
  }
}

@immutable
class _AccentLabelKey {
  const _AccentLabelKey({
    required this.width,
    required this.brightness,
    required this.accent,
    required this.direction,
    required this.textScaler,
    required this.ratio,
    required this.itemsSignature,
  });

  final double width, ratio;
  final Brightness brightness;
  final Color accent;
  final TextDirection direction;
  final TextScaler textScaler;
  final int itemsSignature;

  @override
  bool operator ==(Object other) =>
      other is _AccentLabelKey &&
      width == other.width &&
      brightness == other.brightness &&
      accent == other.accent &&
      direction == other.direction &&
      textScaler == other.textScaler &&
      ratio == other.ratio &&
      itemsSignature == other.itemsSignature;

  @override
  int get hashCode => Object.hash(
    width,
    brightness,
    accent,
    direction,
    textScaler,
    ratio,
    itemsSignature,
  );
}

class _TabBarAccentFrontPainter extends CustomPainter {
  _TabBarAccentFrontPainter({
    required Listenable repaint,
    required this.image,
    required this.lensRect,
    required this.zoom,
    required this.opacity,
    required this.logicalSize,
  }) : _paintedImage = image(),
       _paintedRect = lensRect(),
       _paintedZoom = zoom(),
       _paintedOpacity = opacity(),
       super(repaint: repaint);

  final ui.Image? Function() image;
  final Rect Function() lensRect;
  final double Function() zoom;
  final double Function() opacity;
  final Size logicalSize;

  ui.Image? _paintedImage;
  Rect _paintedRect;
  double _paintedZoom;
  double _paintedOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final alpha = opacity();
    final img = image();
    final rect = lensRect();
    final scale = zoom();
    _paintedOpacity = alpha;
    _paintedImage = img;
    _paintedRect = rect;
    _paintedZoom = scale;
    if (alpha <= 0.002 || img == null || rect.isEmpty || !rect.isFinite) return;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2)),
    );
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.scale(scale);
    canvas.translate(-rect.center.dx, -rect.center.dy);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Offset.zero & logicalSize,
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, alpha)
        ..filterQuality = FilterQuality.low,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TabBarAccentFrontPainter oldDelegate) =>
      logicalSize != oldDelegate.logicalSize ||
      !identical(_paintedImage, oldDelegate._paintedImage) ||
      _paintedRect != oldDelegate._paintedRect ||
      _paintedZoom != oldDelegate._paintedZoom ||
      _paintedOpacity != oldDelegate._paintedOpacity;
}

final Map<TabBarGlyphIcon, _GlyphShape> _glyphShapes = {
  // MusicNote03Icon
  TabBarGlyphIcon.musicNote03: _GlyphShape(
    paths: [
      Path()
        ..moveTo(10, 18.5)
        ..lineTo(10, 7)
        ..cubicTo(10, 6.07655, 10, 5.61483, 10.2635, 5.32794)
        ..cubicTo(10.5269, 5.04106, 11.0175, 4.9992, 11.9986, 4.91549)
        ..cubicTo(16.022, 4.57222, 18.909, 3.26005, 20.3553, 2.40978)
        ..cubicTo(20.6508, 2.236, 20.7986, 2.14912, 20.8993, 2.20672)
        ..cubicTo(21, 2.26432, 21, 2.4315, 21, 2.76587)
        ..lineTo(21, 16),
      Path()
        ..moveTo(10, 10)
        ..cubicTo(15.8667, 10, 19.7778, 7.66667, 21, 7),
    ],
    circles: [_GlyphCircle(6.5, 18.5, 3.5), _GlyphCircle(18, 16, 3)],
  ),
  // UserIcon
  TabBarGlyphIcon.user: _GlyphShape(
    paths: [
      Path()
        ..moveTo(20, 21.0001)
        ..cubicTo(19.713, 17.269, 16.7289, 14.3151, 12.995, 14.0662)
        ..lineTo(12, 13.9999)
        ..cubicTo(11.6446, 14.0096, 11.3134, 14.0225, 11.0008, 14.0378)
        ..cubicTo(7.3, 14.2192, 4.28417, 17.3057, 4, 21.0001),
    ],
    circles: [_GlyphCircle(12, 6.99988, 4)],
  ),
  // Home03Icon
  TabBarGlyphIcon.home03: _GlyphShape(
    paths: [
      Path()
        ..moveTo(3, 11.9896)
        ..lineTo(3, 14.5)
        ..cubicTo(3, 17.7998, 3, 19.4497, 4.02513, 20.4749)
        ..cubicTo(5.05025, 21.5, 6.70017, 21.5, 10, 21.5)
        ..lineTo(14, 21.5)
        ..cubicTo(17.2998, 21.5, 18.9497, 21.5, 19.9749, 20.4749)
        ..cubicTo(21, 19.4497, 21, 17.7998, 21, 14.5)
        ..lineTo(21, 11.9896)
        ..cubicTo(21, 10.3083, 21, 9.46773, 20.6441, 8.74005)
        ..cubicTo(20.2882, 8.01237, 19.6247, 7.49628, 18.2976, 6.46411)
        ..lineTo(16.2976, 4.90855)
        ..cubicTo(14.2331, 3.30285, 13.2009, 2.5, 12, 2.5)
        ..cubicTo(10.7991, 2.5, 9.76689, 3.30285, 7.70242, 4.90855)
        ..lineTo(5.70241, 6.46411)
        ..cubicTo(4.37533, 7.49628, 3.71179, 8.01237, 3.3559, 8.74005)
        ..cubicTo(3, 9.46773, 3, 10.3083, 3, 11.9896)
        ..close(),
      Path()
        ..moveTo(15, 21.5)
        ..lineTo(15, 16.5)
        ..cubicTo(15, 15.0858, 15, 14.3787, 14.5607, 13.9393)
        ..cubicTo(14.1213, 13.5, 13.4142, 13.5, 12, 13.5)
        ..cubicTo(10.5858, 13.5, 9.87868, 13.5, 9.43934, 13.9393)
        ..cubicTo(9, 14.3787, 9, 15.0858, 9, 16.5)
        ..lineTo(9, 21.5),
    ],
    circles: [],
  ),
  // Mail01Icon
  TabBarGlyphIcon.mail01: _GlyphShape(
    paths: [
      Path()
        ..moveTo(2, 6)
        ..lineTo(8.91302, 9.91697)
        ..cubicTo(11.4616, 11.361, 12.5384, 11.361, 15.087, 9.91697)
        ..lineTo(22, 6),
      Path()
        ..moveTo(2.01577, 13.4756)
        ..cubicTo(2.08114, 16.5412, 2.11383, 18.0739, 3.24496, 19.2094)
        ..cubicTo(4.37608, 20.3448, 5.95033, 20.3843, 9.09883, 20.4634)
        ..cubicTo(11.0393, 20.5122, 12.9607, 20.5122, 14.9012, 20.4634)
        ..cubicTo(18.0497, 20.3843, 19.6239, 20.3448, 20.7551, 19.2094)
        ..cubicTo(21.8862, 18.0739, 21.9189, 16.5412, 21.9842, 13.4756)
        ..cubicTo(22.0053, 12.4899, 22.0053, 11.5101, 21.9842, 10.5244)
        ..cubicTo(21.9189, 7.45886, 21.8862, 5.92609, 20.7551, 4.79066)
        ..cubicTo(19.6239, 3.65523, 18.0497, 3.61568, 14.9012, 3.53657)
        ..cubicTo(12.9607, 3.48781, 11.0393, 3.48781, 9.09882, 3.53656)
        ..cubicTo(5.95033, 3.61566, 4.37608, 3.65521, 3.24495, 4.79065)
        ..cubicTo(2.11382, 5.92608, 2.08114, 7.45885, 2.01576, 10.5244)
        ..cubicTo(1.99474, 11.5101, 1.99475, 12.4899, 2.01577, 13.4756)
        ..close(),
    ],
    circles: [],
  ),
  // CropIcon
  TabBarGlyphIcon.crop: _GlyphShape(
    paths: [
      Path()
        ..moveTo(4, 2)
        ..lineTo(4, 4)
        ..moveTo(22, 20)
        ..lineTo(20, 20)
        ..moveTo(16.5, 20)
        ..lineTo(10, 20)
        ..cubicTo(7.17157, 20, 5.75736, 20, 4.87868, 19.1213)
        ..cubicTo(4, 18.2426, 4, 16.8284, 4, 14)
        ..lineTo(4, 7.5),
      Path()
        ..moveTo(20, 22)
        ..lineTo(20, 12)
        ..cubicTo(20, 8.22877, 20, 6.34315, 18.8284, 5.17158)
        ..cubicTo(17.6569, 4, 15.7712, 4, 12, 4)
        ..lineTo(2, 4),
    ],
    circles: [],
  ),
  // Cursor01Icon
  TabBarGlyphIcon.cursor01: _GlyphShape(
    paths: [
      Path()
        ..moveTo(5.10772, 14.3857)
        ..lineTo(5.58594, 7.91256)
        ..cubicTo(5.61875, 7.46854, 5.64642, 7.05187, 5.67232, 6.66186)
        ..cubicTo(5.85017, 3.98379, 5.94481, 2.55876, 7.04807, 2.10979)
        ..cubicTo(8.15132, 1.66082, 9.2022, 2.61969, 11.1771, 4.42168)
        ..cubicTo(11.4647, 4.68413, 11.772, 4.96446, 12.1018, 5.26093)
        ..lineTo(16.9102, 9.58273)
        ..cubicTo(18.2626, 10.7983, 18.9389, 11.4062, 18.9934, 11.9885)
        ..cubicTo(19.0309, 12.3882, 18.9067, 12.7862, 18.6489, 13.0924)
        ..cubicTo(18.2733, 13.5385, 17.3734, 13.6473, 15.5737, 13.8647)
        ..cubicTo(14.8156, 13.9563, 14.4365, 14.0021, 14.2073, 14.2038)
        ..cubicTo(14.0479, 14.344, 13.9376, 14.5321, 13.8925, 14.7404)
        ..cubicTo(13.8277, 15.0399, 13.9707, 15.3964, 14.2567, 16.1095)
        ..lineTo(15.7394, 19.8058)
        ..cubicTo(15.9107, 20.2328, 15.9963, 20.4464, 15.995, 20.6429)
        ..cubicTo(15.9932, 20.9078, 15.8865, 21.1609, 15.6986, 21.3462)
        ..cubicTo(15.5591, 21.4837, 15.3471, 21.57, 14.9232, 21.7425)
        ..cubicTo(14.4993, 21.915, 14.2873, 22.0013, 14.0921, 22)
        ..cubicTo(13.8292, 21.9982, 13.5778, 21.8907, 13.3939, 21.7015)
        ..cubicTo(13.2574, 21.561, 13.1717, 21.3475, 13.0004, 20.9204)
        ..lineTo(11.5177, 17.2241)
        ..cubicTo(11.2317, 16.5111, 11.0887, 16.1545, 10.8355, 15.9844)
        ..cubicTo(10.6595, 15.8662, 10.4503, 15.8081, 10.239, 15.8187)
        ..cubicTo(9.935, 15.834, 9.63074, 16.0663, 9.02224, 16.5308)
        ..cubicTo(7.57763, 17.6337, 6.85532, 18.1851, 6.27746, 18.1269)
        ..cubicTo(5.88085, 18.0871, 5.51701, 17.8877, 5.26831, 17.574)
        ..cubicTo(4.90595, 17.1169, 4.9732, 16.2065, 5.10772, 14.3857)
        ..close(),
    ],
    circles: [],
  ),
  // Layers01Icon
  TabBarGlyphIcon.layers01: _GlyphShape(
    paths: [
      Path()
        ..moveTo(8.64298, 3.14559)
        ..lineTo(6.93816, 3.93362)
        ..cubicTo(4.31272, 5.14719, 3, 5.75397, 3, 6.75)
        ..cubicTo(3, 7.74603, 4.31272, 8.35281, 6.93817, 9.56638)
        ..lineTo(8.64298, 10.3544)
        ..cubicTo(10.2952, 11.1181, 11.1214, 11.5, 12, 11.5)
        ..cubicTo(12.8786, 11.5, 13.7048, 11.1181, 15.357, 10.3544)
        ..lineTo(17.0618, 9.56638)
        ..cubicTo(19.6873, 8.35281, 21, 7.74603, 21, 6.75)
        ..cubicTo(21, 5.75397, 19.6873, 5.14719, 17.0618, 3.93362)
        ..lineTo(15.357, 3.14559)
        ..cubicTo(13.7048, 2.38186, 12.8786, 2, 12, 2)
        ..cubicTo(11.1214, 2, 10.2952, 2.38186, 8.64298, 3.14559)
        ..close(),
      Path()
        ..moveTo(20.788, 11.0972)
        ..cubicTo(20.9293, 11.2959, 21, 11.5031, 21, 11.7309)
        ..cubicTo(21, 12.7127, 19.6873, 13.3109, 17.0618, 14.5072)
        ..lineTo(15.357, 15.284)
        ..cubicTo(13.7048, 16.0368, 12.8786, 16.4133, 12, 16.4133)
        ..cubicTo(11.1214, 16.4133, 10.2952, 16.0368, 8.64298, 15.284)
        ..lineTo(6.93817, 14.5072)
        ..cubicTo(4.31272, 13.3109, 3, 12.7127, 3, 11.7309)
        ..cubicTo(3, 11.5031, 3.07067, 11.2959, 3.212, 11.0972),
      Path()
        ..moveTo(20.3767, 16.2661)
        ..cubicTo(20.7922, 16.5971, 21, 16.927, 21, 17.3176)
        ..cubicTo(21, 18.2995, 19.6873, 18.8976, 17.0618, 20.0939)
        ..lineTo(15.357, 20.8707)
        ..cubicTo(13.7048, 21.6236, 12.8786, 22, 12, 22)
        ..cubicTo(11.1214, 22, 10.2952, 21.6236, 8.64298, 20.8707)
        ..lineTo(6.93817, 20.0939)
        ..cubicTo(4.31272, 18.8976, 3, 18.2995, 3, 17.3176)
        ..cubicTo(3, 16.927, 3.20778, 16.5971, 3.62334, 16.2661),
    ],
    circles: [],
  ),
  // TextIcon
  TabBarGlyphIcon.text: _GlyphShape(
    paths: [
      Path()
        ..moveTo(15, 21.001)
        ..lineTo(9, 21.001),
      Path()
        ..moveTo(12, 3.00001)
        ..lineTo(12, 21.0008)
        ..moveTo(12, 3.00001)
        ..cubicTo(13.3874, 3.00001, 15.1695, 3.03055, 16.5884, 3.17649)
        ..cubicTo(17.1885, 3.2382, 17.4886, 3.26906, 17.7541, 3.37791)
        ..cubicTo(18.3066, 3.60429, 18.7518, 4.10063, 18.9194, 4.67681)
        ..cubicTo(19, 4.95382, 19, 5.26992, 19, 5.90215)
        ..moveTo(12, 3.00001)
        ..cubicTo(10.6126, 3.00001, 8.83047, 3.03055, 7.41161, 3.17649)
        ..cubicTo(6.8115, 3.2382, 6.51144, 3.26906, 6.24586, 3.37791)
        ..cubicTo(5.69344, 3.60429, 5.24816, 4.10063, 5.08057, 4.67681)
        ..cubicTo(5, 4.95382, 5, 5.26992, 5, 5.90215),
    ],
    circles: [],
  ),
};
