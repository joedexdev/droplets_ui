import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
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

class _VerticalCarouselBody extends CarouselDemoBody {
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
  @override
  final double viewportFraction;
  final bool small;

  @override
  Axis get axis => Axis.vertical;

  @override
  State<_VerticalCarouselBody> createState() => _VerticalCarouselBodyState();
}

class _VerticalCarouselBodyState
    extends CarouselDemoBodyState<_VerticalCarouselBody> {
  @override
  Widget buildSlideContent(int i) =>
      CarouselDemoVerticalSlide(backdrop: carouselDemoBackdrops[i]);

  @override
  Widget build(BuildContext context) {
    final ink = carouselDemoInk(context);
    final small = widget.small;
    final control = small ? 32.0 : 48.0;
    return DropletTheme(
      data: DropletTheme.of(context)
          .copyWith(buttonMaterial: carouselDemoGlass(context)),
      child: MouseRegion(
        onEnter: (_) => setHover(true),
        onExit: (_) => setHover(false),
        child: Focus(
          focusNode: focusNode,
          onKeyEvent: onKeyEvent,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => focusNode.requestFocus(),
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
                        playing: playing && !reduced,
                        onPressed: reduced ? null : togglePlay,
                        small: small,
                        ink: ink,
                      ),
                      const SizedBox(height: 8),
                      CarouselDemoIndicators(
                        vertical: true,
                        small: small,
                        count: count,
                        index: index,
                        progress: progress,
                        countdown: countdown,
                        reducedMotion: reduced,
                        ink: ink,
                        onSelected: selectPage,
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
                        controller: controller,
                        scrollDirection: Axis.vertical,
                        itemCount: count,
                        autoplay: autoplayActive,
                        autoplayInterval: interval,
                        // Steps stop at the ends; rotation wraps like the
                        // pinned carousel, whose autoplay steps past the last slide.
                        loop: true,
                        bend: DropletCarouselBend.standard,
                        slideGap: carouselDemoSlideGap,
                        onPageChanged: onPageChanged,
                        itemBuilder: buildSlide,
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
                        controller: controller,
                        itemCount: count,
                      ),
                      const SizedBox(height: 8),
                      CarouselDemoStepButton(
                        after: true,
                        vertical: true,
                        small: small,
                        ink: ink,
                        controller: controller,
                        itemCount: count,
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
