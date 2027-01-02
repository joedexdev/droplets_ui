import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, KeyRepeatEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

/// The seven watermelon backdrops from the pinned glass-carousel demos.
class CarouselDemoBackdrop {
  const CarouselDemoBackdrop({
    required this.wall,
    required this.table,
    required this.plate,
  });

  final Color wall;
  final Color table;
  final Color plate;
}

const List<CarouselDemoBackdrop> carouselDemoBackdrops = [
  CarouselDemoBackdrop(
    wall: Color(0xFFF6EDDC),
    table: Color(0xFFEADCC2),
    plate: Color(0xFFFBF7EC),
  ),
  CarouselDemoBackdrop(
    wall: Color(0xFFB5302F),
    table: Color(0xFF9E2828),
    plate: Color(0xFFCC4A45),
  ),
  CarouselDemoBackdrop(
    wall: Color(0xFFCFE5EE),
    table: Color(0xFFB9D5E1),
    plate: Color(0xFFE8F3F7),
  ),
  CarouselDemoBackdrop(
    wall: Color(0xFF26262A),
    table: Color(0xFF1B1B1D),
    plate: Color(0xFF3A3A3F),
  ),
  CarouselDemoBackdrop(
    wall: Color(0xFFF4D58D),
    table: Color(0xFFE8C26E),
    plate: Color(0xFFFAE6B4),
  ),
  CarouselDemoBackdrop(
    wall: Color(0xFF0F3D26),
    table: Color(0xFF0B301E),
    plate: Color(0xFF1B5236),
  ),
  CarouselDemoBackdrop(
    wall: Color(0xFFF7CFCB),
    table: Color(0xFFEFBAB5),
    plate: Color(0xFFFBE3E0),
  ),
];

const double carouselDemoSlideGap = 16;
const double carouselDemoSlideRadius = 20;

const String _title = 'Watermelon';
const String _subtitle = 'Not just a fruit';

bool _isDark(BuildContext context) =>
    DropletTheme.brightnessOf(context) == Brightness.dark;

/// neutral-900 in light, white in dark.
Color carouselDemoInk(BuildContext context) =>
    _isDark(context) ? const Color(0xFFFFFFFF) : const Color(0xFF171717);

/// Clear glass in light, the kit's white/10 glass tone in dark.
DropletMaterial carouselDemoGlass(BuildContext context) => _isDark(context)
    ? const DropletMaterial(tint: Color(0x1AFFFFFF))
    : DropletMaterial.clear;

TextStyle carouselDemoTitleStyle(BuildContext context) => TextStyle(
  fontFamily: 'Geist',
  fontSize: 13,
  height: 1.1,
  fontWeight: FontWeight.w500,
  letterSpacing: 0,
  color: _isDark(context) ? const Color(0xFFFFFFFF) : const Color(0xFF171717),
);

TextStyle carouselDemoSubtitleStyle(BuildContext context) => TextStyle(
  fontFamily: 'Geist',
  fontSize: 12,
  height: 1.4,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  color: _isDark(context) ? const Color(0xFFA3A3A3) : const Color(0xFF737373),
);

/// Measured height of the title, one-pixel row gap and subtitle as laid out
/// by [CarouselDemoCaption].
double measureCarouselDemoCaptionHeight(BuildContext context) {
  final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;
  final scaler = MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling;
  double measure(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return height;
  }

  return measure(_title, carouselDemoTitleStyle(context)) +
      1 +
      measure(_subtitle, carouselDemoSubtitleStyle(context));
}

/// The flat-colour watermelon scene: wall, table, oval plate and the slice
/// with its rind, pith, flesh and eight seeds, drawn with plain boxes.
class CarouselDemoWatermelon extends StatelessWidget {
  const CarouselDemoWatermelon({super.key, required this.backdrop});

  final CarouselDemoBackdrop backdrop;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
        return ColoredBox(color: backdrop.wall);
      }
      final sliceWidth = width * 0.78;
      final sliceHeight = sliceWidth / 2;
      final sliceTop = height - height * 0.24 - sliceHeight;
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.hardEdge,
        children: [
          ColoredBox(color: backdrop.wall),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: height * 0.30,
            child: ColoredBox(color: backdrop.table),
          ),
          Positioned(
            left: width * 0.14,
            width: width * 0.72,
            bottom: height * 0.19,
            height: height * 0.10,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: backdrop.plate,
                shape: const OvalBorder(),
              ),
            ),
          ),
          Positioned(
            left: width * 0.11,
            top: sliceTop,
            width: sliceWidth,
            height: sliceHeight,
            child: const _WatermelonSlice(),
          ),
        ],
      );
    },
  );
}

class _WatermelonSlice extends StatelessWidget {
  const _WatermelonSlice();

  static const _seeds = <(double top, double left)>[
    (0.240, 0.237),
    (0.450, 0.342),
    (0.525, 0.485),
    (0.450, 0.628),
    (0.240, 0.733),
    (0.170, 0.378),
    (0.255, 0.485),
    (0.170, 0.592),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      Widget layer({
        required double left,
        required double right,
        required double bottom,
        required Color color,
      }) => Positioned(
        left: width * left,
        right: width * right,
        top: 0,
        bottom: height * bottom,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(999),
            ),
          ),
        ),
      );

      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          layer(left: 0, right: 0, bottom: 0, color: const Color(0xFF1F6B3F)),
          layer(
            left: .03,
            right: .03,
            bottom: .06,
            color: const Color(0xFF7DB85A),
          ),
          layer(
            left: .055,
            right: .055,
            bottom: .11,
            color: const Color(0xFFF7F3E3),
          ),
          layer(
            left: .08,
            right: .08,
            bottom: .16,
            color: const Color(0xFFE0383E),
          ),
          for (final (top, left) in _seeds)
            Positioned(
              left: width * left,
              top: height * top,
              width: width * 0.03,
              height: height * 0.09,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF1B1B1D),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class CarouselDemoCaption extends StatelessWidget {
  const CarouselDemoCaption({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _title,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: carouselDemoTitleStyle(context),
        ),
        const SizedBox(height: 1),
        Text(
          _subtitle,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: carouselDemoSubtitleStyle(context),
        ),
      ],
    ),
  );
}

/// Horizontal slide: square picture over the caption.
class CarouselDemoBasicSlide extends StatelessWidget {
  const CarouselDemoBasicSlide({super.key, required this.backdrop});

  final CarouselDemoBackdrop backdrop;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(carouselDemoSlideRadius),
        child: AspectRatio(
          aspectRatio: 1,
          child: CarouselDemoWatermelon(backdrop: backdrop),
        ),
      ),
      const SizedBox(height: 12),
      const CarouselDemoCaption(),
    ],
  );
}

/// Vertical slide: the picture takes the room the caption leaves.
class CarouselDemoVerticalSlide extends StatelessWidget {
  const CarouselDemoVerticalSlide({super.key, required this.backdrop});

  final CarouselDemoBackdrop backdrop;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(carouselDemoSlideRadius),
          child: CarouselDemoWatermelon(backdrop: backdrop),
        ),
      ),
      const SizedBox(height: 12),
      const CarouselDemoCaption(),
    ],
  );
}

/// Base widget shared by the horizontal and vertical pinned carousel bodies.
abstract class CarouselDemoBody extends StatefulWidget {
  const CarouselDemoBody({super.key});

  double get viewportFraction;
  Axis get axis;
}

/// Controller, autoplay countdown, lifecycle, keyboard and slide composition
/// shared by the two pinned carousel demos.
abstract class CarouselDemoBodyState<W extends CarouselDemoBody>
    extends State<W>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const int _count = 7;
  // Upstream defaultPage is one-based. Flutter pages start at zero.
  static const int _initialPage = 1;
  static const Duration _interval = Duration(milliseconds: 3000);

  late DropletCarouselController _controller;
  late final AnimationController _progress;
  int _index = _initialPage;
  bool _playing = false;
  bool _hovering = false;
  bool _visible = true;
  final FocusNode _focusNode = FocusNode(debugLabel: 'Carousel');
  bool _reduced = false;
  bool _wasAutoplay = false;

  int get count => _count;
  int get index => _index;
  bool get playing => _playing;
  bool get reduced => _reduced;
  bool get countdown => _playing && !_reduced;
  bool get autoplayActive => _playing && !_hovering && !_reduced && _visible;
  Duration get interval => _interval;
  Animation<double> get progress => _progress;
  DropletCarouselController get controller => _controller;
  FocusNode get focusNode => _focusNode;
  Axis get axis => widget.axis;

  Widget buildSlideContent(int i);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = DropletCarouselController(
      initialPage: _initialPage,
      viewportFraction: widget.viewportFraction,
    );
    _progress = AnimationController(vsync: this, duration: _interval);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (_visible == visible) return;
    _visible = visible;
    _syncAnimation();
  }

  KeyEventResult onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    int? delta;
    if (axis == Axis.vertical) {
      if (key == LogicalKeyboardKey.arrowUp) delta = -1;
      if (key == LogicalKeyboardKey.arrowDown) delta = 1;
    } else {
      if (key == LogicalKeyboardKey.arrowLeft) delta = -1;
      if (key == LogicalKeyboardKey.arrowRight) delta = 1;
    }
    if (delta == null) return KeyEventResult.ignored;
    selectPage((_index + delta + _count) % _count);
    return KeyEventResult.handled;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant W oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewportFraction != widget.viewportFraction) {
      final old = _controller;
      _controller = DropletCarouselController(
        initialPage: _index,
        viewportFraction: widget.viewportFraction,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _syncAnimation() {
    final active = autoplayActive;
    if (active == _wasAutoplay) return;
    _wasAutoplay = active;
    if (active) {
      _progress.forward();
    } else {
      _progress.stop();
    }
  }

  void togglePlay() {
    if (_reduced) return;
    setState(() => _playing = !_playing);
    if (_playing) {
      _progress.stop();
      _progress.value = 0;
    }
    _syncAnimation();
  }

  void setHover(bool hovering) {
    if (_hovering == hovering) return;
    setState(() => _hovering = hovering);
    _syncAnimation();
  }

  void onPageChanged(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    _progress.stop();
    _progress.value = 0;
    if (autoplayActive) _progress.forward(from: 0);
  }

  void selectPage(int target) {
    if (target == _index || target < 0 || target >= _count) return;
    final controller = _controller;
    if (!controller.hasClients) return;
    if (_reduced) {
      controller.jumpToPage(target);
    } else {
      controller.animateToPage(
        target,
        duration: DropletCarouselGlide.duration,
        curve: DropletCarouselGlide.curve,
      );
    }
  }

  double get currentPage {
    final controller = _controller;
    if (controller.hasClients) {
      final page = controller.page;
      if (page != null && page.isFinite) return page;
    }
    return _index.toDouble();
  }

  Widget buildSlide(BuildContext context, int i) {
    final slide = buildSlideContent(i);
    final padding = axis == Axis.vertical
        ? const EdgeInsets.symmetric(vertical: carouselDemoSlideGap / 2)
        : const EdgeInsets.symmetric(horizontal: carouselDemoSlideGap / 2);
    return Padding(
      padding: padding,
      child: AnimatedBuilder(
        animation: _controller,
        child: slide,
        builder: (context, child) {
          final raw = (currentPage - i).abs();
          final delta = math.min(raw, _count - raw).clamp(0.0, 1.0);
          final scale = 1.0 - 0.1 * delta;
          final opacity = 1.0 - 0.5 * delta;
          return Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: delta > 0.001 ? () => selectPage(i) : null,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Controls ────────────────────────────────────────────────────────────────

DropletButtonStyle _discStyle(
  BuildContext context,
  double diameter,
  Color ink,
) {
  final dark = _isDark(context);
  return DropletButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size.square(diameter)),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
    foregroundColor: WidgetStatePropertyAll(ink),
    iconColor: WidgetStatePropertyAll(ink),
    backgroundColor: WidgetStatePropertyAll(
      dark ? const Color(0x1AFFFFFF) : const Color(0x99FFFFFF),
    ),
    side: WidgetStatePropertyAll(
      BorderSide(
        color: dark ? const Color(0x26FFFFFF) : const Color(0x1A000000),
        width: 1,
      ),
    ),
  );
}

/// Tailwind `shadow-sm` exterior shadow for carousel controls. It paints only
/// outside the control's own shape (foreground pass) so it never enters the
/// live DropletSurface backdrop and darkens the glass interior.
class CarouselDemoExteriorShadow extends StatelessWidget {
  const CarouselDemoExteriorShadow({
    super.key,
    required this.child,
    this.circle = false,
    this.radius = 999,
  });

  final Widget child;
  final bool circle;
  final double radius;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _ExteriorShadowPainter(
      color: _isDark(context)
          ? const Color(0x40000000)
          : const Color(0x1A000000),
      circle: circle,
      radius: radius,
    ),
    child: child,
  );
}

/// Paints the source `shadow-sm` exterior for carousel controls using
/// `BlurStyle.outer` on one path: no boolean path operation, no clip, and no
/// overlap with the control interior, so the live glass is never darkened.
@visibleForTesting
void paintCarouselExteriorShadow(
  Canvas canvas,
  Size size, {
  required Color color,
  bool circle = false,
  double radius = 999,
}) {
  if (size.isEmpty) return;
  final bounds = Offset.zero & size;
  final shape = Path();
  if (circle) {
    shape.addOval(bounds);
  } else {
    shape.addRRect(RRect.fromRectAndRadius(bounds, Radius.circular(radius)));
  }
  canvas.drawPath(
    shape,
    Paint()
      ..color = color
      ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 3.4),
  );
}

class _ExteriorShadowPainter extends CustomPainter {
  const _ExteriorShadowPainter({
    required this.color,
    required this.circle,
    required this.radius,
  });

  final Color color;
  final bool circle;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    paintCarouselExteriorShadow(
      canvas,
      size,
      color: color,
      circle: circle,
      radius: radius,
    );
  }

  @override
  bool shouldRepaint(_ExteriorShadowPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.circle != circle ||
      oldDelegate.radius != radius;
}

/// Upstream GlassButton's own fallback rim and shadow (`shadow-sm`, dark
/// shadow deeper), outside the live button so the disc stays legible over the
/// stage without touching the glass interior.
class _GlassDiscShell extends StatelessWidget {
  const _GlassDiscShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      CarouselDemoExteriorShadow(circle: true, child: child);
}

/// Play/pause disc backed by the real [DropletCarouselPlayPause] control.
class CarouselDemoPlayButton extends StatelessWidget {
  const CarouselDemoPlayButton({
    super.key,
    required this.playing,
    required this.onPressed,
    required this.small,
    required this.ink,
  });

  final bool playing;
  final VoidCallback? onPressed;
  final bool small;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final diameter = small ? 32.0 : 48.0;
    final glyph = small ? 14.0 : 18.0;
    return _GlassDiscShell(
      child: DropletCarouselPlayPause(
        playing: playing,
        onPressed: onPressed,
        semanticLabel: playing
            ? 'Pause slide rotation'
            : 'Start slide rotation',
        size: small ? DropletSize.small : DropletSize.medium,
        style: _discStyle(context, diameter, ink),
        child: SizedBox.square(
          dimension: glyph,
          child: CustomPaint(
            painter: _CarouselGlyphPainter(playing: playing, color: ink),
          ),
        ),
      ),
    );
  }
}

/// Previous/next disc backed by the real [DropletCarouselPrevious] /
/// [DropletCarouselNext] controls.
class CarouselDemoStepButton extends StatelessWidget {
  const CarouselDemoStepButton({
    super.key,
    required this.after,
    required this.vertical,
    required this.small,
    required this.ink,
    required this.controller,
    required this.itemCount,
  });

  final bool after;
  final bool vertical;
  final bool small;
  final Color ink;
  final DropletCarouselController controller;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final diameter = small ? 32.0 : 48.0;
    final iconSize = small ? 14.0 : 18.0;
    final child = SizedBox.square(
      dimension: iconSize,
      child: CustomPaint(
        painter: _CarouselChevronPainter(
          vertical: vertical,
          after: after,
          color: ink,
        ),
      ),
    );
    final style = _discStyle(context, diameter, ink);
    final size = small ? DropletSize.small : DropletSize.medium;
    return _GlassDiscShell(
      child: after
          ? DropletCarouselNext(
              controller: controller,
              itemCount: itemCount,
              loop: false,
              size: size,
              style: style,
              child: child,
            )
          : DropletCarouselPrevious(
              controller: controller,
              itemCount: itemCount,
              loop: false,
              size: size,
              style: style,
              child: child,
            ),
    );
  }
}

/// Pill of dots over clear glass. The current dot is a bar that fills along
/// its length while the carousel turns by itself.
class CarouselDemoIndicators extends StatelessWidget {
  const CarouselDemoIndicators({
    super.key,
    required this.vertical,
    required this.small,
    required this.count,
    required this.index,
    required this.progress,
    required this.countdown,
    required this.reducedMotion,
    required this.ink,
    required this.onSelected,
  });

  final bool vertical;
  final bool small;
  final int count;
  final int index;
  final Animation<double> progress;
  final bool countdown;
  final bool reducedMotion;
  final Color ink;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final dot = small ? 6.0 : 8.0;
    final bar = small ? 18.0 : 24.0;
    final cellPadding = small ? 6.0 : 8.0;
    final pillPadding = small ? 8.0 : 12.0;
    final cellLength = small ? 32.0 : 48.0;

    final cells = <Widget>[
      for (var i = 0; i < count; i++)
        _IndicatorCell(
          key: ValueKey<int>(i),
          slideIndex: i,
          selected: i == index,
          vertical: vertical,
          dot: dot,
          bar: bar,
          padding: cellPadding,
          cellLength: cellLength,
          progress: progress,
          countdown: countdown,
          reducedMotion: reducedMotion,
          ink: ink,
          onTap: () => onSelected(i),
        ),
    ];

    final dark = _isDark(context);
    final radius = BorderRadius.circular(999);
    // Rim and sheen sit in front so the live DropletSurface keeps sampling
    // the page; a box-shadow behind this host is avoided because the live
    // backdrop pass reads a transparent shadow layer and darkens the glass.
    final pill = CarouselDemoExteriorShadow(
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [
                    Color(0x1FFFFFFF),
                    Color(0x00000000),
                    Color(0x29FFFFFF),
                  ]
                : const [
                    Color(0x0A000000),
                    Color(0x00FFFFFF),
                    Color(0x40FFFFFF),
                  ],
            stops: const [0, 0.4, 1],
          ),
          border: Border.all(
            color: dark ? const Color(0x26FFFFFF) : const Color(0x1A000000),
            width: 1,
          ),
        ),
        child: DropletSurface(
          shape: const StadiumBorder(),
          material: carouselDemoGlass(context),
          padding: EdgeInsets.symmetric(
            horizontal: vertical ? 0 : pillPadding,
            vertical: vertical ? pillPadding : 0,
          ),
          child: vertical
              ? Column(mainAxisSize: MainAxisSize.min, children: cells)
              : Row(mainAxisSize: MainAxisSize.min, children: cells),
        ),
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Slides',
      child: pill,
    );
  }
}

class _IndicatorCell extends StatelessWidget {
  const _IndicatorCell({
    super.key,
    required this.slideIndex,
    required this.selected,
    required this.vertical,
    required this.dot,
    required this.bar,
    required this.padding,
    required this.cellLength,
    required this.progress,
    required this.countdown,
    required this.reducedMotion,
    required this.ink,
    required this.onTap,
  });

  final int slideIndex;
  final bool selected;
  final bool vertical;
  final double dot;
  final double bar;
  final double padding;
  final double cellLength;
  final Animation<double> progress;
  final bool countdown;
  final bool reducedMotion;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cellWidth = vertical
        ? cellLength
        : padding * 2 + (selected ? bar : dot);
    final cellHeight = vertical
        ? padding * 2 + (selected ? bar : dot)
        : cellLength;
    final barWidth = vertical ? dot : (selected ? bar : dot);
    final barHeight = vertical ? (selected ? bar : dot) : dot;
    final morph = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 400);
    const morphCurve = Cubic(0.645, 0.045, 0.355, 1);
    const focusColor = Color(0xFF3291FF);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: 'Slide ${slideIndex + 1}',
      onTap: onTap,
      excludeSemantics: true,
      child: DropletActionTarget.builder(
        onPressed: onTap,
        child: const SizedBox.shrink(),
        builder: (context, states, _) {
          final hovered =
              states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.pressed);
          final focused = states.contains(WidgetState.focused);
          final track = ink.withValues(alpha: hovered ? 0.60 : 0.35);
          return Container(
            width: cellWidth,
            height: cellHeight,
            alignment: Alignment.center,
            foregroundDecoration: focused
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: focusColor, width: 2),
                  )
                : null,
            child: AnimatedContainer(
              duration: morph,
              curve: morphCurve,
              width: barWidth,
              height: barHeight,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: track,
                borderRadius: BorderRadius.circular(999),
              ),
              child: selected
                  ? AnimatedBuilder(
                      animation: progress,
                      builder: (context, _) {
                        final factor = countdown
                            ? progress.value.clamp(0.0, 1.0)
                            : 1.0;
                        if (vertical) {
                          return Align(
                            alignment: Alignment.topCenter,
                            child: FractionallySizedBox(
                              widthFactor: 1,
                              heightFactor: factor,
                              child: ColoredBox(color: ink),
                            ),
                          );
                        }
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            heightFactor: 1,
                            widthFactor: factor,
                            child: ColoredBox(color: ink),
                          ),
                        );
                      },
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}

// ── Glyphs ──────────────────────────────────────────────────────────────────

class _CarouselGlyphPainter extends CustomPainter {
  const _CarouselGlyphPainter({required this.playing, required this.color});

  final bool playing;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;
    if (playing) {
      for (final path in _pausePaths) {
        canvas.drawPath(path, paint);
      }
    } else {
      canvas.drawPath(_playPath, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CarouselGlyphPainter oldDelegate) =>
      oldDelegate.playing != playing || oldDelegate.color != color;
}

class _CarouselChevronPainter extends CustomPainter {
  const _CarouselChevronPainter({
    required this.vertical,
    required this.after,
    required this.color,
  });

  final bool vertical;
  final bool after;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path();
    if (vertical) {
      if (after) {
        path
          ..moveTo(6, 9)
          ..lineTo(12, 15)
          ..lineTo(18, 9);
      } else {
        path
          ..moveTo(18, 15)
          ..lineTo(12, 9)
          ..lineTo(6, 15);
      }
    } else {
      if (after) {
        path
          ..moveTo(9, 18)
          ..lineTo(15, 12)
          ..lineTo(9, 6);
      } else {
        path
          ..moveTo(15, 18)
          ..lineTo(9, 12)
          ..lineTo(15, 6);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CarouselChevronPainter oldDelegate) =>
      oldDelegate.vertical != vertical ||
      oldDelegate.after != after ||
      oldDelegate.color != color;
}

// Hugeicons' PlayIcon and PauseIcon outline paths (24 box, stroke 1.5).
const String _playD =
    'M18.8906 12.846C18.5371 14.189 16.8667 15.138 13.5257 17.0361'
    'C10.296 18.8709 8.6812 19.7884 7.37983 19.4196'
    'C6.8418 19.2671 6.35159 18.9776 5.95624 18.5787'
    'C5 17.6139 5 15.7426 5 12'
    'C5 8.2574 5 6.3861 5.95624 5.42132'
    'C6.35159 5.02245 6.8418 4.73288 7.37983 4.58042'
    'C8.6812 4.21165 10.296 5.12907 13.5257 6.96393'
    'C16.8667 8.86197 18.5371 9.811 18.8906 11.154'
    'C19.0365 11.7084 19.0365 12.2916 18.8906 12.846Z';

const List<String> _pauseD = [
  'M4 7C4 5.58579 4 4.87868 4.43934 4.43934C4.87868 4 5.58579 4 7 4'
      'C8.41421 4 9.12132 4 9.56066 4.43934C10 4.87868 10 5.58579 10 7V17'
      'C10 18.4142 10 19.1213 9.56066 19.5607C9.12132 20 8.41421 20 7 20'
      'C5.58579 20 4.87868 20 4.43934 19.5607C4 19.1213 4 18.4142 4 17V7Z',
  'M14 7C14 5.58579 14 4.87868 14.4393 4.43934C14.8787 4 15.5858 4 17 4'
      'C18.4142 4 19.1213 4 19.5607 4.43934C20 4.87868 20 5.58579 20 7V17'
      'C20 18.4142 20 19.1213 19.5607 19.5607C19.1213 20 18.4142 20 17 20'
      'C15.5858 20 14.8787 20 14.4393 19.5607C14 19.1213 14 18.4142 14 17V7Z',
];

final Path _playPath = _parseGlyph(_playD);
final List<Path> _pausePaths = [for (final d in _pauseD) _parseGlyph(d)];

final RegExp _glyphToken = RegExp(r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)');

Path _parseGlyph(String source) {
  final tokens = [
    for (final match in _glyphToken.allMatches(source)) match.group(0)!,
  ];
  final path = Path();
  var x = 0.0;
  var y = 0.0;
  var index = 0;
  String? command;
  double next() => double.parse(tokens[index++]);
  while (index < tokens.length) {
    final token = tokens[index];
    if (RegExp(r'^[A-Za-z]$').hasMatch(token)) {
      command = token;
      index++;
      if (command == 'Z' || command == 'z') {
        path.close();
        command = null;
      }
      continue;
    }
    switch (command) {
      case 'M':
        x = next();
        y = next();
        path.moveTo(x, y);
        command = 'L';
      case 'L':
        x = next();
        y = next();
        path.lineTo(x, y);
      case 'H':
        x = next();
        path.lineTo(x, y);
      case 'V':
        y = next();
        path.lineTo(x, y);
      case 'C':
        final x1 = next();
        final y1 = next();
        final x2 = next();
        final y2 = next();
        x = next();
        y = next();
        path.cubicTo(x1, y1, x2, y2, x, y);
      default:
        index++;
    }
  }
  return path;
}
