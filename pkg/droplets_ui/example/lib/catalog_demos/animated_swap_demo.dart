import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class AnimatedSwapDemo extends StatefulWidget {
  const AnimatedSwapDemo({super.key});
  @override
  State<AnimatedSwapDemo> createState() => _SwapState();
}

class _SwapState extends State<AnimatedSwapDemo> {
  bool playing = false;
  @override
  Widget build(BuildContext context) => DropletButton(
    onPressed: () => setState(() => playing = !playing),
    variant: DropletButtonVariant.prominent,
    size: DropletSize.large,
    child: DropletAnimatedSwap(
      child: Text(playing ? 'Pause' : 'Play', key: ValueKey(playing)),
    ),
  );
}
