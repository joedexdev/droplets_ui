import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'carousel_demo_support.dart';

/// Pinned example: glass-carousel-vertical. The same seven watermelon slides
/// stand in a 32 rem column: play over a standing glass pill of dots on the
/// left, previous over next on the right, and neighbours peeking above and
/// below, smaller, dimmer and faded under the glass at the ends.
class CarouselVerticalDemo extends StatelessWidget {
  const CarouselVerticalDemo({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.center,
    heightFactor: 1,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 392.0;
        final width = math.max(1.0, math.min(available, 392.0));
        const height = 512.0;
        final small = width <= 340.0;
        final control = small ? 32.0 : 48.0;
        const controlGap = 16.0;
        final frameWidth = math.max(0.0, width - control * 2 - controlGap * 2);
        final slideHeight = math.max(
          0.0,
          math.min(math.min(height * 0.60, 308.0), width - 52.0),
        );
        final viewportFraction = ((slideHeight + carouselDemoSlideGap) / height)
            .clamp(0.01, 1.0);
        return SizedBox(
          width: width,
          height: height,
          child: _VerticalCarouselBody(
            width: width,
            height: height,
            frameWidth: frameWidth,
            slideHeight: slideHeight,
            viewportFraction: viewportFraction,
            small: small,
          ),
        );
      },
    ),
  );
}

class _VerticalCarouselBody extends StatefulWidget {
  const _VerticalCarouselBody({
    required this.width,
    required this.height,
    required this.frameWidth,
    required this.slideHeight,
    required this.viewportFraction,
    required this.small,
  });

  final double width;
  final double height;
  final double frameWidth;
  final double slideHeight;
  final double viewportFraction;
  final bool small;

  @override
  State<_VerticalCarouselBody> createState() => _VerticalCarouselBodyState();
}

class _VerticalCarouselBodyState extends State<_VerticalCarouselBody>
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
  bool _dependenciesReady = false;
  bool _wasAutoplay = false;

  bool get _autoplayActive => _playing && !_hovering && !_reduced && _visible;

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

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    int? delta;
    if (key == LogicalKeyboardKey.arrowUp) delta = -1;
    if (key == LogicalKeyboardKey.arrowDown) delta = 1;
    if (delta == null) return KeyEventResult.ignored;
    _selectPage((_index + delta + _count) % _count);
    return KeyEventResult.handled;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!_dependenciesReady) {
      _dependenciesReady = true;
      _reduced = reduced;
    } else {
      _reduced = reduced;
    }
    _syncAnimation();
  }

  @override
  void didUpdateWidget(_VerticalCarouselBody oldWidget) {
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
    final active = _autoplayActive;
    if (active == _wasAutoplay) return;
    _wasAutoplay = active;
    if (active) {
      _progress.forward();
    } else {
      _progress.stop();
    }
  }

  void _togglePlay() {
    if (_reduced) return;
    setState(() => _playing = !_playing);
    if (_playing) {
      _progress.stop();
      _progress.value = 0;
    }
    _syncAnimation();
  }

  void _setHover(bool hovering) {
    if (_hovering == hovering) return;
    setState(() => _hovering = hovering);
    _syncAnimation();
  }

  void _onPageChanged(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    _progress.stop();
    _progress.value = 0;
    if (_autoplayActive) _progress.forward(from: 0);
  }

  void _selectPage(int target) {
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

  double get _currentPage {
    final controller = _controller;
    if (controller.hasClients) {
      final page = controller.page;
      if (page != null && page.isFinite) return page;
    }
    return _index.toDouble();
  }

  Widget _buildSlide(BuildContext context, int i) {
    final slide = CarouselDemoVerticalSlide(backdrop: carouselDemoBackdrops[i]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: carouselDemoSlideGap / 2),
      child: AnimatedBuilder(
        animation: _controller,
        child: slide,
        builder: (context, child) {
          final raw = (_currentPage - i).abs();
          final delta = math.min(raw, _count - raw).clamp(0.0, 1.0);
          final scale = 1.0 - 0.1 * delta;
          final opacity = 1.0 - 0.5 * delta;
          return Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: delta > 0.001 ? () => _selectPage(i) : null,
                child: child,
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ink = carouselDemoInk(context);
    final countdown = _playing && !_reduced;
    final small = widget.small;
    final control = small ? 32.0 : 48.0;
    return DropletTheme(
      data: DropletTheme.of(context)
          .copyWith(buttonMaterial: carouselDemoGlass(context)),
      child: MouseRegion(
        onEnter: (_) => _setHover(true),
        onExit: (_) => _setHover(false),
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: _onKey,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _focusNode.requestFocus(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: control,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CarouselDemoPlayButton(
                        playing: _playing && !_reduced,
                        onPressed: _reduced ? null : _togglePlay,
                        small: small,
                        ink: ink,
                      ),
                      const SizedBox(height: 8),
                      CarouselDemoIndicators(
                        vertical: true,
                        small: small,
                        count: _count,
                        index: _index,
                        progress: _progress,
                        countdown: countdown,
                        reducedMotion: _reduced,
                        ink: ink,
                        onSelected: _selectPage,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: widget.frameWidth,
                  height: widget.height,
                  child: Semantics(
                    container: true,
                    label: 'Not just a fruit',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        carouselDemoSlideRadius,
                      ),
                      child: DropletCarousel.builder(
                        controller: _controller,
                        scrollDirection: Axis.vertical,
                        itemCount: _count,
                        autoplay: _autoplayActive,
                        autoplayInterval: _interval,
                        // Steps stop at the ends; rotation wraps like the
                        // pinned carousel, whose autoplay steps past the last slide.
                        loop: true,
                        bend: DropletCarouselBend.standard,
                        slideGap: carouselDemoSlideGap,
                        onPageChanged: _onPageChanged,
                        itemBuilder: _buildSlide,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: control,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CarouselDemoStepButton(
                        after: false,
                        vertical: true,
                        small: small,
                        ink: ink,
                        controller: _controller,
                        itemCount: _count,
                      ),
                      const SizedBox(height: 8),
                      CarouselDemoStepButton(
                        after: true,
                        vertical: true,
                        small: small,
                        ink: ink,
                        controller: _controller,
                        itemCount: _count,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
