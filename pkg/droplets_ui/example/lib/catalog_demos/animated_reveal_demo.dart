import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class AnimatedRevealDemo extends StatefulWidget {
  const AnimatedRevealDemo({super.key});
  @override
  State<AnimatedRevealDemo> createState() => _RevealState();
}

class _RevealState extends State<AnimatedRevealDemo> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) => DropletButton(
    onPressed: () => setState(() => expanded = !expanded),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(expanded ? '−' : '+'),
        DropletAnimatedReveal(
          visible: expanded,
          axis: Axis.horizontal,
          child: const Text('  Add to library'),
        ),
      ],
    ),
  );
}
