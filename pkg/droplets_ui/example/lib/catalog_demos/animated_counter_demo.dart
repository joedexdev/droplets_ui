import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class AnimatedCounterDemo extends StatefulWidget {
  const AnimatedCounterDemo({super.key});
  @override
  State<AnimatedCounterDemo> createState() => _CounterDemoState();
}

class _CounterDemoState extends State<AnimatedCounterDemo> {
  int value = 99;
  bool slow = false;
  bool reduce = false;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduce || MediaQuery.disableAnimationsOf(context),
        ),
        child: DropletAnimatedCounter(
          value: value,
          duration: Duration(milliseconds: slow ? 1400 : 360),
          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w600),
        ),
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.center,
        children: [
          for (final delta in [-1, 1, 100])
            DropletButton(
              onPressed: () => setState(() => value += delta),
              child: Text(delta > 0 ? '+$delta' : '$delta'),
            ),
          DropletButton(
            onPressed: () => setState(() => slow = !slow),
            child: Text(slow ? 'Slow on' : 'Slow'),
          ),
          DropletButton(
            onPressed: () => setState(() => reduce = !reduce),
            child: Text(reduce ? 'Reduced' : 'Reduce'),
          ),
        ],
      ),
    ],
  );
}
