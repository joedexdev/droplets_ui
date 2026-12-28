import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class GalleryCarouselDemo extends StatelessWidget {
  const GalleryCarouselDemo({super.key});

  @override
  Widget build(BuildContext context) => DropletGalleryCarousel(
    itemCount: 3,
    height: 120,
    itemBuilder: (context, index) => DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [
            [Color(0xFF102944), Color(0xFF268AA1), Color(0xFFBFE8CB)],
            [Color(0xFF6D3753), Color(0xFFD78771), Color(0xFFFFD9A4)],
            [Color(0xFF303750), Color(0xFF7268A0), Color(0xFFFCB4BD)],
          ][index],
        ),
      ),
      child: Center(
        child: Text(
          '0${index + 1}',
          style: const TextStyle(fontSize: 40, color: Color(0xFFFFFFFF)),
        ),
      ),
    ),
    captionBuilder: (_, index) =>
        Text(const ['North Atlantic', 'Golden hour', 'Afterglow'][index]),
  );
}
