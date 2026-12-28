import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned example: glass-tabs-basic. Controlled selection and a real traveling
/// lens. The number and foreground labels are crisp, not refracted.
class TabsBasicDemo extends StatefulWidget {
  const TabsBasicDemo({super.key});

  @override
  State<TabsBasicDemo> createState() => _TabsBasicDemoState();
}

class _TabsBasicDemoState extends State<TabsBasicDemo> {
  static const _distance = {
    'Day': 8.4,
    'Week': 52.1,
    'Month': 214,
    'Year': 2480,
  };
  String _selected = 'Week';

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            DropletAnimatedCounter(
              value: _distance[_selected]!,
              formatter: (value) => value == 2480 ? '2,480' : value.toString(),
              style: TextStyle(
                fontFamily: 'Geist',
                fontSize: 60,
                height: 1,
                fontWeight: FontWeight.w600,
                letterSpacing: -1.5,
                color: DropletTheme.brightnessOf(context) == Brightness.dark
                    ? const Color(0xffffffff)
                    : const Color(0xff171717),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(left: 6, bottom: 12),
              child: Text(
                'km',
                style: TextStyle(
                  fontSize: 24,
                  height: 1,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                  color: Color(0xff737373),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Distance this ${_selected.toLowerCase()}',
          style: TextStyle(
            fontSize: 14,
            height: 20 / 14,
            color: DropletTheme.brightnessOf(context) == Brightness.dark
                ? const Color(0xffa1a1a1)
                : const Color(0xff525252),
          ),
        ),
        const SizedBox(height: 32),
        DropletSlidingSegmentedControl<String>(
          backgroundColor: DropletTheme.brightnessOf(context) == Brightness.dark
              ? const Color(0xff27282a)
              : const Color(0xfff5f5f6),
          semanticLabel: 'Distance period',
          groupValue: _selected,
          thumbColor: DropletTheme.brightnessOf(context) == Brightness.dark
              ? const Color(0xff404144)
              : const Color(0xffe3e3e4),
          material: .clear,
          children: {
            for (final period in _distance.keys)
              period: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  period,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, letterSpacing: 0),
                ),
              ),
          },
          onValueChanged: (value) {
            if (value != null) setState(() => _selected = value);
          },
        ),
      ],
    ),
  );
}
