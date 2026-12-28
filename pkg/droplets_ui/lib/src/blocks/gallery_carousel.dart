import 'package:flutter/widgets.dart';

import '../controls/droplet_animated_swap.dart';
import '../controls/droplet_carousel.dart';
import '../controls/droplet_button.dart';

/// A lazy gallery with app-supplied slides and accessible captions.
class DropletGalleryCarousel extends StatefulWidget {
  const DropletGalleryCarousel({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.captionBuilder,
    this.height = 144,
    this.onPageChanged,
  }) : assert(itemCount > 0),
       assert(height > 0);

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder, captionBuilder;
  final double height;
  final ValueChanged<int>? onPageChanged;

  @override
  State<DropletGalleryCarousel> createState() => _GalleryState();
}

class _GalleryState extends State<DropletGalleryCarousel> {
  final _pages = PageController();
  int _index = 0;
  bool _playing = false;

  @override
  void didUpdateWidget(DropletGalleryCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.itemCount) _index = widget.itemCount - 1;
    if (widget.itemCount == 1) _playing = false;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _move(int offset) {
    final next = (_index + offset) % widget.itemCount;
    // Wrapping must not report every intervening page as selected.
    if ((next - _index).abs() > 1 || MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(next);
    } else {
      _pages.animateToPage(
        next,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: widget.height,
        child: DropletCarousel.builder(
          controller: _pages,
          itemCount: widget.itemCount,
          itemBuilder: widget.itemBuilder,
          autoplay: _playing,
          onPageChanged: (index) {
            setState(() => _index = index);
            widget.onPageChanged?.call(index);
          },
        ),
      ),
      const SizedBox(height: 8),
      DropletAnimatedSwap(
        child: KeyedSubtree(
          key: ValueKey(_index),
          child: widget.captionBuilder(context, _index),
        ),
      ),
      if (widget.itemCount > 1)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(
            spacing: 6,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropletButton(
                onPressed: () => _move(-1),
                semanticLabel: 'Previous slide',
                child: const Text('‹'),
              ),
              Text('${_index + 1} / ${widget.itemCount}'),
              DropletButton(
                onPressed: () => _move(1),
                semanticLabel: 'Next slide',
                child: const Text('›'),
              ),
              if (!MediaQuery.disableAnimationsOf(context))
                DropletButton(
                  onPressed: () => setState(() => _playing = !_playing),
                  child: Text(_playing ? 'Pause' : 'Play'),
                ),
            ],
          ),
        ),
    ],
  );
}
