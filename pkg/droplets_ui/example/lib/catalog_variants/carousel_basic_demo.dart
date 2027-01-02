import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'carousel_demo_support.dart';

/// Pinned example: glass-carousel-basic. Seven flat-colour watermelon
/// slides centred in a peeking row, smaller and dimmer at the sides and
/// faded under glass at the ends, with a play disc and a glass pill of
/// dots whose current one is a bar that fills over the 3 s interval.
class CarouselBasicDemo extends StatelessWidget {
  const CarouselBasicDemo({super.key});

  @override
  Widget build(BuildContext context) {
    final captionHeight = measureCarouselDemoCaptionHeight(context);
    return Align(
      alignment: Alignment.center,
      heightFactor: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final available = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : 680.0;
          final width = math.max(1.0, math.min(available, 680.0));
          final slideWidth = math.min(0.72 * width, 308.0);
          final slideHeight = slideWidth + 12.0 + captionHeight;
          final viewportFraction = ((slideWidth + carouselDemoSlideGap) / width)
              .clamp(0.01, 1.0);
          const verticalPadding = 24.0;
          const controlsGap = 16.0;
          const controlsHeight = 48.0;
          final totalHeight =
              verticalPadding * 2 + slideHeight + controlsGap + controlsHeight;
          return SizedBox(
            width: width,
            height: totalHeight,
            child: _BasicCarouselBody(
              width: width,
              slideHeight: slideHeight,
              viewportFraction: viewportFraction,
              topPadding: verticalPadding,
            ),
          );
        },
      ),
    );
  }
}

class _BasicCarouselBody extends CarouselDemoBody {
  const _BasicCarouselBody({
    required this.width,
    required this.slideHeight,
    required this.viewportFraction,
    required this.topPadding,
  });

  final double width;
  final double slideHeight;
  @override
  final double viewportFraction;
  final double topPadding;

  @override
  Axis get axis => Axis.horizontal;

  @override
  State<_BasicCarouselBody> createState() => _BasicCarouselBodyState();
}

class _BasicCarouselBodyState
    extends CarouselDemoBodyState<_BasicCarouselBody> {
  @override
  Widget buildSlideContent(int i) =>
      CarouselDemoBasicSlide(backdrop: carouselDemoBackdrops[i]);

  @override
  Widget build(BuildContext context) {
    final ink = carouselDemoInk(context);
    return DropletTheme(
      data: DropletTheme.of(context)
          .copyWith(buttonMaterial: carouselDemoGlass(context)),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: widget.topPadding),
        child: MouseRegion(
          onEnter: (_) => setHover(true),
          onExit: (_) => setHover(false),
          child: Focus(
            focusNode: focusNode,
            onKeyEvent: onKeyEvent,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => focusNode.requestFocus(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: widget.width,
                    height: widget.slideHeight,
                    child: Semantics(
                      container: true,
                      label: 'Not just a fruit',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          carouselDemoSlideRadius,
                        ),
                        child: DropletCarousel.builder(
                          controller: controller,
                          itemCount: count,
                          autoplay: autoplayActive,
                          autoplayInterval: interval,
                          // Steps stop at the ends; rotation wraps like the
                          // pinned carousel, whose autoplay steps past the last.
                          loop: true,
                          bend: DropletCarouselBend.standard,
                          slideGap: carouselDemoSlideGap,
                          onPageChanged: onPageChanged,
                          itemBuilder: buildSlide,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CarouselDemoPlayButton(
                            playing: playing && !reduced,
                            onPressed: reduced ? null : togglePlay,
                            small: false,
                            ink: ink,
                          ),
                          const SizedBox(width: 8),
                          CarouselDemoIndicators(
                            vertical: false,
                            small: false,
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
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
