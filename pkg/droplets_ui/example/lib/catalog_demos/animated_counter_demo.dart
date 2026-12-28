import '../catalog_appearance.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

class AnimatedCounterDemo extends StatefulWidget {
  const AnimatedCounterDemo({super.key});
  @override
  State<AnimatedCounterDemo> createState() => _CounterDemoState();
}

class _CounterDemoState extends State<AnimatedCounterDemo> {
  static const _ranges = [
    ('day', 'Day', 8.4),
    ('week', 'Week', 52.1),
    ('month', 'Month', 214.0),
    ('year', 'Year', 2480.0),
  ];

  String _range = 'week';
  bool _slow = false;
  bool _reduce = false;

  static String _formatDistance(num value) {
    final number = value.toDouble();
    final text = number == number.roundToDouble()
        ? number.round().toString()
        : number.toStringAsFixed(1);
    final negative = text.startsWith('-');
    final plain = negative ? text.substring(1) : text;
    final parts = plain.split('.');
    final digits = parts[0];
    final grouped = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
      grouped.write(digits[i]);
    }
    return '${negative ? '-' : ''}$grouped'
        '${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    final selected = _ranges.firstWhere(
      (range) => range.$1 == _range,
      orElse: () => _ranges[1],
    );
    final label = selected.$2.toLowerCase();
    final reduced = _reduce || MediaQuery.disableAnimationsOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 304),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: reduced),
                  child: DropletAnimatedCounter(
                    value: selected.$3,
                    formatter: _formatDistance,
                    duration: Duration(milliseconds: _slow ? 1700 : 970),
                    style: TextStyle(
                      fontSize: 58,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -1.5,
                      height: 1.1,
                      color: colors.foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    'km',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                      height: 1,
                      color: colors.secondaryInk,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Distance this $label',
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: colors.secondaryInk,
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final fits =
                  constraints.maxWidth >= 264 &&
                  MediaQuery.textScalerOf(context).scale(13) <= 16;
              if (fits) {
                return DropletSlidingSegmentedControl<String>(
                  semanticLabel: 'Distance range',
                  groupValue: _range,
                  children: {
                    for (final range in _ranges) range.$1: Text(range.$2),
                  },
                  onValueChanged: (value) {
                    if (value != null && value != _range) {
                      setState(() => _range = value);
                    }
                  },
                );
              }
              return Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  for (final range in _ranges)
                    _RangeChip(
                      label: range.$2,
                      selected: range.$1 == _range,
                      onPressed: () => setState(() => _range = range.$1),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            _DemoToggle(
              label: 'Slow',
              semanticsLabel: 'Slow roll',
              value: _slow,
              onChanged: (value) => setState(() => _slow = value),
            ),
            _DemoToggle(
              label: 'Reduce',
              semanticsLabel: 'Reduce motion',
              value: _reduce,
              onChanged: (value) => setState(() => _reduce = value),
            ),
          ],
        ),
      ],
    );
  }
}

class _RangeChip extends StatelessWidget {
  const _RangeChip({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = DropletPalette.of(context);
    return DropletActionTarget(
      selected: selected,
      onPressed: onPressed,
      style: DropletButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.secondaryContainer
              : colors.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.onSecondaryContainer
              : colors.onSurface,
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      child: Text(label, softWrap: false),
    );
  }
}

class _DemoToggle extends StatelessWidget {
  const _DemoToggle({
    required this.label,
    required this.semanticsLabel,
    required this.value,
    required this.onChanged,
  });

  final String label, semanticsLabel;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = DropletPalette.of(context);
    return DropletActionTarget(
      selected: value,
      onPressed: () => onChanged(!value),
      style: DropletButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.secondaryContainer
              : colors.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.onSecondaryContainer
              : colors.onSurface,
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
      child: Semantics(
        label: semanticsLabel,
        excludeSemantics: true,
        child: Text(label, softWrap: false),
      ),
    );
  }
}
