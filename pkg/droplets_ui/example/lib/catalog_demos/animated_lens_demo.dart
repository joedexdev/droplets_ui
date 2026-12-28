import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class AnimatedLensDemo extends StatefulWidget {
  const AnimatedLensDemo({super.key});
  @override
  State<AnimatedLensDemo> createState() => _LensState();
}

class _LensState extends State<AnimatedLensDemo> {
  String active = 'All';
  @override
  Widget build(BuildContext context) => DropletAnimatedLens<String>.follow(
    value: active,
    child: Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final tab in ['All', 'Recent', 'Favorites'])
          DropletLensTarget<String>(
            value: tab,
            child: DropletActionTarget(
              selected: active == tab,
              onPressed: () => setState(() => active = tab),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(tab),
              ),
            ),
          ),
      ],
    ),
  );
}
